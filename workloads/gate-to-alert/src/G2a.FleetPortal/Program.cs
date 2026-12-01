using G2a.Shared;
using Azure.Monitor.OpenTelemetry.AspNetCore;
using OpenTelemetry.Metrics;
using OpenTelemetry.Resources;
using OpenTelemetry.Trace;

var builder = WebApplication.CreateBuilder(args);
builder.Services.AddOpenTelemetry()
    .ConfigureResource(resource => resource
        .AddService("fleet-portal", serviceVersion: Environment.GetEnvironmentVariable("APP_VERSION") ?? "0.1.0")
        .AddAttributes([
            new KeyValuePair<string, object>("deployment.environment", "lab"),
            new KeyValuePair<string, object>("vcs.commit.sha", Environment.GetEnvironmentVariable("GIT_SHA") ?? "not-set")
        ]))
    .WithTracing(tracing => tracing.AddSource(Telemetry.ActivitySourceName))
    .WithMetrics(metrics => metrics.AddMeter(Telemetry.MeterName).AddMeter("Npgsql"))
    .UseAzureMonitor();
builder.Services.AddSingleton(_ => Database.CreateDataSource("fleet-portal"));

var app = builder.Build();
app.UseDefaultFiles();
app.UseStaticFiles();
app.MapGet("/healthz", () => Results.Ok(new { status = "ok" }));
app.MapGet("/api/depots/summary", async (int? minutes, Npgsql.NpgsqlDataSource dataSource, CancellationToken ct) =>
{
    var windowMinutes = Math.Clamp(minutes ?? 30, 1, 1440);
    await using var connection = await dataSource.OpenConnectionAsync(ct);
    await using var command = new Npgsql.NpgsqlCommand(
        """
        select d.id,
               count(a.id),
               count(a.id) filter (where a.late = false),
               count(a.id) filter (where a.late = true),
               percentile_cont(0.95) within group (order by a.gate_to_alert_ms)
                   filter (where a.gate_to_alert_ms is not null)
        from depots d
        left join alerts a on a.depot_id = d.id and a.read_at >= now() - make_interval(mins => @minutes)
        group by d.id
        order by d.id
        """, connection);
    command.Parameters.AddWithValue("minutes", windowMinutes);
    var result = new List<DepotSummary>();
    await using var reader = await command.ExecuteReaderAsync(ct);
    while (await reader.ReadAsync(ct))
        result.Add(new DepotSummary(
            reader.GetString(0),
            reader.GetInt64(1),
            reader.GetInt64(2),
            reader.GetInt64(3),
            reader.IsDBNull(4) ? null : reader.GetDouble(4)));
    return Results.Ok(result);
});
app.MapGet("/api/alerts/recent", async (int? limit, Npgsql.NpgsqlDataSource dataSource, CancellationToken ct) =>
{
    var rowLimit = Math.Clamp(limit ?? 50, 1, 200);
    await using var connection = await dataSource.OpenConnectionAsync(ct);
    await using var command = new Npgsql.NpgsqlCommand(
        """
        select id, depot_id, vehicle_id, tyre_position, type, read_at, delivered_at,
               gate_to_alert_ms, late
        from alerts
        order by raised_at desc
        limit @limit
        """, connection);
    command.Parameters.AddWithValue("limit", rowLimit);
    var result = new List<RecentAlert>();
    await using var reader = await command.ExecuteReaderAsync(ct);
    while (await reader.ReadAsync(ct))
        result.Add(new RecentAlert(
            reader.GetGuid(0),
            reader.GetString(1),
            reader.GetString(2),
            reader.GetString(3),
            reader.GetString(4),
            new DateTimeOffset(DateTime.SpecifyKind(reader.GetDateTime(5), DateTimeKind.Utc)),
            reader.IsDBNull(6) ? null : new DateTimeOffset(DateTime.SpecifyKind(reader.GetDateTime(6), DateTimeKind.Utc)),
            reader.IsDBNull(7) ? null : reader.GetDouble(7),
            reader.IsDBNull(8) ? null : reader.GetBoolean(8)));
    return Results.Ok(result);
});
app.Run();
