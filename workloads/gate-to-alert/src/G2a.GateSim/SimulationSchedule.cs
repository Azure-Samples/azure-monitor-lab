using System.Runtime.CompilerServices;

[assembly: InternalsVisibleTo("G2a.GateSim.Tests")]

namespace G2a.GateSim;

internal static class SimulationSchedule
{
    internal static bool IsNightlyBurst(DateTimeOffset instant, bool enabled)
    {
        var utcTime = instant.UtcDateTime.TimeOfDay;
        return enabled
            && utcTime >= TimeSpan.FromHours(3)
            && utcTime < TimeSpan.FromHours(3).Add(TimeSpan.FromMinutes(20));
    }
}
