using G2a.AlertEngine;
using Xunit;

namespace G2a.AlertEngine.Tests;

public sealed class BoundedFaultSimulationTests
{
    [Fact]
    public async Task Opens_four_connections_and_disposes_them_after_the_bound()
    {
        var opened = new List<TestConnection>();
        var delay = TimeSpan.Zero;
        var simulation = new BoundedFaultSimulation(
            _ =>
            {
                var connection = new TestConnection();
                opened.Add(connection);
                return ValueTask.FromResult<IAsyncDisposable>(connection);
            },
            (duration, _) =>
            {
                delay = duration;
                return Task.CompletedTask;
            });

        await simulation.RunAsync(CancellationToken.None);

        Assert.Equal(4, opened.Count);
        Assert.All(opened, connection => Assert.True(connection.IsDisposed));
        Assert.InRange(delay, TimeSpan.Zero, TimeSpan.FromSeconds(90));
    }

    [Fact]
    public async Task Disposes_already_open_connections_when_opening_fails()
    {
        var opened = new List<TestConnection>();
        var openCount = 0;
        var simulation = new BoundedFaultSimulation(
            _ =>
            {
                openCount++;
                if (openCount == 3)
                    throw new InvalidOperationException("Connection unavailable.");
                var connection = new TestConnection();
                opened.Add(connection);
                return ValueTask.FromResult<IAsyncDisposable>(connection);
            },
            (_, _) => Task.CompletedTask);

        await Assert.ThrowsAsync<InvalidOperationException>(
            () => simulation.RunAsync(CancellationToken.None));

        Assert.Equal(2, opened.Count);
        Assert.All(opened, connection => Assert.True(connection.IsDisposed));

        await simulation.RunAsync(CancellationToken.None);
        Assert.Equal(6, opened.Count);
        Assert.All(opened, connection => Assert.True(connection.IsDisposed));
    }

    [Fact]
    public async Task Limits_active_faults_to_two_events_per_instance()
    {
        var activeConnections = 0;
        var maximumActiveConnections = 0;
        var started = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var release = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var simulation = new BoundedFaultSimulation(
            _ =>
            {
                var current = Interlocked.Increment(ref activeConnections);
                UpdateMaximum(ref maximumActiveConnections, current);
                return ValueTask.FromResult<IAsyncDisposable>(new CallbackConnection(
                    () => Interlocked.Decrement(ref activeConnections)));
            },
            async (_, cancellationToken) =>
            {
                if (Interlocked.CompareExchange(ref activeConnections, 0, 0) >= 8)
                    started.TrySetResult();
                await release.Task.WaitAsync(cancellationToken);
            });

        var first = simulation.RunAsync(CancellationToken.None);
        var second = simulation.RunAsync(CancellationToken.None);
        var third = simulation.RunAsync(CancellationToken.None);
        await started.Task.WaitAsync(TimeSpan.FromSeconds(5));

        Assert.Equal(8, maximumActiveConnections);
        Assert.Equal(8, activeConnections);

        release.SetResult();
        await Task.WhenAll(first, second, third);

        Assert.Equal(0, activeConnections);
        Assert.Equal(8, maximumActiveConnections);
    }

    [Fact]
    public async Task Disposes_connections_and_releases_slot_when_cancelled()
    {
        var opened = new List<TestConnection>();
        using var cancellation = new CancellationTokenSource();
        var cancelOnDelay = true;
        var simulation = new BoundedFaultSimulation(
            _ =>
            {
                var connection = new TestConnection();
                opened.Add(connection);
                return ValueTask.FromResult<IAsyncDisposable>(connection);
            },
            (_, _) =>
            {
                if (!cancelOnDelay)
                    return Task.CompletedTask;
                cancelOnDelay = false;
                cancellation.Cancel();
                return Task.FromCanceled(cancellation.Token);
            });

        await Assert.ThrowsAnyAsync<OperationCanceledException>(
            () => simulation.RunAsync(cancellation.Token));

        Assert.Equal(4, opened.Count);
        Assert.All(opened, connection => Assert.True(connection.IsDisposed));
        await simulation.RunAsync(CancellationToken.None);
    }

    private static void UpdateMaximum(ref int maximum, int value)
    {
        int current;
        do
        {
            current = Volatile.Read(ref maximum);
            if (value <= current)
                return;
        } while (Interlocked.CompareExchange(ref maximum, value, current) != current);
    }

    private sealed class TestConnection : IAsyncDisposable
    {
        public bool IsDisposed { get; private set; }

        public ValueTask DisposeAsync()
        {
            IsDisposed = true;
            return ValueTask.CompletedTask;
        }
    }

    private sealed class CallbackConnection(Action onDispose) : IAsyncDisposable
    {
        public ValueTask DisposeAsync()
        {
            onDispose();
            return ValueTask.CompletedTask;
        }
    }
}
