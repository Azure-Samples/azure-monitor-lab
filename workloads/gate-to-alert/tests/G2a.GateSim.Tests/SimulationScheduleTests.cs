using G2a.GateSim;
using Xunit;

namespace G2a.GateSim.Tests;

public sealed class SimulationScheduleTests
{
    [Theory]
    [InlineData(2, 59, 59, false)]
    [InlineData(3, 0, 0, true)]
    [InlineData(3, 19, 59, true)]
    [InlineData(3, 20, 0, false)]
    public void Nightly_burst_uses_the_utc_window(
        int hour,
        int minute,
        int second,
        bool expected)
    {
        var instant = new DateTimeOffset(2026, 12, 2, hour, minute, second, TimeSpan.Zero);

        Assert.Equal(expected, SimulationSchedule.IsNightlyBurst(instant, enabled: true));
    }

    [Fact]
    public void Nightly_burst_is_disabled_when_configured_off()
    {
        var instant = new DateTimeOffset(2026, 12, 2, 3, 5, 0, TimeSpan.Zero);

        Assert.False(SimulationSchedule.IsNightlyBurst(instant, enabled: false));
    }

    [Fact]
    public void Nightly_burst_normalizes_non_utc_offsets()
    {
        var instant = new DateTimeOffset(2026, 12, 2, 4, 0, 0, TimeSpan.FromHours(1));

        Assert.True(SimulationSchedule.IsNightlyBurst(instant, enabled: true));
    }
}
