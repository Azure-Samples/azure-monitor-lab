# gate-to-alert lab — DESIGN

Target design for the `g2a` workload in this repository (`workloads/gate-to-alert/`). Brand-neutral: all names are fictional (see B2). Section numbers (B0–B14) are referenced by the verification prompt and `docs/STATUS.md`.

## B0. Instructions to Copilot

1. Build in the phases of **B12**. After each phase, run that phase's acceptance checks (**B10**) and stop for review.
2. Use only the names in **B2**. Never write real company, partner or product names (other than Microsoft and Azure services) in code, resource names, tags, commit messages, issues, pull requests or docs.
3. Managed identity everywhere. No secrets in code, app settings or pipelines. GitHub Actions sign in to Azure with OIDC federation.
4. .NET 10 (LTS) for all services. PowerShell 7 for scripts. Terraform for infrastructure (azurerm 4.x, azapi 2.x). Where azurerm has no resource (health model, SRE Agent), use azapi or the documented Bicep/CLI path wrapped in a script. If this repository already uses Bicep, follow its convention instead.
5. Verify every Azure resource type, API version, metric name, table column and CLI command against current Microsoft Learn documentation before use. Wherever this brief says *verify*, record the result in `docs/VERIFIED.md`.
6. If you are extending an existing monitoring lab repository, put this workload under `workloads/gate-to-alert/` and keep its resources in their own resource group so the agent's scope and the alert review stay clean.
7. Keep the lab cheap and quiet (**B11**).

## B1. Goal and non-goals

**Goal:** a small, realistic tyre-telemetry workload — the *gate-to-alert path* — plus the operations layer around it (Azure Monitor, a health model, a seeded alert estate, Azure SRE Agent, the Azure Copilot Observability Agent), so a presenter can run one incident live in about 15 minutes and reset in about 5.

**Non-goals:** real device protocols, real email or SMS, Databricks, multi-region workload deployment (except the explicitly approved PostgreSQL network exception below), production hardening, a polished UI.

## B2. Names and fiction

| Item | Value |
|---|---|
| Workload | gate-to-alert lab · prefix `g2a` |
| Fleet operator (fictional) | Wide World Importers (WWI) |
| Depots | 24 depots in Texas — `DAL-01`…`DAL-08`, `HOU-01`…`HOU-08`, `SAT-01`…`SAT-08` — five gates each (120 gates) |
| Vehicles | 6,000 trucks and trailers, 6 tyres each |
| Gate firmware | `3.7` (baseline) · `3.8` (omits temperature when the sensor battery is below 15 %) |
| Alert engine versions | `1.14.2` (standard baseline) · `1.15.0` (bounded fault simulation; no connection leak) |
| SLO | 95 % of tyre alerts delivered ≤ 120 s after the gate read |
| Depot time zone | America/Chicago |
| Regions (parameters) | workload `southcentralus` · PostgreSQL `centralus` via the approved private-network exception · SRE Agent: any supported region (*verify*) |

## B3. Architecture

```
 gate-sim ──► Event Hubs: gate-readings (4 partitions) ──► alert-engine (Container Apps, 2 replicas)
                                                              │   ├─► PostgreSQL flexible server: fleetregistry
                                                              │   └─► notifier (Container Apps, internal HTTP) ─► alerts table
                                                              ▼
                                                  fleet-portal (Container Apps, external) reads alerts
 every service ── OpenTelemetry ──► Application Insights (workspace-based) ──► Log Analytics
 Azure Monitor: honest alerts + health model + seeded alert estate ──► action groups
 Azure SRE Agent (own resource group) ── managed scope: rg-g2a-lab ── connectors: Azure Monitor alerts, GitHub, Teams
```

**Approved PostgreSQL region exception:** the selected subscription cannot provision PostgreSQL in `southcentralus`. Keep the workload and Container Apps VNet in `southcentralus`; place PostgreSQL in `centralus` on a dedicated delegated subnet in `vnet-g2a-postgres`. Use global VNet peering and the same private DNS zone linked to both VNets. Do not enable public PostgreSQL access. The existing PostgreSQL subnet in `vnet-g2a` remains untouched.

| Resource | Name | Setting |
|---|---|---|
| Resource group (workload) | `rg-g2a-lab` | — |
| Resource group (agent) | `rg-g2a-agent` | — |
| Workload virtual network | `vnet-g2a` | `southcentralus` · `10.42.0.0/16` · Container Apps subnet `10.42.0.0/23` · private-endpoint subnet `10.42.2.32/27` |
| PostgreSQL virtual network | `vnet-g2a-postgres` | `centralus` · `10.43.0.0/16` · delegated PostgreSQL subnet `10.43.0.0/28` · globally peered to `vnet-g2a` |
| Log Analytics workspace | `log-g2a` | PerGB2018 · 30-day retention · daily cap 10 GB with an 80 % warning |
| Application Insights | `appi-g2a` | workspace-based |
| Event Hubs namespace | `evhns-g2a-{suffix}` | Standard, 1 TU · hub `gate-readings` (4 partitions, 1-day retention) · consumer group `alert-engine` |
| Storage account | `stg2a{suffix}` | Standard LRS · container `checkpoints` · Blob private endpoint in `vnet-g2a` · public network access disabled |
| Container registry | `acrg2a{suffix}` | Basic |
| Container Apps environment | `cae-g2a` | Consumption · logs to `log-g2a` |
| Container App | `alert-engine` | single revision mode · **min 2 / max 2 replicas** (fixed, so the simulation cap is predictable) · no ingress |
| Container App | `notifier` | min 1 / max 2 · internal ingress |
| Container App | `fleet-portal` | 1 replica · external ingress |
| Container App | `gate-sim` | 1 replica · no ingress |
| PostgreSQL flexible server | `psql-g2a-{suffix}` | `centralus` · Burstable B2s · current supported major version (*verify*) · Microsoft Entra authentication only · private access only · database `fleetregistry` |
| Action group | `ag-g2a-oncall` | email to the presenter |
| Action group | `ag-g2a-estate-noop` | no receivers — used by every seeded rule |
| Health model | `hm-g2a-gate-to-alert` | Azure Monitor health model (*verify* resource type and API version) |
| Azure SRE Agent | `sre-g2a` | in `rg-g2a-agent` · managed scope `rg-g2a-lab` |

**Identities (one user-assigned identity per app, least privilege)**
- `id-g2a-gatesim` — Azure Event Hubs Data Sender; PostgreSQL read-only role.
- `id-g2a-engine` — Azure Event Hubs Data Receiver; Storage Blob Data Contributor on `checkpoints`; PostgreSQL read/write on `vehicles`, `tyres`, `alerts`.
- `id-g2a-notifier` — PostgreSQL update on `alerts`.
- `id-g2a-portal` — PostgreSQL read-only.
- All four — AcrPull.
- SRE Agent identity — Reader on `rg-g2a-lab`; Monitoring Reader; Log Analytics Reader on `log-g2a`; **Container Apps Contributor on `alert-engine` only** (for the rollback). No other write.

## B4. Services

**Common to all services**
- OpenTelemetry with the Azure Monitor exporter. Resource attributes: `service.name`, `service.version` (= `APP_VERSION`), `deployment.environment=lab`, `vcs.commit.sha` (= `GIT_SHA`).
- Sampling: 100 % for the alert path and errors; 20 % for routine reads (configurable).
- Structured logging with message templates (attributes land in `Properties`).

### gate-sim (.NET worker)
- Loads depots, gates and vehicles from `fleetregistry` (read-only) at start.
- Emits gate passes at `GATE_READS_PER_SEC` (default 6) × `DEPARTURE_WAVE` (default 1). One pass = one vehicle with 6 tyres: pressure in kPa (normal 800–900), temperature in °C (15–45), sensor battery in % (5–100).
- `UNDERINFLATION_RATE` (default 0.03): share of passes with one tyre below the fleet minimum (these raise alerts).
- `FW38_SHARE` (default 0): share of gates on firmware 3.8, chosen deterministically by gate-id hash. On 3.8, `LOW_BATTERY_SHARE` (default 0.04) of readings omit temperature.
- `NIGHTLY_BURST` (default on): 03:00–03:20 UTC load burst that trips the noisy seeded rules once a day (B7) and resolves well before any demo.
- Message (JSON): `readId, gateId, depotId, firmware, vehicleId, readAt (UTC), tyres[{position, sensorId, pressureKpa, temperatureC|null, batteryPct}]`. Event Hubs application properties: `firmware`, `depotId`.
- Span `gate.read.send` with `gate.id`, `depot.id`, `gate.firmware`.

### alert-engine (.NET worker)
- `EventProcessorClient` on `gate-readings`, consumer group `alert-engine`, checkpoints in blob storage.
- `NpgsqlDataSource` with Entra token authentication (periodic password provider). Connection string: `Maximum Pool Size=50; Timeout=15; Command Timeout=10`.
- Standard path (temperature present, or `Features__ReadingFastPath=false`): `await using` the connection, load the vehicle profile, evaluate rules, insert the alert, call the notifier.
- **Bounded simulation (release 1.15.0)**, used only when firmware 3.8 readings omit temperature and `Features__ReadingFastPath=true`: acquire a per-replica concurrency slot, hold at most four read-only connections for at most 90 seconds, then dispose all connections and release the slot in `finally`. Cap the simulation at two concurrent events per replica (eight connections, versus the observed pool maximum of 50). This introduces real, measurable processing delay and pool use without leaking connections or exhausting the pool.
- Rules: low pressure (below fleet minimum), rapid loss (more than 20 kPa below the last reading for the same tyre — bounded in-memory cache), high temperature (above 75 °C) when present.
- Telemetry:
  - consumer span `alert.evaluate` (lands in `AppDependencies`) with `gate.firmware`, `reading.has_temperature`, `engine.path` (`standard`|`bounded-simulation`), `depot.id`, `vehicle.id`, `alert.type`;
  - Npgsql instrumentation for traces and connection-pool metrics: `db.client.connection.count` with `db.client.connection.state` (`used`|`idle`), and `db.client.connection.max`; verify ongoing telemetry against the live Azure export;
  - histogram `ingest.lag` (seconds, now minus Event Hubs enqueued time); counter `alerts.raised`.
- Log unexpected database exceptions with the read context. The bounded simulation must never exhaust the pool or swallow exceptions.

### notifier (.NET minimal API)
- `POST /deliver {alertId, depotId, vehicleId, tyrePosition, type, readAt}`.
- Simulate delivery (50–150 ms), set `delivered_at`, compute `gate_to_alert_ms`, set `late = gate_to_alert_ms > 120000`.
- Log `AlertDelivered {AlertId} {DepotId} {Region} {Firmware} {GateToAlertMs} {Late}`; histogram `alert.gate_to_alert` (ms) with `depot.id`, `region`.

### fleet-portal (.NET minimal API + one static page)
- `GET /api/depots/summary?minutes=30` — per depot: alerts, on time, late, p95.
- `GET /api/alerts/recent?limit=50`.
- One plain HTML/JS page, no framework: "Fleet Portal (lab) · Wide World Importers", depot tiles (on time vs late), the latest alerts, refresh every 10 s. Neutral styling.

### Data model — PostgreSQL `fleetregistry`
- `depots(id, name, region, tz)`, `gates(id, depot_id, firmware)`, `vehicles(id, depot_id, kind)`, `tyres(vehicle_id, position, sensor_id, min_pressure_kpa)`,
  `alerts(id, vehicle_id, tyre_position, type, read_at, raised_at, delivered_at, gate_to_alert_ms, late, depot_id, firmware, engine_path, app_version)`.
- `scripts/seed-registry.ps1` (idempotent): 24 depots, 120 gates, 6,000 vehicles.
- Nightly job deletes alerts older than 7 days.

## B5. Telemetry contract and queries

*Verify* table and column names in the workspace; OpenTelemetry attributes land in `Properties`.

**SLI — p95 gate-to-alert, 1-minute bins**
```kusto
AppTraces
| where AppRoleName == 'notifier' and Message has 'AlertDelivered'
| extend ms = todouble(Properties.GateToAlertMs)
| summarize p95 = percentile(ms, 95), alerts = count() by bin(TimeGenerated, 1m)
```

**SLO alert `slo-gate-to-alert-p95`** — log search, every 5 min, Sev 1, `ag-g2a-oncall`
```kusto
AppTraces
| where TimeGenerated > ago(10m)
| where AppRoleName == 'notifier' and Message has 'AlertDelivered'
| summarize p95 = percentile(todouble(Properties.GateToAlertMs), 95)
| where p95 > 120000
```

**Anomaly alert `anomaly-registry-connections`** — log search, every 5 min, Sev 2, query range 1 day (*verify* limits). Works on day one: the band comes from the last 24 hours, not from a three-day learning period.
```kusto
AppMetrics
| where TimeGenerated > ago(24h)
| where AppRoleName == 'alert-engine'
| where Name == 'db.client.connection.count'
| where tostring(Properties['db.client.connection.pool.name']) == 'alert-engine'
| where tostring(Properties['db.client.connection.state']) == 'used'
| make-series used = max(Max) default = 0 on TimeGenerated from ago(24h) to now() step 1m by AppRoleInstance
| extend (flag, score, baseline) = series_decompose_anomalies(used, 3.0, -1, 'linefit')
| mv-expand TimeGenerated to typeof(datetime), used to typeof(double), flag to typeof(int), baseline to typeof(double)
| where TimeGenerated > ago(6m) and flag == 1 and used > 2 * baseline
| summarize hits = count() by AppRoleInstance
| where hits >= 2
```
The live Npgsql instruments are `db.client.connection.count` (states `used` and
`idle`) and `db.client.connection.max`; the count is in `AppMetrics.Max` and
the maximum pool size observed is 50 per replica.

**Dynamic-threshold rule `dyn-registry-active-connections`** — metric alert on the PostgreSQL `active_connections` platform metric, dynamic threshold, medium sensitivity, Sev 2. Alerts only after three days and 30 samples of data; keep it for later sessions.

**Segmentation the agent must be able to reproduce**
```kusto
AppDependencies
| where AppRoleName == 'alert-engine' and Name == 'alert.evaluate'
| summarize n = count(), failed = countif(Success == false), p95 = percentile(DurationMs, 95)
    by firmware = tostring(Properties['gate.firmware']),
       hasTemperature = tostring(Properties['reading.has_temperature']),
       path = tostring(Properties['engine.path'])
```

**Health model `hm-g2a-gate-to-alert`** (*verify* schema): entities Event Hubs, alert-engine, PostgreSQL, notifier; root = gate-to-alert path. Signals: SLI p95 (degraded > 90 s, unhealthy > 120 s), pool usage (anomaly query or learned threshold), alert-engine failure rate, Event Hubs Resource Health. Health alerts → `ag-g2a-oncall`, names prefixed `health-`.

## B6. The fault

**Inject (T+0)** — `scripts/inject.ps1 -ResourceGroup rg-g2a-lab -Release 1.15.0 -FirmwareShare 0.35 -LowBatteryShare 0.04 -Wave 3 -WaveMinutes 25`
1. `release.ps1 -Version 1.15.0` — update `alert-engine`: `APP_VERSION=1.15.0`, `GIT_SHA=<merge SHA of the bounded-simulation PR>`, `Features__ReadingFastPath=true` → new revision. Write an Application Insights release annotation with version, SHA and PR link (*verify* current method).
2. `firmware.ps1 -Share 0.35 -LowBattery 0.04` — update `gate-sim` environment.
3. `wave.ps1 -Multiplier 3 -Minutes 25` — departure wave, then automatic revert.
4. Print T+0 in UTC and depot time, plus the expected timeline below.

**Safety bound:** this is a controlled simulation, not a connection leak. Only
firmware 3.8 readings without temperature enter the path. Each affected event
may hold at most four read-only connections for 90 seconds; no more than two
faulted events per replica may do so concurrently. Every connection is
`await using`-scoped and the concurrency slot is released in `finally`,
including cancellation and errors. The resulting maximum is eight of the
observed 50 pool connections per replica. The path never exhausts the pool,
performs no writes other than the normal alert workflow, and is enabled only
for the G2A lab.

**Expected timeline (defaults)**

| T+ (min) | What happens | Where it shows |
|---|---|---|
| 0 | release 1.15.0 + firmware cohort + departure wave | new revision, release annotation |
| 1–6 | bounded pool usage rises, capped at 8 per replica | pool metric; PostgreSQL `active_connections` |
| 3–6 | `anomaly-registry-connections` fires | Sev 2 alert; health model degraded |
| 4–7 | SRE Agent opens a thread from the alert | agent portal, Teams |
| ~6 | fault slots are occupied; later reads queue; no pool is exhausted | `ingest.lag`; connection-pool metrics |
| 8–13 | p95 > 120 s; `slo-gate-to-alert-p95` fires | Sev 1 alert; health model unhealthy; late alerts in fleet-portal |
| 9–14 | agent posts root cause and the rollback proposal | approval card |
| approval + 3 | revision 1.14.2 live; bounded leases close; backlog drains; p95 < 120 s | health model healthy |

**Rollback** (the agent's proposal; fallback `rollback.ps1`) — `APP_VERSION=1.14.2`, `Features__ReadingFastPath=false`, `GIT_SHA=<1.14.2 SHA>` → new revision; old replicas stop and their connections close.

**Reset** (`reset.ps1`) — rollback + `FW38_SHARE=0` + `DEPARTURE_WAVE=1`; wait until p95 < 30 s for 5 minutes; print READY.

**Rehearse** (`rehearse.ps1`) — inject, wait for the agent thread, print its link, reset. Run 60–90 minutes before a session; keep that thread as the fallback.

**Repository history the agent must find**
- Tag `alert-engine-v1.14.2`.
- Merged PR "alert-engine: bounded fault simulation for firmware 3.8 readings" with the capped path above behind the flag, a CHANGELOG entry for 1.15.0 and tag `alert-engine-v1.15.0`.
- Do not create a fix branch for a nonexistent leak. The response is to disable the bounded simulation through the approved rollback; any code change remains reviewable as a PR.

## B7. The seeded alert estate

Every seeded rule: tag `estate=seed`, action group `ag-g2a-estate-noop`, and never a name starting with `slo-`, `anomaly-` or `health-` (so none triggers the response plan).

| Category | Count | How | Intended outcome |
|---|---|---|---|
| Duplicates | 36 | 3–4 rules per metric on the same target with different names and thresholds | Retire all but one, or merge |
| Orphans | 18 | alerts on cheap temporary resources (public IPs, storage accounts), then delete the resources | Retire |
| Silent static | 48 | fixed thresholds that never trip (e.g. storage > 95 %) | Merge into the health model, or retire |
| Noisy | 12 | low thresholds on metrics tripped by the nightly burst | Tune to a learned threshold |
| Overlapping log search | 18 | exception-count queries with different thresholds, 15-minute frequency | Merge into one |
| Activity log | 8 | e.g. any write in the resource group | Keep two, retire the rest |
| Keepers | 10 | Resource Health, SLO, anomaly and health-model alerts | Keep |

About 150 rules. Mix naming styles as if several people wrote them (`cpu-high-alert-engine`, `ALERT - PG CPU 90`, `copy of cpu-high`, `test-mem-85`, `ops_pg_conn_80`); leave some without an `owner` tag. Write `infra/estate/expected.json` with the intended outcome per rule. `-Scale 2` doubles the estate.

## B8. Azure SRE Agent configuration

Automate what the documentation supports (agent resource, identity, role assignments, optional VNet integration — Bicep/CLI). For connectors, response plans, scheduled tasks and tool policies use a documented API or CLI where one exists; otherwise generate `ops/SETUP-CHECKLIST.md` with the copy-paste texts below.

**B8.1 Agent** — `sre-g2a` in `rg-g2a-agent`; supported region (*verify*); model provider set explicitly and recorded in `docs/VERIFIED.md` (it sets the AAU rates); monthly active-flow AAU limit 2,000 for the lab (*verify* the minimum).

**B8.2 Connectors** — Azure Monitor alerts for `rg-g2a-lab` as the incident platform · this GitHub repository through a GitHub App · Teams channel `gate-to-alert-ops (lab)` — with chat approvals if the Teams preview is enabled in the tenant, otherwise notifications plus approvals in the agent portal.

**B8.3 Knowledge** — upload from `ops/knowledge/`:
- `service-map.md` — components, dependencies, fictional owning teams, normal ranges, the SLO.
- `runbook-gate-to-alert.md` — investigation order and the B5 queries.
- `change-policy.md` — allowed with approval: roll back `alert-engine` to its previous version; restart an `alert-engine` revision. Never: restart, scale, stop or fail over the database; network or firewall changes; role assignments; deletes; anything outside `rg-g2a-lab`.

**B8.4 Response plan — `gate-to-alert degraded`** · trigger: Azure Monitor alerts in `rg-g2a-lab` named `slo-*`, `anomaly-*` or `health-*`, severity 0–2 · run mode: **Review**

```text
You are the on-call operations engineer for the gate-to-alert path of a tyre-telemetry platform.
Gate reads arrive in Event Hubs (gate-readings); the alert-engine Container App evaluates them using
the fleetregistry PostgreSQL database; the notifier delivers tyre alerts. Business target: 95 % of
tyre alerts delivered within 120 seconds of the gate read. Use the knowledge files service-map,
runbook-gate-to-alert and change-policy.

1. Start with business impact: current p95 gate-to-alert, late alerts in the last 15 minutes,
   affected depots and regions.
2. Check each hop in order and say what you ruled out: Event Hubs (incoming, outgoing, throttling),
   alert-engine (replicas, restarts, exceptions, dependency durations, ingest lag), PostgreSQL (CPU,
   memory, active connections, connection waits), notifier (failures, latency).
3. Segment slow or failed reads by gate.firmware, reading.has_temperature, engine.path, depot.id and
   service.version.
4. List every change in the last 24 hours: Container Apps revisions and environment-variable changes,
   release annotations, merges to main in the connected repository. Correlate them with the start of
   the anomaly.
5. If a code change correlates, read the diff and name the file, method and line that explain it.
6. Propose the smallest reversible mitigation first, with the exact command, why, blast radius, how to
   undo, and the identity that will run it. Wait for approval. Never propose database restarts,
   scaling or failover.
7. After the mitigation, verify recovery with the gate-to-alert query for 5 minutes and post the result.
8. Post a summary to the Teams channel: impact, root cause, evidence links, action taken, follow-ups.
   Open a GitHub issue labelled sre-agent with the evidence and the code location. If this incident
   had no early signal, propose one health-model or alert change as a pull request against /infra.
   Never apply monitoring changes directly.
Link every claim to the query or source that supports it.
```

**B8.5 Scheduled task — `alert estate review`** · Mondays 07:00 America/Chicago, plus on demand · run mode: Autonomous (read, post, open pull requests only)

```text
Review every alert rule in rg-g2a-lab: metric, log search and activity log alerts, including rules
whose target no longer exists. For each rule determine: how often it fired in the last 30 days
(Azure Resource Graph alertsmanagementresources); whether a person acknowledged or closed any of
those alerts; whether another rule watches the same signal on the same target; whether its target
still exists; whether a fixed threshold sits on a metric with a daily pattern.
Classify each rule as Retire, Merge (into the gate-to-alert health model as a signal), Tune (fixed to
dynamic threshold) or Keep, with one line of evidence.
Post to the Teams channel: totals per outcome, the ten noisiest rules, the oldest orphans.
Open one pull request against /infra/alerts that implements Retire and Tune as code, grouped by
outcome, and lists Merge candidates in the description. Change nothing directly in Azure.
```

**B8.6 Scheduled task — `departure readiness`** · daily 05:00 America/Chicago · run mode: Autonomous (read and post only)

```text
Before the departure wave, check the gate-to-alert path: p95 over the last 30 minutes, ingest lag,
alert-engine connection-pool headroom per replica, exceptions in the last hour, active alerts.
Post one line to the Teams channel: READY or NOT READY, the single main reason if not ready, and a
link to the evidence.
```

**B8.7 Tool access policies and hooks**
- *Allow:* read and query tools (Log Analytics, Application Insights, metrics, Resource Graph, `az … show|list`), GitHub read, Teams post.
- *Ask:* any Azure write; GitHub pull request creation.
- *Deny:* `az … delete`; `az postgres flexible-server restart|update|stop`; `az network …`; `az role assignment …`.
- *Hook:* before any tool runs, block commands that target resources outside `rg-g2a-lab`.

**B8.8 Optional previews** (enable only if available in the tenant): SRE Agent in Teams chat; Microsoft Entra Agent ID for the agent.

## B9. Azure Copilot Observability Agent

- **On demand (no setup):** *Investigate* on the fired alert; chat from `appi-g2a`. Users need Azure Copilot access.
- **Optional (preview):** an Observability Agent resource in a supported region, with an Azure Monitor workspace in the same region; scope `appi-g2a`; autonomous correlation on, automatic investigation off; custom instructions from `ops/observability-agent/instructions.md` (the path, which alerts belong together, gate-to-alert is the business-critical signal). Provision through the portal or ARM/Bicep (*verify*).

## B10. Acceptance checks

1. Baseline for 30 minutes: p95 gate-to-alert < 30 s; no fired `slo-*` or `anomaly-*` alerts. Confirm PostgreSQL private DNS resolution and connectivity from Container Apps over the peering, and Blob checkpoint access through its private endpoint; public network access remains disabled.
2. After inject: anomaly alert ≤ 8 min; SLO alert ≤ 15 min; SRE Agent thread created automatically from an alert.
3. The agent's summary names firmware 3.8, release 1.15.0 (or its PR), and the code location of the bounded, non-leaking fault simulation. It reports measured pool headroom and lag without claiming a connection leak.
4. Approving the rollback brings p95 below 120 s within 5 minutes.
5. `reset.ps1` returns to baseline within 5 minutes, three times in a row.
6. Estate review: counts per outcome within ±10 % of `expected.json`; one pull request with grouped changes.
7. Agent consumption shows the threads and their AAU.
8. `export-links.ps1` writes `lab-links.json`; importing it into the guided page fills every link.
9. Daily lab spend stays within the B11 expectations.

## B11. Cost guardrails

- Fixed replica counts; one replica for fleet-portal and gate-sim.
- PostgreSQL Burstable B2s. `pause.ps1` / `resume.ps1` for idle days (pausing interrupts learned baselines).
- Event Hubs Standard, 1 TU, 1-day retention.
- 20 % sampling on routine reads; Log Analytics daily cap 10 GB with an 80 % warning — the cap must never trip during a session.
- Seeded log search rules at 15-minute frequency.
- One SRE Agent with a monthly active-flow cap and only the scheduled tasks above. Always-on billing runs while the agent exists: delete it when the engagement ends.
- `teardown.ps1` removes everything.

## B12. Build order

| Phase | Build | Accept |
|---|---|---|
| 1 · Workload and telemetry | Bicep for `rg-g2a-lab` and the approved private PostgreSQL region exception; the four services; registry seed; baseline traffic; GitHub Actions build, push and deploy with OIDC | B10.1 |
| 2 · Fault and scripts | bounded fault-simulation code and flag, PR history and tags; `inject`, `release`, `firmware`, `wave`, `rollback`, `reset`, `rehearse`, `export-links` | B10.2–5, with B10.3 describing the non-leaking simulation |
| 3 · Operations layer | SLO, anomaly, dynamic-threshold and health alerts; health model; seeded estate and `expected.json`; SRE Agent resource, identity, roles, connectors, knowledge, response plan, scheduled tasks, tool policies, cap; `SETUP-CHECKLIST.md` | B10.2–8 |
| 4 · Optional | Observability Agent resource | — |

**Minimum for Wednesday 2 December** (if time is short): phases 1 and 2; from phase 3 the SLO and anomaly alerts, the SRE Agent with its response plan, GitHub and Teams (or portal approvals), and about 60 seeded rules with the estate review run once before the session. The health model and the dynamic-threshold rule can follow; the guided page has fallbacks for both.

## B14. `lab-links.json` (written by `export-links.ps1`, imported by the guided page)

The `region` field below is the workload region (`southcentralus`); PostgreSQL is in `centralus`.

```json
{
  "tenantId": "", "subscriptionId": "", "resourceGroup": "rg-g2a-lab", "region": "southcentralus",
  "alertEngineApp": "alert-engine", "appInsights": "appi-g2a", "workspace": "log-g2a",
  "anomalyAlert": "anomaly-registry-connections", "sloAlert": "slo-gate-to-alert-p95",
  "fleetPortalUrl": "", "healthModelUrl": "", "alertsUrl": "", "appInsightsUrl": "",
  "alertEngineUrl": "", "sreAgentUrl": "", "agentConsumptionUrl": "", "estateTaskUrl": "",
  "teamsChannelUrl": "", "repoUrl": ""
}
```
