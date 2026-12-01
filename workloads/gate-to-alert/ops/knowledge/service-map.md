# Gate-to-alert service map

## Business objective

Deliver tyre alerts within 120 seconds of the gate reading. Measure the 95th
percentile from `notifier` telemetry and report the query window and result.

## Request path

`gate-sim` publishes readings to Event Hubs namespace `evhns-g2a-*`, hub
`gate-readings`. `alert-engine` consumes readings, reads and writes the
`fleetregistry` PostgreSQL database, and calls the internal `notifier` app.
`fleet-portal` reads delivered alert summaries.

All four Container Apps send OpenTelemetry data to `appi-g2a`, backed by
`log-g2a`. Container Apps run in `cae-g2a` in `rg-g2a-lab`. PostgreSQL is in
Central US on private networking; do not enable public access.

## Normal operating bounds

- `alert-engine` has two fixed replicas and a PostgreSQL connection-pool
  maximum of 50 per replica.
- `gate-sim` and `fleet-portal` run one replica; `notifier` has internal
  ingress.
- The target p95 gate-to-alert time is below 120 seconds; the healthy baseline
  target is below 30 seconds.
- The runtime identities use managed identity. Do not request or introduce
  passwords, keys, or connection strings.

## Evidence sources

Use the live `AppTraces`, `AppDependencies`, and `AppMetrics` data in
`log-g2a`, Azure Monitor alerts scoped to `rg-g2a-lab`, and current Container
Apps and PostgreSQL resource readbacks. If evidence is absent, say "not
measured"; do not infer a value.
