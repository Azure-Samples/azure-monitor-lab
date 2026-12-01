using G2a.Shared;
using Azure.Monitor.OpenTelemetry.AspNetCore;
using Microsoft.AspNetCore.Http.HttpResults;
using OpenTelemetry.Metrics;
using OpenTelemetry.Resources;
using OpenTelemetry.Trace;

var builder = WebApplication.CreateBuilder(args);
builder.Services.AddOpenTelemetry()
    .ConfigureResource(resource => resource
        .AddService("notifier", serviceVersion: Environment.GetEnvironmentVariable("APP_VERSION") ?? "0.1.0")
        .AddAttributes([
            new KeyValuePair<string, object>("deployment.environment", "lab"),
            new KeyValuePair<string, object>("vcs.commit.sha", Environment.GetEnvironmentVariable("GIT_SHA") ?? "not-set")
        ]))
    .WithTracing(tracing => tracing.AddSource(Telemetry.ActivitySourceName))
    .WithMetrics(metrics => metrics.AddMeter(Telemetry.MeterName).AddMeter("Npgsql"))
    .UseAzureMonitor();
builder.Services.AddSingleton(_ => Database.CreateDataSource("notifier"));

var app = builder.Build();
app.MapGet("/healthz", () => Results.Ok(new { status = "ok" }));
app.MapPost("/deliver", async Task<Results<Ok, NotFound<string>>> (
    AlertDelivery delivery,
    Npgsql.NpgsqlDataSource dataSource,
    ILoggerFactory loggerFactory,
    CancellationToken cancellationToken) =>
{
    await Task.Delay(Random.Shared.Next(50, 151), cancellationToken);
    var deliveredAt = DateTimeOffset.UtcNow;
    var elapsedMilliseconds = Math.Max(0, (deliveredAt - delivery.ReadAt).TotalMilliseconds);
    var isLate = elapsedMilliseconds > 120_000;

    await using var connection = await dataSource.OpenConnectionAsync(cancellationToken);
    await using var command = new Npgsql.NpgsqlCommand(
        """
        update alerts
        set delivered_at = @deliveredAt, gate_to_alert_ms = @elapsed, late = @late
        where id = @alertId
        """, connection);
    command.Parameters.AddWithValue("deliveredAt", deliveredAt);
    command.Parameters.AddWithValue("elapsed", elapsedMilliseconds);
    command.Parameters.AddWithValue("late", isLate);
    command.Parameters.AddWithValue("alertId", delivery.AlertId);
    var changed = await command.ExecuteNonQueryAsync(cancellationToken);
    if (changed == 0)
        return TypedResults.NotFound($"Alert {delivery.AlertId} does not exist.");

    Telemetry.GateToAlert.Record(
        elapsedMilliseconds,
        new KeyValuePair<string, object?>("depot.id", delivery.DepotId),
        new KeyValuePair<string, object?>("region", delivery.Region));
    loggerFactory.CreateLogger("Notifier").LogInformation(
        "AlertDelivered {AlertId} {DepotId} {Region} {Firmware} {GateToAlertMs} {Late}",
        delivery.AlertId, delivery.DepotId, delivery.Region, delivery.Firmware, elapsedMilliseconds, isLate);
    return TypedResults.Ok();
});
app.Run();
