# Gate-to-alert investigation runbook

## Investigation order

1. Establish impact from delivered alerts, late alerts, affected depots, and
   regions. Use a named time window and live queries.
2. Check Event Hubs incoming and outgoing traffic, throttling, and ingest lag.
3. Check `alert-engine` replicas, restarts, exceptions, dependency durations,
   evaluation latency, and connection-pool headroom.
4. Check PostgreSQL health, active connections, waits, and query duration.
   Never restart, scale, stop, or fail over the database.
5. Check `notifier` failures and delivery latency.
6. Segment evaluation spans by `gate.firmware`,
   `reading.has_temperature`, `engine.path`, `depot.id`, and
   `service.version`.
7. Review Container Apps revisions and environment changes, release
   annotations, and repository merges for the preceding 24 hours.
8. Propose only a reversible, G2A-scoped mitigation. State the evidence,
   command, identity, blast radius, and rollback. Wait for approval in the
   Azure SRE Agent portal.
9. After an approved change, verify five minutes of live recovery evidence.
   Do not claim recovery without query results.

## SLI query

```kusto
AppTraces
| where AppRoleName == 'notifier' and Message has 'AlertDelivered'
| extend ms = todouble(Properties.GateToAlertMs)
| summarize p95 = percentile(ms, 95), alerts = count() by bin(TimeGenerated, 1m)
```

## Segmentation query

```kusto
AppDependencies
| where AppRoleName == 'alert-engine' and Name == 'alert.evaluate'
| summarize n = count(), failed = countif(Success == false), p95 = percentile(DurationMs, 95)
    by firmware = tostring(Properties['gate.firmware']),
       hasTemperature = tostring(Properties['reading.has_temperature']),
       path = tostring(Properties['engine.path'])
```

Only quote measurements that the live query returns. Mark missing attributes or
values as "not measured".
