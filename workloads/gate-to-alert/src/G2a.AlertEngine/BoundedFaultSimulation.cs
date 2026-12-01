using System.Diagnostics;

namespace G2a.AlertEngine;

internal sealed class BoundedFaultSimulation
{
    internal const int MaximumConcurrentEvents = 2;
    internal const int ConnectionsPerEvent = 4;
    internal static readonly TimeSpan MaximumDuration = TimeSpan.FromSeconds(90);

    private readonly SemaphoreSlim _slots = new(MaximumConcurrentEvents, MaximumConcurrentEvents);
    private readonly Func<CancellationToken, ValueTask<IAsyncDisposable>> _openReadOnlyConnection;
    private readonly Func<TimeSpan, CancellationToken, Task> _delay;

    internal BoundedFaultSimulation(Npgsql.NpgsqlDataSource dataSource)
        : this(
            cancellationToken => OpenReadOnlyConnectionAsync(dataSource, cancellationToken),
            Task.Delay)
    {
    }

    internal BoundedFaultSimulation(
        Func<CancellationToken, ValueTask<IAsyncDisposable>> openReadOnlyConnection,
        Func<TimeSpan, CancellationToken, Task> delay)
    {
        _openReadOnlyConnection = openReadOnlyConnection;
        _delay = delay;
    }

    internal async Task RunAsync(CancellationToken cancellationToken)
    {
        await _slots.WaitAsync(cancellationToken);
        try
        {
            using var leaseTimeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
            leaseTimeout.CancelAfter(MaximumDuration);
            var startedAt = Stopwatch.GetTimestamp();
            try
            {
                await using var connection1 = await _openReadOnlyConnection(leaseTimeout.Token);
                await using var connection2 = await _openReadOnlyConnection(leaseTimeout.Token);
                await using var connection3 = await _openReadOnlyConnection(leaseTimeout.Token);
                await using var connection4 = await _openReadOnlyConnection(leaseTimeout.Token);
                var remaining = MaximumDuration - Stopwatch.GetElapsedTime(startedAt);
                if (remaining > TimeSpan.Zero)
                    await _delay(remaining, leaseTimeout.Token);
            }
            catch (OperationCanceledException) when (
                leaseTimeout.IsCancellationRequested && !cancellationToken.IsCancellationRequested)
            {
            }
        }
        finally
        {
            _slots.Release();
        }
    }

    private static async ValueTask<IAsyncDisposable> OpenReadOnlyConnectionAsync(
        Npgsql.NpgsqlDataSource dataSource,
        CancellationToken cancellationToken)
    {
        var connection = await dataSource.OpenConnectionAsync(cancellationToken);
        try
        {
            await using var command = new Npgsql.NpgsqlCommand(
                "set default_transaction_read_only = on",
                connection);
            await command.ExecuteNonQueryAsync(cancellationToken);
            return connection;
        }
        catch
        {
            await connection.DisposeAsync();
            throw;
        }
    }
}
