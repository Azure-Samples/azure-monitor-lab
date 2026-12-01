# Gate-to-alert health model

`infra/health-model.bicep` is a partial model for the existing
`hm-g2a-gate-to-alert` in `rg-g2a-lab`, Central US. It adds the path, Event
Hubs, alert-engine, PostgreSQL and notifier entities, a pool anomaly entity,
and their relationships. It does not manage the existing root entity or its
alerts. Existing action groups and their receivers are not deployed.

The path has the 90-second degraded and 120-second unhealthy p95 signal.
Event Hubs uses Resource Health. The connection-pool signal adapts the B5
24-hour anomaly query; its Limited impact propagates an anomaly as Degraded.
The signal queries return no row when their source data is absent, but the
model's handling of missing data and missing individual replicas must still be
verified in Azure. PostgreSQL and notifier have no dedicated signals and can
be Unknown.

The engine failure-rate signal is not configured. The `alert.evaluate`
activity does not mark processing exceptions as errors, and the design does
not specify failure-rate thresholds. Instrument and verify failures, then
agree thresholds before adding that signal.

## Protected deployment

After review and merge, dispatch **Deploy gate-to-alert health model** on
`master`. With `apply=false`, the protected `g2a-deploy` job validates and
shows the what-if only. With `apply=true`, the plan runs first and a separate
protected job waits for approval before applying it. Review all changes and
the five scoped role assignments before approving. The workflow requires the
existing model in Central US and applies only to `rg-g2a-lab`; it does not
deploy the alert-foundation template or overwrite `ag-g2a-oncall`.

After deployment, read back entities, relationships, identity access and root
alerts. Verify signal evaluations, Unknown propagation, per-replica gaps,
state transitions, generated alert names and delivery. The current action
group had no email receiver at the last readback. Health-model alerts can
duplicate existing SLO and anomaly alerts, and active signals may incur cost.
Do not treat this partial model as proof of overall workload health.

References: [model Bicep](https://learn.microsoft.com/azure/azure-monitor/health-models/tutorial-bicep),
[entity schema](https://learn.microsoft.com/azure/templates/microsoft.cloudhealth/2026-11-01/healthmodels/entities),
[permissions](https://learn.microsoft.com/azure/azure-monitor/health-models/create#permissions-required),
[Resource Health](https://learn.microsoft.com/azure/service-health/resource-health-checks-resource-types),
and [entity alerts](https://learn.microsoft.com/azure/azure-monitor/health-models/alerts).
