namespace G2a.Shared;

public sealed record TyreReading(string Position, string SensorId, int PressureKpa, double? TemperatureC, int BatteryPct);

public sealed record GateRead(
    Guid ReadId,
    string GateId,
    string DepotId,
    string Firmware,
    string VehicleId,
    DateTimeOffset ReadAt,
    IReadOnlyList<TyreReading> Tyres);

public sealed record AlertDelivery(
    Guid AlertId,
    string DepotId,
    string VehicleId,
    string TyrePosition,
    string Type,
    string Region,
    DateTimeOffset ReadAt,
    string Firmware,
    string EnginePath,
    string AppVersion);

public sealed record DepotSummary(string DepotId, long Alerts, long OnTime, long Late, double? P95Milliseconds);

public sealed record RecentAlert(
    Guid Id,
    string DepotId,
    string VehicleId,
    string TyrePosition,
    string Type,
    DateTimeOffset ReadAt,
    DateTimeOffset? DeliveredAt,
    double? GateToAlertMilliseconds,
    bool? Late);
