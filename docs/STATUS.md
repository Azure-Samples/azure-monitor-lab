# Gate-to-alert status (Phase 2 verified; Phase 3 partially deployed)

Azure audit date: 2026-12-01; telemetry snapshot through `18:37:19Z`;
application and annotation readback at `20:19Z`.
Scope: the selected subscription and only `rg-g2a-lab` and `rg-g2a-agent`.
Live GitHub readback at `20:39Z`: PRs #17–#21 are merged. Release run
`46734720777` completed successfully after its protected `g2a-deploy`
approval. `alert-engine--0000004` is healthy and active on image/SHA
`d5544c61699ea0054b5e698dabf6975d73cf2183`, version `1.15.0`, with two
replicas and `Features__ReadingFastPath=false`. The documented annotation-list
GET returned the deployment annotation at `20:16:08Z` (ID
`a96c0bed-ae98-4582-923d-571cc58032ec`). Phase 3 run `46737029834` failed
before apply at the exact-scope guard; PR #21 fixed its suppressed default CLI
output. Rerun `46739256552` passed scope validation and what-if, deployed the
alert foundation, then partially applied the seed estate before Azure rejected
`silent-storage-capacity`: Storage `UsedCapacity` does not accept a 15-minute
metric window. Live Resource Graph shows both action groups, both intended
SLO/anomaly rules, and 59 of 60 seed rules. No resources were deleted.
PR #15 fixed Docker startup; PR #16 added private checkpoint connectivity.
PR #17's bounded simulation is merged and deployed with the simulation
disabled.
PR #18 merged at `f3f1f3e1a453e1c527db15e5b94f6d66c9d6c1a9`; its alert
foundation and knowledge files are in `master`; Azure deployment and portal
configuration remain pending. PR #19 merged the 60-rule seed manifest and
Bicep deployment; its Azure deployment is also pending.
PostgreSQL is in Central US under the approved private-network exception. The
Blob private endpoint is `Succeeded`/`Approved`, its DNS link is `Completed`,
Storage public access remains disabled, and `alert-engine` is processing
readings on healthy revision `alert-engine--0000004`. The other three apps
remain at their previously read-back `APP_VERSION=0.1.0`;
`rg-g2a-agent` is still absent.

§B10.1 passed on the refreshed baseline: the last 30 minutes contain 279
delivered alerts with p95 249.7409 ms, and the latest event is at `18:37:19Z`.
Resource Graph found no `slo-*` or `anomaly-*` alert rules, so none of those
target alerts could have fired in the baseline window. The corrected
segmentation query returned 9,752 live `alert.evaluate` spans, zero failed,
p95 51.31 ms, with firmware 3.7, temperature present, and the standard path.
The broader Phase 1 audit still has partial items, including unverified gate
and vehicle table counts. A database-backed Container Apps GET returned 24
depot rows over the configured PostgreSQL hostname, confirming name resolution
and connectivity over the peering. No SLO/anomaly rules or agent settings are
present; costs and AAU remain unmeasured.

| Area | Item | Expected | Found | Status | Evidence (command or query + key result) | Next action |
|---|---|---|---|---|---|---|
| A · Workload and telemetry | `rg-g2a-lab` | Workload resource group | Exists in `southcentralus`; 30 resources deployed | Done | `az resource list --resource-group rg-g2a-lab` → 30; `gh run view 46707096563` → completed successfully | B10.1 passed; proceed to Phase 2 |
| A · Workload and telemetry | `rg-g2a-agent` | Agent resource group | Not found in selected subscription | Missing | `az group show --name rg-g2a-agent ...` → `ResourceGroupNotFound`; scoped `az graph query` → 0 records | Verify agent region/provider availability in the portal before Phase 3 deployment |
| A · Workload and telemetry | Workload and PostgreSQL VNets | South Central workload `/23` plus private-endpoint `/27`; Central US PostgreSQL delegated `/28`; global peering and private DNS links | Both VNets/subnets exist; reciprocal peerings are `Connected`; PostgreSQL and Blob DNS links are `Completed`; database-backed request succeeds from Container Apps | Done | `az network` show/list reads plus Fleet Portal DB-backed GET → HTTP 200 for 24 depots using configured PostgreSQL hostname | None; resolved IP was not separately queried |
| A · Workload and telemetry | `log-g2a` | PerGB2018, 30-day retention, 10 GB/day cap, 80% warning | PerGB2018, 30 days, 10 GB/day confirmed; no 80% warning rule found | Partial | `az monitor log-analytics workspace show` → `PerGB2018`, `retentionInDays: 30`, `dailyQuotaGb: 10`; alert-rule Resource Graph query → 0 expected rules | Add and verify the 80% warning in the operations phase |
| A · Workload and telemetry | `appi-g2a` | Workspace-based Application Insights | Component is workspace-based and linked to `log-g2a` | Done | `az resource show ... Microsoft.Insights/components` → `WorkspaceResourceId` points to `log-g2a` | None |
| A · Workload and telemetry | Event Hubs | Standard, 1 TU; `gate-readings`, 4 partitions, 1-day retention; `alert-engine` consumer group | Standard, capacity 1; hub has 4 partitions and 1-day retention; `alert-engine` consumer group exists | Done | `az eventhubs namespace/eventhub show` and consumer-group `list` → expected SKU, capacity, partition count, retention, and group | None |
| A · Workload and telemetry | Storage checkpoints | Standard LRS account and `checkpoints` container | Standard_LRS StorageV2 account; `checkpoints` exists; public network access disabled | Done | `az storage account show` and `az storage container-rm list` → expected SKU and container; identity readback confirms engine's container-scoped Blob Data Contributor | None |
| A · Workload and telemetry | Checkpoint storage network path | Blob private endpoint in workload VNet; `privatelink.blob.core.windows.net`; public network access disabled | `pe-g2a-checkpoints` is `Succeeded`/`Approved`; DNS link `Completed`; private A record exists; public access disabled | Done | `az network private-endpoint show`, DNS zone/link/record reads, and last-10-minute `AppDependencies` → 3,305 successful Azure Blob operations, 0 failed | None |
| A · Workload and telemetry | ACR | Basic registry | Basic; admin user disabled | Done | `az acr show` → `sku: Basic`, `adminUserEnabled: false`; four app identities have registry-scoped `AcrPull` | None |
| A · Workload and telemetry | `cae-g2a` | Consumption environment logging to `log-g2a` | Environment is `Succeeded` in `southcentralus`; configured workspace ID matches `log-g2a` | Done | `az containerapp env show` → `provisioningState: Succeeded`, workspace ID `10986373-b749-42fa-bd18-6e96e85831d8` | None |
| A · Workload and telemetry | `alert-engine` | Single revision; fixed min=max=2; no ingress; running expected image and settings | Healthy active revision `alert-engine--0000004`; image tag/GIT_SHA `d5544c61699ea0054b5e698dabf6975d73cf2183`; `APP_VERSION=1.15.0`; fast-path flag `false`; 2 replicas | Done | `az containerapp show` and `az containerapp revision show` at `20:19Z` → healthy, active, expected image, version, SHA, and flag | Keep fast path disabled until Phase 3 and B10 checks pass |
| A · Workload and telemetry | `notifier` | Internal ingress; min 1/max 2 | Internal ingress (`external: false`), 1 replica, healthy/running | Done | `AppTraces` SLI query → 279 `AlertDelivered` records in 30 minutes, p95 249.7409 ms | None |
| A · Workload and telemetry | `fleet-portal` | External ingress; one replica | External ingress; 1 replica, healthy/running; health and database-backed summary endpoints return HTTP 200 | Done | Fleet Portal `/healthz` and `/api/depots/summary?minutes=1` GETs → HTTP 200 | Confirm telemetry-backed views once `alert-engine` is processing |
| A · Workload and telemetry | `gate-sim` | One replica; no ingress; 03:00–03:20 UTC nightly burst | One replica; no ingress; `APP_VERSION=0.1.0`; `NIGHTLY_BURST` enabled | Partial | `az containerapp show` and simulator schedule; next burst ends 4h40m before demo | Verify burst completion and baseline recovery before the demo |
| A · Workload and telemetry | PostgreSQL and `fleetregistry` | Burstable B2s; Entra-only; 24 depots, 120 gates, 6,000 vehicles | Central US PostgreSQL 16, Burstable B2s, Entra auth enabled/password auth disabled, public access disabled; database exists; GET returns 24 depots; gates/vehicles not read back | Partial | `az postgres flexible-server show/db list` → Ready, `Standard_B2s`, Entra-only, `fleetregistry`; Fleet Portal DB-backed GET → HTTP 200, 24 rows; seed execution → `Succeeded`; seven-day `ContainerAppConsoleLogs_CL` query → 0 registry-seed completion messages | Read back gate and vehicle counts through an approved read-only in-network query |
| A · Workload and telemetry | Four app identities and roles | Four §B3 runtime identities; only least-privilege app roles; AcrPull | Four runtime identities match the expected Azure RBAC roles/scopes. Separate approved `id-g2a-bootstrap` exists as PostgreSQL Entra administrator with no Azure RBAC; DB grants themselves were not read back. No broader app Azure role found | Partial | `az role assignment list --assignee-object-id ... --all` → engine: AcrPull, checkpoint-container Blob Data Contributor, hub Data Receiver; gate-sim: AcrPull, hub Data Sender; notifier/portal: AcrPull only; bootstrap: none | Verify PostgreSQL database grants from an approved read-only in-network path |
| A · Workload and telemetry | SLI telemetry, last 30 minutes | Run §B5 SLI query; report row count and current p95 | 279 delivered alerts; p95 249.7409 ms; latest event `18:37:19Z` | Done | `AppTraces` SLI query over 30 minutes → 279, p95 249.7409 ms; no `slo-*` or `anomaly-*` rules exist | B10.1 baseline accepted; continue Phase 2 |
| A · Workload and telemetry | Segmentation attributes | `gate.firmware`, `reading.has_temperature`, and `engine.path` present in §B5 segmentation query | 9,752 `alert.evaluate` spans; all three attributes populated; firmware 3.7, temperature present, standard path | Done | Corrected `AppDependencies` query over 30 minutes → 9,752, 0 failed, p95 51.31 ms | Phase 2 must generate the distinct fault-path evidence safely |
| A · Workload and telemetry | Npgsql connection-pool metric | Identify actual emitted metric and state attribute | `db.client.connection.count` with `used`/`idle`; `db.client.connection.max`; pool `alert-engine`; capacity 50 per replica, max used observed 1 | Done | `AppMetrics` over 10 minutes, grouped by name/state/replica using `Max` → live values and dimensions | Use the verified instrument and state in the anomaly query |
| A · Workload and telemetry | GitHub Actions build/push/deploy with OIDC | Gate-to-alert-specific workflow; report its latest run | Phase 2 release run `46734720777` succeeded with OIDC; app and annotation verified | Done | `gh run view 46734720777` → all jobs succeeded; Azure readbacks confirm revision `alert-engine--0000004` and annotation `a96c0bed-ae98-4582-923d-571cc58032ec` | Continue to Phase 3 deployment |
| B · Fault and scripts | Controlled scenario workflow | Protected OIDC dispatch, master-only, scoped to `rg-g2a-lab`; tests before Azure actions | Phase 2 run `46734720777` succeeded; Phase 3 rerun `46739256552` passed scope and what-if but failed during seed apply | Partial | `gh run view 46739256552 --log-failed` → `silent-storage-capacity` rejected at PT15M; alert foundation deployed and 59 seed rules exist | Merge the `UsedCapacity` window fix and rerun the protected Phase 3 workflow |
| A · Workload and telemetry | Latest repository workflow runs (context only) | Build and deployment run for this workload | Latest G2A deployment run `46707096563` succeeded | Done | `gh run view 46707096563` → `completed`, conclusion `success` | None |
| B · Fault and scripts | Bounded 1.15.0 fault simulation | §B6 path behind `Features__ReadingFastPath`, with bounded concurrency and disposal | PR #17 merged and deployed; fast path remains disabled | Partial | `az containerapp show` → image SHA `d5544c61699ea0054b5e698dabf6975d73cf2183`, version `1.15.0`, flag `false` | Keep disabled until Phase 3 and B10 checks pass |
| B · Fault and scripts | Release tags | `alert-engine-v1.14.2` and `alert-engine-v1.15.0` | Neither local nor remote tag found | Missing | `git tag --list 'alert-engine-v*'` and `git ls-remote --tags origin 'refs/tags/alert-engine-v*'` → no matches | Establish tags as part of Phase 2 history |
| B · Fault and scripts | Merged bounded-simulation PR | Merged PR titled “alert-engine: bounded fault simulation for firmware 3.8 readings” | PR #17 merged at `26a3764837f0d157ff3de798507deee18d2217c3` | Done | `gh pr view 17 --json state,mergedAt,mergeCommit` → merged | No release tags have been created; record only verified image/source SHAs |
| B · Fault and scripts | 1.15.0 changelog entry | Changelog entry for the bounded-simulation release | `CHANGELOG.md` entry is merged; no named release tags exist | Partial | `gh pr view 17` → merged; `workloads/gate-to-alert/CHANGELOG.md` documents the bounded, non-leaking simulation | Add version tags only after release and source SHAs are verified; do not backdate tags |
| B · Fault and scripts | Fix branch | No fix branch prepared in advance | No matching `fix` branch among the inspected local/remote refs | Done | `git branch --all` and `git ls-remote origin 'refs/heads/*fix*'` → no matching branch | Keep absent until the incident flow requests a fix |
| B · Fault and scripts | Incident scripts | `inject`, `release`, `firmware`, `wave`, `rollback`, `reset`, `rehearse`, `export-links`, `pause`, `resume`, `teardown` | Scripts are merged; no fault-injection or rehearsal action has run. Release deployed 1.15.0 and created its annotation. `teardown` is inventory-only and never deletes resources | Partial | `gh pr view 17` → merged; scope/syntax test passed for 12 scripts; run `46734720777` succeeded | Run only the required protected operations and record each Azure readback |
| B · Fault and scripts | Release annotation | Documented release annotation method works | Deployment annotation created and read back | Done | `gh run view 46734720777` → annotation create succeeded; documented list GET returned ID `a96c0bed-ae98-4582-923d-571cc58032ec`, category `Deployment`, event `20:16:08Z` | None |
| C · Alerts and health | `slo-gate-to-alert-p95` | Enabled Sev 1 log alert; §B5 query, 5-minute frequency, `ag-g2a-oncall`; fired in last 7 days | Deployed and enabled; severity 1, 5-minute frequency, 10-minute window, correct workspace scope and action group. Firing history not yet verified | Partial | Scoped Resource Graph readback after run `46739256552` → enabled, severity 1, `PT5M`, `PT10M`, `ag-g2a-oncall` | Verify recent firing history after telemetry has accumulated; add/read back presenter receiver |
| C · Alerts and health | `anomaly-registry-connections` | Enabled Sev 2 log alert; §B5 query, 5-minute frequency, 1-day range, `ag-g2a-oncall`; fired in last 7 days | Deployed and enabled; severity 2, 5-minute frequency, 1-day window, correct workspace scope and action group. Firing history not yet verified | Partial | Scoped Resource Graph readback after run `46739256552` → enabled, severity 2, `PT5M`, `P1D`, `ag-g2a-oncall` | Verify query semantics and firing history; preserve the 24-hour band |
| C · Alerts and health | `dyn-registry-active-connections` | Optional dynamic-threshold alert | Not found | Missing | Scoped Resource Graph query → 0 records | Optional; defer until after Wednesday minimum |
| C · Alerts and health | Health model and `health-*` alerts | Optional `hm-g2a-gate-to-alert` model and alerts | Not found | Missing | Scoped Resource Graph query → 0 records | Optional; defer until after Wednesday minimum |
| C · Alerts and health | Seeded estate | `infra/estate/expected.json`; Wednesday minimum about 60 rules; every seed tagged `estate=seed`, uses `ag-g2a-estate-noop`, and avoids reserved prefixes | 59/60 deployed before `silent-storage-capacity` failed; live counts: 45 metric, 10 log, 4 activity rules. Re-run must add the missing metric rule | Partial | Resource Graph after run `46739256552` → 59 seeds; 18 duplicates, 4 keepers, 8 noisy, 15 silent-static, 10 overlapping-log-search, 4 activity-log | Merge the `UsedCapacity` PT1H fix; rerun idempotently and verify all 60 tags, scopes, and no-op action-group links |
| D · Azure SRE Agent | `sre-g2a` | Agent in `rg-g2a-agent`; supported region/provider; 2,000 monthly AAU cap | Agent not found; user approved provisioning in Central US with a 2,000 AAU cap; subscription/provider availability still requires portal verification | Missing | `az group exists --name rg-g2a-agent` → `false`; Microsoft Learn lists `centralus`; user approval recorded | Confirm an available provider in the portal before creating the billable agent/group; read back the AAU cap |
| D · Azure SRE Agent | Agent identity and RBAC | Reader on `rg-g2a-lab`, Monitoring Reader, Log Analytics Reader on `log-g2a`, and Container Apps Contributor only on `alert-engine` | Identity and assignments not found | Missing | Agent resource group absent | Apply and compare exact assignments with §B3; reject broader write scope |
| D · Azure SRE Agent | Azure Monitor and GitHub connectors | Monitor alerts scoped to `rg-g2a-lab`; GitHub App connected to this repository | Not configured or verifiable; agent absent | Manual – verify in portal | Microsoft Learn documents connector sub-resources and GET/PUT, but no live agent exists to inspect | Configure only after approved agent creation; read back connector scope and repository |
| D · Azure SRE Agent | Teams channel / approval path | `gate-to-alert-ops (lab)` or portal approvals if Teams preview is unavailable | Not configured or verifiable; tenant preview status unknown | Manual – verify in portal | No agent resource or channel state to inspect | Verify preview availability in tenant; use portal approvals if unavailable |
| D · Azure SRE Agent | Knowledge files | `service-map.md`, `runbook-gate-to-alert.md`, `change-policy.md` uploaded | Three non-fault-specific files are in the Phase 3 worktree; not uploaded | Partial | `workloads/gate-to-alert/ops/knowledge/` | After approved agent provisioning, upload and read back their indexed state |
| D · Azure SRE Agent | Response plan | `gate-to-alert degraded`, Review mode; §B8.4 trigger/filter and instructions | Not configured or verifiable; agent absent | Manual – verify in portal | No agent resource to inspect; portal configuration/readback not available here | Configure and verify in portal before Wednesday |
| D · Azure SRE Agent | Scheduled tasks | `alert estate review` and `departure readiness`, with last run results | Not configured or verifiable; agent absent | Manual – verify in portal | No agent resource to inspect | Create and read back in portal; run estate review once before demo |
| D · Azure SRE Agent | Tool policies and boundary hook | Allow/ask/deny policies and hook blocking targets outside `rg-g2a-lab` | Not configured or verifiable; agent absent | Manual – verify in portal | Learn documents hook GET/PUT, but the exact policy/hook payload and tenant behavior were not verified | Configure and test in portal; read back documented hooks; never rely on an unverified scope hook |
| E · Observability Agent | Investigate action on fired alert | Optional; check availability on a fired `rg-g2a-lab` alert | No fired target alert available to inspect | Manual – verify in portal | Target resource group and alerts absent | Check in portal after an alert exists; do not make this a Wednesday dependency |
| F · Cost | Month-to-date and last-7-day spend per resource group | Cost Management totals for both target groups | No usage records returned for the requested range; actual spend is not established (not treated as $0) | Missing | `az consumption usage list --start-date 2026-11-25 --end-date 2026-12-01` filtered to both groups → `[]` | Recheck with Cost Management after usage data is available |
| F · Cost | Log Analytics daily-cap status | Cap usage and 80% warning state | 10 GB/day cap is configured; `Usage` query returned no billable rows and no 80% warning was found | Partial | Workspace `show` → dailyQuotaGb 10; `Usage` query over 7 days → `[]`; alert-rule query → 0 records | Verify cap usage and add/verify the 80% warning in the operations phase |
| F · Cost | Agent AAU against monthly cap | Usage versus configured cap | Not measurable; agent absent | Missing | `sre-g2a` not found | Recheck after agent setup; keep consumption below the verified cap |

## Demo-critical gaps

The §B12 minimum for Wednesday is not met. Phase 2 is complete: `alert-engine`
1.15.0 is healthy with the fast path disabled, and its deployment annotation
is present. Phase 3's SLO/anomaly rules and action groups are deployed; 59 of
the 60 seed rules were created. Azure rejected the last seed rule because its
`UsedCapacity` metric window was 15 minutes; the template fix sets it to one
hour. Re-run and full live estate validation are still required.
The Docker and private Blob connectivity fixes are deployed, live telemetry is
flowing, and §B10.1 passed its recorded baseline. PR #18's SLO/anomaly alert
foundation and PR #19's 60-rule Wednesday-minimum estate are merged but not
yet deployed.
The SRE Agent, response plan, connectors, presenter notification, and estate
review are still missing. Do not claim demo readiness until deployment,
portal readbacks, and B10.2–8 evidence are complete. The existing general lab
remains separate.

## Phase 1 repository validation

- `dotnet build` for all six projects under `workloads/gate-to-alert/src/` —
  succeeded with zero warnings and zero errors.
- `dotnet test workloads/gate-to-alert/tests/G2a.GateSim.Tests` — six schedule
  boundary tests passed.
- `az bicep build --file workloads/gate-to-alert/infra/main.bicep` — succeeded.
- The private endpoint Bicep change compiled and was deployed through the
  protected workflow in run `46707096563`.
- Python YAML parse of `.github/workflows/deploy-g2a.yml` — succeeded.
- The approved workflow run `46666970420` completed successfully at
  `2026-12-01T14:42:58Z`; OIDC deployment, image push, app revisions, and the
  registry seed execution succeeded.
- The hosted validation-only run `46693559723` completed successfully on the
  remediation commit: all .NET projects and tests, all five container image
  builds, and isolated Bicep compilation passed with `deploy=false`; it made no
  Azure changes.
- Deployment run `46707096563` succeeded through the protected G2A environment
  and OIDC. The private endpoint and corrected images are deployed; Fleet
  Portal health and summary GETs return HTTP 200.
- §B10.1 **passed** on the current baseline: 279 delivered alerts over 30
  minutes, p95 249.7409 ms, latest event `18:37:19Z`; no SLO/anomaly rules exist.
  The corrected `AppDependencies` segmentation query returns 9,752 spans,
  zero failures, and all three attributes.
- The deployed `alert-engine` is running revision `alert-engine--0000002`.
  The Blob endpoint is `Succeeded`/`Approved`, its DNS link is `Completed`,
  Storage public access remains disabled, and the last 10 minutes show 3,305
  successful Azure Blob dependency operations with zero failures. Npgsql pool
  metrics are also visible: count states `used`/`idle`, pool max 50, highest
  observed used count 1.
- Seed execution `registry-seed-i57yx9s` succeeded, but gate/vehicle table
  counts were not independently queried. The documented console-log query found
  no seed completion message. Fleet Portal's database-backed summary GET
  returns HTTP 200 with 24 depots, confirming app-to-database connectivity.
- Azure readbacks confirm PostgreSQL 16 / Burstable B2s / Entra-only / private
  access disabled, database `fleetregistry`, the Central US `/28` delegated
  subnet, reciprocal connected peering, and completed DNS links. Fleet
  Portal's database-backed summary GET confirms hostname resolution and
  connectivity over peering; the resolved address was not directly queried.
- All four active revisions use `APP_VERSION=0.1.0` and deployed image
  `8c8ccae7950e29bcbff731a958dd79b7067b05f5`; fast path is false.
  `alert-engine--0000002` is healthy and running at max scale.

## Risks for Wednesday

- At 09:00 CET on 2 December, it is 02:00 in America/Chicago. A `departure readiness`
  task scheduled for 05:00 Chicago will not have run; plan to run it on demand.
- The current 30-minute p95 passes B10.1. Recheck after the `NIGHTLY_BURST`
  and immediately before the demo; gate and vehicle seed counts remain
  unverified.
- `NIGHTLY_BURST` is enabled and scheduled for 03:00–03:20 UTC. It ends
  4 hours 40 minutes before the 09:00 CET (08:00 UTC) demo; verify that it
  completes and the baseline recovers before the session.
- The anomaly rule's 24-hour band and any interruption from `pause.ps1` cannot
  be established: the rule is absent and the newly added pause script has not
  been run.
- No preview feature's tenant availability was verified. Treat Teams chat and Entra
  Agent ID as unavailable until confirmed in the portal; portal approvals are the
  documented fallback.
- SLI, segmentation, pool metrics, and Blob operations are live. Alert history,
  agent thread, AAU, and cost evidence remain unavailable. A live incident demo
  is no-go until the Wednesday minimum is deployed and passes its checks.

## Evidence summary

- `az account show --subscription 1503a631-0ad7-4e1b-a0f3-dc247476e04a` →
  `state: Enabled`.
- Approved `az group create --name rg-g2a-lab --location southcentralus ...` →
  `provisioningState: Succeeded`; subsequent `az group show` confirms the group.
- `az group show --name rg-g2a-agent ...` → `ResourceGroupNotFound`.
- `az resource list --resource-group rg-g2a-lab` → 30 resources; `cae-g2a` is
  `Succeeded`. `az resource list --resource-group rg-g2a-agent` →
  `ResourceGroupNotFound`.
- App revision/replica lists → expected replica counts and ingress settings;
  all four apps are on revision `0000002` from SHA
  `8c8ccae7950e29bcbff731a958dd79b7067b05f5`.
- `az provider show --namespace Microsoft.DBforPostgreSQL` →
  `registrationState: Registered`.
- `az monitor log-analytics workspace show` → `PerGB2018`, 30-day retention,
  10 GB/day cap. Application Insights `WorkspaceResourceId` points to `log-g2a`.
- Event Hubs readbacks → Standard / 1 TU, `gate-readings` has 4 partitions,
  1-day retention, and consumer group `alert-engine`. Storage readbacks →
  Standard_LRS and `checkpoints`; ACR → Basic with admin user disabled.
- `az postgres flexible-server show/db list` → Ready in Central US,
  PostgreSQL 16 / Burstable B2s, Entra-only, public access disabled, and
  `fleetregistry` exists. Seed execution `registry-seed-i57yx9s` succeeded.
- VNet reads → PostgreSQL subnet `10.43.0.0/28` delegated to
  `Microsoft.DBforPostgreSQL/flexibleServers`; both peerings are `Connected`;
  PostgreSQL and Blob Private DNS links are `Completed`. Blob private endpoint
  `pe-g2a-checkpoints` is `Succeeded`/`Approved`, and its private A record
  exists.
- `az role assignment list --assignee-object-id ... --all` → runtime roles are
  scoped to ACR, the `gate-readings` hub, or the `checkpoints` container as
  designed; bootstrap has no Azure RBAC assignments.
- §B5 SLI query → 279 alerts / 30 minutes, p95 249.7409 ms through
  `18:37:19Z`. Corrected segmentation → 9,752 `alert.evaluate` spans,
  p95 51.31 ms, 0 failed, with firmware 3.7, temperature present, and standard
  path. Pool metrics → `db.client.connection.count`
  (`used`/`idle`) and `db.client.connection.max`, with maximum 50 and highest
  observed used count 1 in the last 10 minutes.
- `az consumption usage list` for 2026-11-25 through 2026-12-01 returned `[]`;
  this is unavailable cost evidence, not proof of zero cost. `Usage` query for
  seven days also returned `[]`.
- `git tag` / `git ls-remote` → no `alert-engine-v*` tags; exact-title PR search →
  no matching merged PR.
- `gh run view 46707096563` → `completed`, conclusion `success`; it deployed
  the private endpoint change and current image SHA.

The workflow directly targeted only the approved `rg-g2a-lab` resource group.
Azure Container Apps created its platform-managed `ME_cae-g2a_rg-g2a-lab_southcentralus`
resource group for the environment; the workflow did not target `rg-g2a-agent`
or any other resource group.

## Phase 2/3 validation and deployment state

- `dotnet test workloads/gate-to-alert/tests/G2a.AlertEngine.Tests/...` —
  four focused tests passed for disposal, partial-open failure, two-event
  concurrency, and cancellation cleanup.
- `pwsh -File workloads/gate-to-alert/tests/Validate-ControlScripts.ps1` —
  syntax and non-destructive scope guards passed for 12 scripts; Log Analytics
  JSON result parsing was checked against table- and array-shaped responses.
- Phase 2 run `46734720777` completed successfully after PR #20 merged.
  Validation, OIDC, image push, app update, and annotation creation all passed.
  Live readback confirms healthy active revision `alert-engine--0000004`,
  image/source SHA `d5544c61699ea0054b5e698dabf6975d73cf2183`, version 1.15.0,
  two replicas, and a disabled fast path. The documented annotation list GET
  returned the matching `Deployment` event at `20:16:08Z`.
- `pwsh -NoLogo -NoProfile -File scripts/tests/lab-operations-execution.Tests.ps1`
  passed with a new StrictMode regression case for an explicitly selected
  untagged Application Insights component. PR #20 merged at
  `d5544c61699ea0054b5e698dabf6975d73cf2183`.
- PR #18 merged the Phase 3 alert foundation and non-fault-specific knowledge
  files. After the scope-output fix in PR #21, Phase 3 run `46739256552` passed
  validation, OIDC, exact-scope checks, and what-if. The alert foundation
  deployed successfully; the seed deployment then failed on
  `silent-storage-capacity` because `UsedCapacity` rejects a `PT15M` window.
  Live Resource Graph confirms both SLO/anomaly rules and 59 seed rules.
- PR #19 merged the 60-rule seed estate. `az bicep build` passed for both
  `infra/alerts.bicep` and `infra/estate/seed-alerts.bicep`;
  `Validate-AlertEstate.ps1` validated 60 unique names, categories, outcomes,
  and allowed metric IDs. Azure has 59 seed rules; the template now assigns
  `PT1H` to the Storage `UsedCapacity` metric before the protected rerun.
- B10.2–8 remain pending; no SLO/anomaly firing, agent thread, estate review,
  or cost/AAU result is claimed.
