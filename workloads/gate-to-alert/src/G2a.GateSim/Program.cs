using Azure.Messaging.EventHubs;
using Azure.Messaging.EventHubs.Producer;
using Azure.Monitor.OpenTelemetry.AspNetCore;
using G2a.GateSim;
using G2a.Shared;
using Microsoft.Extensions.Hosting;
using OpenTelemetry.Metrics;
using OpenTelemetry.Resources;
using OpenTelemetry.Trace;
using System.Text.Json;

var builder = Host.CreateApplicationBuilder(args);
builder.Services.AddOpenTelemetry()
    .ConfigureResource(resource => resource
        .AddService("gate-sim", serviceVersion: Environment.GetEnvironmentVariable("APP_VERSION") ?? "0.1.0")
        .AddAttributes([
            new KeyValuePair<string, object>("deployment.environment", "lab"),
            new KeyValuePair<string, object>("vcs.commit.sha", Environment.GetEnvironmentVariable("GIT_SHA") ?? "not-set")
        ]))
    .WithTracing(tracing => tracing.AddSource(Telemetry.ActivitySourceName))
    .WithMetrics(metrics => metrics.AddMeter(Telemetry.MeterName).AddMeter("Npgsql"))
    .UseAzureMonitor();
builder.Services.AddSingleton(_ =>
{
    var credential = Database.CreateCredential();
    return new EventHubProducerClient(
        Database.Required("EVENTHUB_NAMESPACE"),
        Environment.GetEnvironmentVariable("EVENTHUB_NAME") ?? "gate-readings",
        credential);
});
builder.Services.AddSingleton(_ => Database.CreateDataSource("gate-sim"));
builder.Services.AddHostedService<GateSimWorker>();
await builder.Build().RunAsync();

internal sealed class GateSimWorker(
    EventHubProducerClient producer,
    Npgsql.NpgsqlDataSource dataSource,
    ILogger<GateSimWorker> logger) : BackgroundService
{
    private readonly JsonSerializerOptions _json = new(JsonSerializerDefaults.Web);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var firmwareShare = ReadDouble("FW38_SHARE", 0);
        var (gateRows, vehiclesByDepot) = await WaitForRegistryAsync(firmwareShare, stoppingToken);

        var readsPerSecond = ReadInt("GATE_READS_PER_SEC", 6);
        var underinflationRate = ReadDouble("UNDERINFLATION_RATE", 0.03);
        var lowBatteryShare = ReadDouble("LOW_BATTERY_SHARE", 0.04);
        var wave = ReadInt("DEPARTURE_WAVE", 1);
        var nightlyBurstEnabled = ReadBool("NIGHTLY_BURST", true);
        var nightlyBurstMultiplier = ReadInt("NIGHTLY_BURST_MULTIPLIER", 3);
        var random = new Random();
        var index = 0;

        while (!stoppingToken.IsCancellationRequested)
        {
            var selectedGate = gateRows[index % gateRows.Count];
            var depotVehicles = vehiclesByDepot[selectedGate.DepotId];
            var vehicleId = depotVehicles[(index / gateRows.Count) % depotVehicles.Count];
            var firmware = selectedGate.Firmware;
            var omitTemperature = firmware == "3.8" && random.NextDouble() < lowBatteryShare;
            var tyres = Enumerable.Range(1, 6).Select(position =>
            {
                var lowPressure = random.NextDouble() < underinflationRate && position == 1;
                return new TyreReading(
                    position.ToString(System.Globalization.CultureInfo.InvariantCulture),
                    $"S-{vehicleId}-{position}",
                    lowPressure ? random.Next(650, 740) : random.Next(800, 901),
                    omitTemperature ? null : random.Next(15, 46),
                    random.Next(5, 101));
            }).ToArray();

            var read = new GateRead(
                Guid.NewGuid(), selectedGate.GateId, selectedGate.DepotId, firmware,
                vehicleId, DateTimeOffset.UtcNow, tyres);
            using var activity = Telemetry.ActivitySource.StartActivity("gate.read.send");
            activity?.SetTag("gate.id", read.GateId);
            activity?.SetTag("depot.id", read.DepotId);
            activity?.SetTag("gate.firmware", firmware);

            using var batch = await producer.CreateBatchAsync(stoppingToken);
            var eventData = new EventData(BinaryData.FromObjectAsJson(read, _json));
            eventData.Properties["firmware"] = firmware;
            eventData.Properties["depotId"] = read.DepotId;
            if (!batch.TryAdd(eventData))
                throw new InvalidOperationException("A gate reading exceeded the Event Hubs batch limit.");
            await producer.SendAsync(batch, stoppingToken);
            index++;
            var isNightlyBurst = SimulationSchedule.IsNightlyBurst(
                DateTimeOffset.UtcNow, nightlyBurstEnabled);
            var activeWave = wave * (isNightlyBurst ? nightlyBurstMultiplier : 1);
            var interval = TimeSpan.FromSeconds(1d / Math.Max(1, readsPerSecond * activeWave));
            await Task.Delay(interval, stoppingToken);
        }
    }

    private static int ReadInt(string name, int fallback)
    {
        var rawValue = Environment.GetEnvironmentVariable(name);
        if (string.IsNullOrWhiteSpace(rawValue))
            return fallback;
        if (!int.TryParse(rawValue, out var value) || value <= 0)
            throw new InvalidOperationException($"Setting {name} must be a positive integer.");
        return value;
    }

    private static double ReadDouble(string name, double fallback)
    {
        var rawValue = Environment.GetEnvironmentVariable(name);
        if (string.IsNullOrWhiteSpace(rawValue))
            return fallback;
        if (!double.TryParse(rawValue, System.Globalization.NumberStyles.Float,
                System.Globalization.CultureInfo.InvariantCulture, out var value)
            || value is < 0 or > 1)
            throw new InvalidOperationException($"Setting {name} must be a number between 0 and 1.");
        return value;
    }

    private static bool ReadBool(string name, bool fallback)
    {
        var rawValue = Environment.GetEnvironmentVariable(name);
        if (string.IsNullOrWhiteSpace(rawValue))
            return fallback;
        if (!bool.TryParse(rawValue, out var value))
            throw new InvalidOperationException($"Setting {name} must be 'true' or 'false'.");
        return value;
    }

    private async Task<(List<(string GateId, string DepotId, string Firmware)> Gates,
        Dictionary<string, List<string>> VehiclesByDepot)> WaitForRegistryAsync(
            double firmwareShare,
            CancellationToken cancellationToken)
    {
        while (!cancellationToken.IsCancellationRequested)
        {
            var gates = new List<(string GateId, string DepotId, string Firmware)>();
            var vehiclesByDepot = new Dictionary<string, List<string>>(StringComparer.Ordinal);
            try
            {
                await using var connection = await dataSource.OpenConnectionAsync(cancellationToken);
                await using var gateCommand = new Npgsql.NpgsqlCommand(
                    "select id, depot_id from gates order by id", connection);
                await using var gateReader = await gateCommand.ExecuteReaderAsync(cancellationToken);
                while (await gateReader.ReadAsync(cancellationToken))
                {
                    var gateId = gateReader.GetString(0);
                    var depotId = gateReader.GetString(1);
                    var firmware = StableBucket(gateId) < firmwareShare ? "3.8" : "3.7";
                    gates.Add((gateId, depotId, firmware));
                }
                await gateReader.CloseAsync();

                await using var vehicleCommand = new Npgsql.NpgsqlCommand(
                    "select id, depot_id from vehicles order by id", connection);
                await using var vehicleReader = await vehicleCommand.ExecuteReaderAsync(cancellationToken);
                while (await vehicleReader.ReadAsync(cancellationToken))
                {
                    var vehicleId = vehicleReader.GetString(0);
                    var depotId = vehicleReader.GetString(1);
                    if (!vehiclesByDepot.TryGetValue(depotId, out var depotVehicles))
                        vehiclesByDepot[depotId] = depotVehicles = [];
                    depotVehicles.Add(vehicleId);
                }
            }
            catch (Npgsql.PostgresException exception) when (exception.SqlState == Npgsql.PostgresErrorCodes.UndefinedTable)
            {
                logger.LogInformation("Registry seed is not complete; waiting before starting gate traffic.");
            }

            if (gates.Count > 0 && vehiclesByDepot.Count > 0)
                return (gates, vehiclesByDepot);

            logger.LogInformation("Registry seed is not complete; retrying in 10 seconds.");
            await Task.Delay(TimeSpan.FromSeconds(10), cancellationToken);
        }

        cancellationToken.ThrowIfCancellationRequested();
        throw new InvalidOperationException("Registry startup stopped unexpectedly.");
    }

    private static double StableBucket(string value)
    {
        var hash = System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(value));
        return hash[0] / 256d;
    }
}
