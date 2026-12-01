using System.Diagnostics;
using System.Diagnostics.Metrics;

namespace G2a.Shared;

public static class Telemetry
{
    public const string ActivitySourceName = "GateToAlert";
    public const string MeterName = "GateToAlert";

    public static readonly ActivitySource ActivitySource = new(ActivitySourceName);
    public static readonly Meter Meter = new(MeterName);
    public static readonly Histogram<double> IngestLag = Meter.CreateHistogram<double>("ingest.lag", "s");
    public static readonly Counter<long> AlertsRaised = Meter.CreateCounter<long>("alerts.raised");
    public static readonly Histogram<double> GateToAlert = Meter.CreateHistogram<double>("alert.gate_to_alert", "ms");
}
