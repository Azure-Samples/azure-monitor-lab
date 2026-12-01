using Azure.Messaging.EventHubs;
using Azure.Messaging.EventHubs.Processor;
using Azure.Monitor.OpenTelemetry.AspNetCore;
using Azure.Storage.Blobs;
using G2a.AlertEngine;
using G2a.Shared;
using Microsoft.Extensions.Hosting;
using OpenTelemetry.Metrics;
using OpenTelemetry.Resources;
using OpenTelemetry.Trace;
using System.Text.Json;
using System.Net.Http.Json;

var builder = Host.CreateApplicationBuilder(args);
builder.Services.AddOpenTelemetry()
    .ConfigureResource(resource => resource
        .AddService("alert-engine", serviceVersion: Environment.GetEnvironmentVariable("APP_VERSION") ?? "0.1.0")
        .AddAttributes([
            new KeyValuePair<string, object>("deployment.environment", "lab"),
            new KeyValuePair<string, object>("vcs.commit.sha", Environment.GetEnvironmentVariable("GIT_SHA") ?? "not-set")
        ]))
    .WithTracing(tracing => tracing.AddSource(Telemetry.ActivitySourceName))
    .WithMetrics(metrics => metrics.AddMeter(Telemetry.MeterName).AddMeter("Npgsql"))
    .UseAzureMonitor();
builder.Services.AddSingleton(_ => Database.CreateDataSource("alert-engine"));
builder.Services.AddSingleton(dataSource => new BoundedFaultSimulation(dataSource.GetRequiredService<Npgsql.NpgsqlDataSource>()));
builder.Services.AddSingleton(new HttpClient
{
    BaseAddress = new Uri(Database.Required("NOTIFIER_URL"), UriKind.Absolute),
    Timeout = TimeSpan.FromSeconds(15)
});
builder.Services.AddHostedService<AlertEngineWorker>();
await builder.Build().RunAsync();

internal sealed class AlertEngineWorker(
    Npgsql.NpgsqlDataSource dataSource,
    BoundedFaultSimulation faultSimulation,
    HttpClient notifier,
    ILogger<AlertEngineWorker> logger) : BackgroundService
{
    private EventProcessorClient? _processor;
    private readonly JsonSerializerOptions _json = new(JsonSerializerDefaults.Web);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var credential = Database.CreateCredential();
        var storageAccount = Database.Required("CHECKPOINT_STORAGE");
        var checkpointContainer = new BlobContainerClient(
            new Uri($"https://{storageAccount}.blob.core.windows.net/checkpoints"),
            credential);
        _processor = new EventProcessorClient(
            checkpointContainer,
            Environment.GetEnvironmentVariable("EVENTHUB_CONSUMER_GROUP") ?? "alert-engine",
            Database.Required("EVENTHUB_NAMESPACE"),
            Environment.GetEnvironmentVariable("EVENTHUB_NAME") ?? "gate-readings",
            credential);
        _processor.ProcessEventAsync += ProcessEventAsync;
        _processor.ProcessErrorAsync += ProcessErrorAsync;
        await _processor.StartProcessingAsync(stoppingToken);
        try
        {
            await Task.Delay(Timeout.InfiniteTimeSpan, stoppingToken);
        }
        catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
        {
        }
        finally
        {
            await _processor.StopProcessingAsync(CancellationToken.None);
        }
    }

    private async Task ProcessEventAsync(ProcessEventArgs args)
    {
        var read = args.Data.EventBody.ToObjectFromJson<GateRead>(_json);
        if (read is null)
            throw new InvalidOperationException("The Event Hubs message did not contain a gate reading.");

        Telemetry.IngestLag.Record(
            Math.Max(0, (DateTimeOffset.UtcNow - args.Data.EnqueuedTime).TotalSeconds),
            new KeyValuePair<string, object?>("gate.firmware", read.Firmware));

        using var activity = Telemetry.ActivitySource.StartActivity("alert.evaluate");
        var hasTemperature = read.Tyres.All(tyre => tyre.TemperatureC.HasValue);
        var simulateFault = string.Equals(
            Environment.GetEnvironmentVariable("Features__ReadingFastPath"),
            "true",
            StringComparison.OrdinalIgnoreCase)
            && read.Firmware == "3.8"
            && !hasTemperature;
        var enginePath = simulateFault ? "bounded-simulation" : "standard";
        activity?.SetTag("gate.firmware", read.Firmware);
        activity?.SetTag("reading.has_temperature", hasTemperature);
        activity?.SetTag("engine.path", enginePath);
        activity?.SetTag("depot.id", read.DepotId);
        activity?.SetTag("vehicle.id", read.VehicleId);

        if (simulateFault)
            await faultSimulation.RunAsync(args.CancellationToken);

        await using var connection = await dataSource.OpenConnectionAsync(args.CancellationToken);
        await using var lookup = new Npgsql.NpgsqlCommand(
            "select position, min_pressure_kpa from tyres where vehicle_id = @vehicleId", connection);
        lookup.Parameters.AddWithValue("vehicleId", read.VehicleId);
        var minimums = new Dictionary<string, int>(StringComparer.Ordinal);
        await using (var reader = await lookup.ExecuteReaderAsync(args.CancellationToken))
        {
            while (await reader.ReadAsync(args.CancellationToken))
                minimums[reader.GetString(0)] = reader.GetInt32(1);
        }

        var appVersion = Environment.GetEnvironmentVariable("APP_VERSION") ?? "0.1.0";
        foreach (var tyre in read.Tyres)
        {
            if (!minimums.TryGetValue(tyre.Position, out var minimum))
                throw new InvalidOperationException($"No tyre profile found for vehicle {read.VehicleId}.");
            if (tyre.PressureKpa >= minimum)
                continue;

            var alertId = Guid.NewGuid();
            await using var insert = new Npgsql.NpgsqlCommand(
                """
                insert into alerts
                    (id, vehicle_id, tyre_position, type, read_at, raised_at, depot_id, firmware, engine_path, app_version)
                values
                    (@id, @vehicleId, @position, 'low_pressure', @readAt, now(), @depotId, @firmware, @enginePath, @appVersion)
                """, connection);
            insert.Parameters.AddWithValue("id", alertId);
            insert.Parameters.AddWithValue("vehicleId", read.VehicleId);
            insert.Parameters.AddWithValue("position", tyre.Position);
            insert.Parameters.AddWithValue("readAt", read.ReadAt);
            insert.Parameters.AddWithValue("depotId", read.DepotId);
            insert.Parameters.AddWithValue("firmware", read.Firmware);
            insert.Parameters.AddWithValue("enginePath", enginePath);
            insert.Parameters.AddWithValue("appVersion", appVersion);
            await insert.ExecuteNonQueryAsync(args.CancellationToken);

            Telemetry.AlertsRaised.Add(1, new KeyValuePair<string, object?>("alert.type", "low_pressure"));
            var delivery = new AlertDelivery(
                alertId, read.DepotId, read.VehicleId, tyre.Position, "low_pressure",
                RegionFor(read.DepotId),
                read.ReadAt, read.Firmware, enginePath, appVersion);
            using var response = await notifier.PostAsJsonAsync(
                "/deliver", delivery, cancellationToken: args.CancellationToken);
            response.EnsureSuccessStatusCode();
        }

        await args.UpdateCheckpointAsync(args.CancellationToken);
    }

    private Task ProcessErrorAsync(ProcessErrorEventArgs args)
    {
        logger.LogError(args.Exception, "Event Hubs processing failed for partition {PartitionId}", args.PartitionId);
        return Task.CompletedTask;
    }

    private static string RegionFor(string depotId) => depotId[..3] switch
    {
        "DAL" => "North Texas",
        "HOU" => "Gulf Coast",
        "SAT" => "Central Texas",
        _ => throw new InvalidOperationException($"Unknown depot region for {depotId}.")
    };
}
