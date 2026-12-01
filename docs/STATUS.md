# Gate-to-alert Phase 1 status

Azure audit date: 2026-12-01. Scope: the selected subscription and only
`rg-g2a-lab` and `rg-g2a-agent`. The selected subscription is enabled.
Deployment run `46666970420` succeeded; Docker remediation PR #15 merged and
deployment run `46695237501` succeeded. PostgreSQL is in Central US under the
approved private-network exception. `notifier`, `fleet-portal`, and `gate-sim`
are now healthy/running; the portal health and database-backed summary GETs
returned HTTP 200. `alert-engine` remains Activating: its console log reports a
403 `AuthorizationFailure` while validating the Blob checkpoint store. Azure
reports Storage public network access disabled, but there is no Blob private
endpoint or private DNS zone; the repo/Azure network configuration is drifted.
The private Blob endpoint fix is now being added to the G2A Bicep deployment.
All four apps use revision `*-0000001`, image tag and `GIT_SHA`
`e31ac8343c6dab9e8fe50f3b85eb41c3a26f331e`, and `APP_VERSION=0.1.0`;
`Features__ReadingFastPath=false` on `alert-engine`.
`rg-g2a-agent` is still absent.

§B10.1 is not accepted: `alert-engine` cannot yet consume and checkpoint
readings, the post-deployment telemetry queries did not establish usable row
counts or p95, and exact database table counts were not read back. The
Storage 403 is consistent with the missing private endpoint, but that cause
remains a hypothesis until the endpoint is deployed and worker recovery is
verified. No live alert history, agent settings, costs, or AAU values were
measured.

| Area | Item | Expected | Found | Status | Evidence (command or query + key result) | Next action |
|---|---|---|---|---|---|---|
| A · Workload and telemetry | `rg-g2a-lab` | Workload resource group | Exists in `southcentralus`; 23 resources deployed | Done | `az resource list --resource-group rg-g2a-lab` → 23; `gh run view 46666970420` → completed successfully | Continue with Phase 2 only after the Phase 1 report is reviewed |
| A · Workload and telemetry | `rg-g2a-agent` | Agent resource group | Not found in selected subscription | Missing | `az group show --name rg-g2a-agent ...` → `ResourceGroupNotFound`; scoped `az graph query` → 0 records | Verify supported agent region and obtain separate approval before Phase 3 |
| A · Workload and telemetry | Workload and PostgreSQL VNets | South Central workload `/23` plus private-endpoint `/27`; Central US PostgreSQL delegated `/28`; global peering and private DNS links | Workload and PostgreSQL VNets exist; PostgreSQL subnet is `/28` and delegated; reciprocal peerings are `Connected`; existing DNS links are `Completed`; private-endpoint subnet is not deployed | Partial | `az network vnet subnet show`, `az network vnet peering list`, and `az network private-dns link vnet list` → existing expected network; no `snet-g2a-private-endpoints` | Deploy the additional subnet and verify private DNS/connectivity from Container Apps |
| A · Workload and telemetry | `log-g2a` | PerGB2018, 30-day retention, 10 GB/day cap, 80% warning | PerGB2018, 30 days, 10 GB/day confirmed; no 80% warning rule found | Partial | `az monitor log-analytics workspace show` → `PerGB2018`, `retentionInDays: 30`, `dailyQuotaGb: 10`; alert-rule Resource Graph query → 0 expected rules | Add and verify the 80% warning in the operations phase |
| A · Workload and telemetry | `appi-g2a` | Workspace-based Application Insights | Component is workspace-based and linked to `log-g2a` | Done | `az resource show ... Microsoft.Insights/components` → `WorkspaceResourceId` points to `log-g2a` | None |
| A · Workload and telemetry | Event Hubs | Standard, 1 TU; `gate-readings`, 4 partitions, 1-day retention; `alert-engine` consumer group | Standard, capacity 1; hub has 4 partitions and 1-day retention; `alert-engine` consumer group exists | Done | `az eventhubs namespace/eventhub show` and consumer-group `list` → expected SKU, capacity, partition count, retention, and group | None |
| A · Workload and telemetry | Storage checkpoints | Standard LRS account and `checkpoints` container | Standard_LRS StorageV2 account; `checkpoints` exists; public network access disabled | Done | `az storage account show` and `az storage container-rm list` → expected SKU and container; identity readback confirms engine's container-scoped Blob Data Contributor | None |
| A · Workload and telemetry | Checkpoint storage network path | Blob private endpoint in workload VNet; `privatelink.blob.core.windows.net`; public network access disabled | Public network access is disabled, but no private endpoint or Blob private DNS zone exists; Bicep previously declared public access enabled | Drift | Storage `show` → `publicNetworkAccess: Disabled`; private endpoint and private DNS zone lists → none; `alert-engine` console → Blob checkpoint validation 403 `AuthorizationFailure` | Deploy Blob private endpoint/DNS through the G2A workflow; verify name resolution and checkpoint access |
| A · Workload and telemetry | ACR | Basic registry | Basic; admin user disabled | Done | `az acr show` → `sku: Basic`, `adminUserEnabled: false`; four app identities have registry-scoped `AcrPull` | None |
| A · Workload and telemetry | `cae-g2a` | Consumption environment logging to `log-g2a` | Environment is `Succeeded` in `southcentralus`; configured workspace ID matches `log-g2a` | Done | `az containerapp env show` → `provisioningState: Succeeded`, workspace ID `10986373-b749-42fa-bd18-6e96e85831d8` | None |
| A · Workload and telemetry | `alert-engine` | Single revision; fixed min=max=2; no ingress; running expected image and settings | Revision `alert-engine--0000001`; image tag/GIT_SHA `e31ac8343c6dab9e8fe50f3b85eb41c3a26f331e`; `APP_VERSION=0.1.0`; fast-path flag `false`; Healthy but Activating | Partial | `az containerapp show` and `az containerapp revision list` → expected revision/image/settings; console → Blob checkpoint `AuthorizationFailure` (403) | Deploy private Blob endpoint/DNS, then confirm stable replicas and Event Hubs processing |
| A · Workload and telemetry | `notifier` | Internal ingress; min 1/max 2 | Internal ingress (`external: false`), 1 replica, healthy/running | Done | `az containerapp revision list` and console logs → running after PR #15 image fix | Verify notification delivery once the engine processes readings |
| A · Workload and telemetry | `fleet-portal` | External ingress; one replica | External ingress; 1 replica, healthy/running; health and database-backed summary endpoints return HTTP 200 | Done | Fleet Portal `/healthz` and `/api/depots/summary?minutes=1` GETs → HTTP 200 | Confirm telemetry-backed views once `alert-engine` is processing |
| A · Workload and telemetry | `gate-sim` | One replica; no ingress; 03:00–03:20 UTC nightly burst | One replica; no ingress; `APP_VERSION=0.1.0`; running after PR #15 image fix; `NIGHTLY_BURST` defaults to enabled | Partial | `az containerapp revision list` and console logs → running; no usable SLI baseline established | Verify telemetry arrival and burst resolution before the demo |
| A · Workload and telemetry | PostgreSQL and `fleetregistry` | Burstable B2s; Entra-only; 24 depots, 120 gates, 6,000 vehicles | Central US PostgreSQL 16, Burstable B2s, Entra auth enabled/password auth disabled, public access disabled; database exists; portal summary GET succeeds; table counts not independently queried | Partial | `az postgres flexible-server show/db list` → Ready, `Standard_B2s`, Entra-only, `fleetregistry`; portal summary GET → HTTP 200; seed execution → `Succeeded` | Verify exact table counts through an approved read-only in-network query |
| A · Workload and telemetry | Four app identities and roles | Four §B3 runtime identities; only least-privilege app roles; AcrPull | Four runtime identities match the expected Azure RBAC roles/scopes. Separate approved `id-g2a-bootstrap` exists as PostgreSQL Entra administrator with no Azure RBAC; DB grants themselves were not read back. No broader app Azure role found | Partial | `az role assignment list --assignee-object-id ... --all` → engine: AcrPull, checkpoint-container Blob Data Contributor, hub Data Receiver; gate-sim: AcrPull, hub Data Sender; notifier/portal: AcrPull only; bootstrap: none | Verify PostgreSQL database grants from an approved read-only in-network path |
| A · Workload and telemetry | SLI telemetry, last 30 minutes | Run §B5 SLI query; report row count and current p95 | Post-deployment query did not establish usable row counts or p95; values are not measurable | Missing | Valid KQL using single-quoted string literals against `AppTraces` over 30 minutes → no usable result | Restore checkpoint access, observe baseline, then recheck for a full 30-minute window |
| A · Workload and telemetry | Segmentation attributes | `gate.firmware`, `reading.has_temperature`, and `engine.path` present in §B5 segmentation query | The query returned no rows; source instrumentation defines the attributes, but live presence is unverified | Partial | Valid KQL using single-quoted string literals against `AppRequests` over 30 minutes → `[]`; source: `src/G2a.AlertEngine/Program.cs` | Verify all three attributes once request telemetry appears |
| A · Workload and telemetry | Npgsql connection-pool metric | Identify actual emitted metric and state attribute | No `AppMetrics` rows were returned; Npgsql documentation identifies instruments `db.client.connection.count` and `db.client.connection.max`, with `db.client.connection.state` on the count instrument; Azure export shape remains unverified | Partial | `AppMetrics` query with `AppRoleName == 'alert-engine'` over 30 minutes → `[]`; `docs/VERIFIED.md` links the Npgsql metrics reference | Confirm the emitted Azure metric name and dimensions before configuring the anomaly alert |
| A · Workload and telemetry | GitHub Actions build/push/deploy with OIDC | Gate-to-alert-specific workflow; report its latest run | Validation run `46693559723` and deployment run `46695237501` succeeded with OIDC | Done | `gh run view 46693559723` → hosted image validation succeeded; `gh run view 46695237501` → deployment succeeded | Deploy the private endpoint change through the same protected G2A workflow |
| A · Workload and telemetry | Latest repository workflow runs (context only) | Build and deployment run for this workload | Latest documented deployment run `46695237501` succeeded after PR #15 | Done | `gh run view 46695237501` → successful deployment | Do not treat the existing general lab run as evidence for G2A |
| B · Fault and scripts | Fast path and intentional 1.15.0 connection leak | Match §B6 code exactly; guarded by `Features__ReadingFastPath` | Phase 1 has only the standard path; Bicep sets the flag false. The intentional leak is not implemented | Missing | `src/G2a.AlertEngine/Program.cs`, `main.bicep`; Phase 1 build passes | Implement and test the fault only in Phase 2 |
| B · Fault and scripts | Release tags | `alert-engine-v1.14.2` and `alert-engine-v1.15.0` | Neither local nor remote tag found | Missing | `git tag --list 'alert-engine-v*'` and `git ls-remote --tags origin 'refs/tags/alert-engine-v*'` → no matches | Establish tags as part of Phase 2 history |
| B · Fault and scripts | Merged fast-path PR | Merged PR titled “alert-engine: fast path for gate readings without temperature (firmware 3.8)” | No matching PR found | Missing | `gh pr list --state all --search ...` → `[]` | Create the requested history as part of Phase 2 |
| B · Fault and scripts | 1.15.0 changelog entry | Changelog entry for the fast-path release | No workload changelog exists in the checked-out branch | Missing | `git ls-tree -r` → no `workloads/gate-to-alert` implementation files | Add with Phase 2 |
| B · Fault and scripts | Fix branch | No fix branch prepared in advance | No matching `fix` branch among the inspected local/remote refs | Done | `git branch --all` and `git ls-remote origin 'refs/heads/*fix*'` → no matching branch | Keep absent until the incident flow requests a fix |
| B · Fault and scripts | Incident scripts | `inject`, `release`, `firmware`, `wave`, `rollback`, `reset`, `rehearse`, `export-links`, `pause`, `resume`, `teardown` | These Phase 2 scripts are not implemented; only the Phase 1 guarded `seed-registry.ps1` exists | Missing | `workloads/gate-to-alert/scripts/seed-registry.ps1`; no listed incident scripts | Implement required Phase 2 scripts; make them idempotent and scope-safe |
| B · Fault and scripts | Release annotation | Documented release annotation method works | Shared helper and API contract exist; no live annotation was written during the read-only verification phase | Partial | `scripts/send-release-annotation.ps1` uses `PUT .../Annotations?api-version=2015-05-01`; Microsoft Learn confirms wire-level category `Deployment` | Verify a write/readback only in the approved Phase 2 release flow |
| C · Alerts and health | `slo-gate-to-alert-p95` | Enabled Sev 1 log alert; §B5 query, 5-minute frequency, `ag-g2a-oncall`; fired in last 7 days | Not found; no firing history | Missing | Resource Graph alert-rule query and `alertsmanagementresources` query → 0 records | Implement in Phase 3 and verify rule properties and firing history |
| C · Alerts and health | `anomaly-registry-connections` | Enabled Sev 2 log alert; §B5 query, 5-minute frequency, 1-day range, `ag-g2a-oncall`; fired in last 7 days | Not found; no firing history | Missing | Resource Graph alert-rule query and `alertsmanagementresources` query → 0 records; `AppMetrics` query → `[]` | First verify the real Npgsql metric; implement and validate in Phase 3 |
| C · Alerts and health | `dyn-registry-active-connections` | Optional dynamic-threshold alert | Not found | Missing | Scoped Resource Graph query → 0 records | Optional; defer until after Wednesday minimum |
| C · Alerts and health | Health model and `health-*` alerts | Optional `hm-g2a-gate-to-alert` model and alerts | Not found | Missing | Scoped Resource Graph query → 0 records | Optional; defer until after Wednesday minimum |
| C · Alerts and health | Seeded estate | `infra/estate/expected.json`; categories/counts from §B7; every seed tagged `estate=seed`, uses `ag-g2a-estate-noop`, and avoids reserved prefixes; Wednesday minimum about 60 rules | No estate files or rules found | Missing | Current branch and design commit have no `infra/estate`; Resource Graph → 0 target resources | Build at least the Wednesday minimum in Phase 3; verify counts and tags |
| D · Azure SRE Agent | `sre-g2a` | Agent in `rg-g2a-agent`; supported region/provider; 2,000 monthly AAU cap | Agent not found; settings unavailable | Missing | `az group show` → `ResourceGroupNotFound`; Resource Graph → 0 records | Provision only after verifying supported region, provider, and cap in current docs |
| D · Azure SRE Agent | Agent identity and RBAC | Reader on `rg-g2a-lab`, Monitoring Reader, Log Analytics Reader on `log-g2a`, and Container Apps Contributor only on `alert-engine` | Identity and assignments not found | Missing | Agent resource group absent | Apply and compare exact assignments with §B3; reject broader write scope |
| D · Azure SRE Agent | Azure Monitor and GitHub connectors | Monitor alerts scoped to `rg-g2a-lab`; GitHub App connected to this repository | Not configured or verifiable; agent absent | Manual – verify in portal | No agent resource to inspect; connector setup is portal-oriented unless a documented GET is available | Configure and read back in portal; record actual scopes |
| D · Azure SRE Agent | Teams channel / approval path | `gate-to-alert-ops (lab)` or portal approvals if Teams preview is unavailable | Not configured or verifiable; tenant preview status unknown | Manual – verify in portal | No agent resource or channel state to inspect | Verify preview availability in tenant; use portal approvals if unavailable |
| D · Azure SRE Agent | Knowledge files | `service-map.md`, `runbook-gate-to-alert.md`, `change-policy.md` uploaded | No knowledge files in the checked-out branch | Missing | `git ls-tree -r` → no gate-to-alert knowledge files | Add and upload in Phase 3 |
| D · Azure SRE Agent | Response plan | `gate-to-alert degraded`, Review mode; §B8.4 trigger/filter and instructions | Not configured or verifiable; agent absent | Manual – verify in portal | No agent resource to inspect; portal configuration/readback not available here | Configure and verify in portal before Wednesday |
| D · Azure SRE Agent | Scheduled tasks | `alert estate review` and `departure readiness`, with last run results | Not configured or verifiable; agent absent | Manual – verify in portal | No agent resource to inspect | Create and read back in portal; run estate review once before demo |
| D · Azure SRE Agent | Tool policies and boundary hook | Allow/ask/deny policies and hook blocking targets outside `rg-g2a-lab` | Not configured or verifiable; agent absent | Manual – verify in portal | No agent resource to inspect; no documented GET was established in this audit | Configure and test in portal; never rely on an unverified scope hook |
| E · Observability Agent | Investigate action on fired alert | Optional; check availability on a fired `rg-g2a-lab` alert | No fired target alert available to inspect | Manual – verify in portal | Target resource group and alerts absent | Check in portal after an alert exists; do not make this a Wednesday dependency |
| F · Cost | Month-to-date and last-7-day spend per resource group | Cost Management totals for both target groups | No usage records returned for the requested range; actual spend is not established (not treated as $0) | Missing | `az consumption usage list --start-date 2026-11-25 --end-date 2026-12-01` filtered to both groups → `[]` | Recheck with Cost Management after usage data is available |
| F · Cost | Log Analytics daily-cap status | Cap usage and 80% warning state | 10 GB/day cap is configured; `Usage` query returned no billable rows and no 80% warning was found | Partial | Workspace `show` → dailyQuotaGb 10; `Usage` query over 7 days → `[]`; alert-rule query → 0 records | Verify cap usage and add/verify the 80% warning in the operations phase |
| F · Cost | Agent AAU against monthly cap | Usage versus configured cap | Not measurable; agent absent | Missing | `sre-g2a` not found | Recheck after agent setup; keep consumption below the verified cap |

## Demo-critical gaps

The §B12 minimum for Wednesday is not met. The Docker startup fix is deployed,
but §B10.1 is not accepted: `alert-engine` cannot reach its checkpoint Blob
store, the corrected last-30-minute telemetry queries did not establish usable
counts or p95, and exact database row counts were not read back. Phase 2 scripts
and the intentional fast-path fault are still missing. The minimum also requires Phase 3 SLO/anomaly alerts,
the SRE Agent response plan, GitHub and Teams (or portal approvals), and about
60 seeded rules with the estate review run once. The existing general lab is
separate and was not changed.

## Phase 1 repository validation

- `dotnet build` for all six projects under `workloads/gate-to-alert/src/` —
  succeeded with zero warnings and zero errors.
- `dotnet test workloads/gate-to-alert/tests/G2a.GateSim.Tests` — six schedule
  boundary tests passed.
- `az bicep build --file workloads/gate-to-alert/infra/main.bicep` — succeeded.
- The private endpoint Bicep change also compiles with no diagnostics; it has
  not been deployed.
- Python YAML parse of `.github/workflows/deploy-g2a.yml` — succeeded.
- The approved workflow run `46666970420` completed successfully at
  `2026-12-01T14:42:58Z`; OIDC deployment, image push, app revisions, and the
  registry seed execution succeeded.
- The hosted validation-only run `46693559723` completed successfully on the
  remediation commit: all .NET projects and tests, all five container image
  builds, and isolated Bicep compilation passed with `deploy=false`; it made no
  Azure changes.
- Deployment run `46695237501` succeeded through the protected G2A environment
  and OIDC. The corrected images are deployed; Fleet Portal health and summary
  GETs return HTTP 200, and `notifier` and `gate-sim` are healthy/running.
- §B10.1 is **not accepted**: corrected §B5 KQL queries (single-quoted string
  literals) for SLI, segmentation and `AppMetrics` over the last 30 minutes
  did not establish usable row counts. No p95, segmentation values, or emitted
  Npgsql pool metric can be reported.
- The initial `.dll` entrypoint failure was fixed: the Dockerfile exports
  `APP_DLL` in the runtime image, validates the assembly, and uses `exec`.
  The deployed `alert-engine` now fails at the Blob checkpoint store with
  `AuthorizationFailure` (403); it remains Healthy but Activating. Azure
  Storage has public network access disabled and no private endpoint or Blob
  private DNS zone. The suspected network cause is not confirmed until the
  private endpoint is deployed and read back.
- Seed execution `registry-seed-i57yx9s` succeeded, but table counts were not
  independently queried. Fleet Portal's database-backed summary GET now returns
  HTTP 200, confirming app-to-database connectivity for that request.
- Azure readbacks confirm PostgreSQL 16 / Burstable B2s / Entra-only / private
  access disabled, database `fleetregistry`, the Central US `/28` delegated
  subnet, reciprocal connected peering, and completed DNS links. Fleet
  Portal's summary GET independently confirms its database connectivity for
  that request; DNS resolution from the Container Apps environment itself was
  not directly read back.
- The four active revisions use `APP_VERSION=0.1.0` and the deployed image
  tag/GIT SHA `e31ac8343c6dab9e8fe50f3b85eb41c3a26f331e`; fast path is false.
  `notifier`, `fleet-portal`, and `gate-sim` are healthy/running.
  `alert-engine--0000001` remains Activating due to the Blob checkpoint access
  failure; end-to-end readiness is not established.

## Risks for Wednesday

- At 09:00 CET on 2 December, it is 02:00 in America/Chicago. A `departure readiness`
  task scheduled for 05:00 Chicago will not have run; plan to run it on demand.
- `alert-engine` is Healthy but Activating because checkpoint Blob access
  returns 403. The private endpoint/DNS fix and end-to-end event processing are
  not yet verified; telemetry and alerts remain demo-critical.
- `NIGHTLY_BURST` defaults to enabled and runs 03:00–03:20 UTC in the deployed
  simulator. That window ends 4 hours 40 minutes before the 09:00 CET
  (08:00 UTC) demo, but no telemetry confirms that the burst ran and resolved.
- The anomaly rule's 24-hour band and any interruption from `pause.ps1` cannot be
  established: the rule and pause script are not present.
- No preview feature's tenant availability was verified. Treat Teams chat and Entra
  Agent ID as unavailable until confirmed in the portal; portal approvals are the
  documented fallback.
- No live SLI, segmentation, alert history, agent thread, AAU, or cost evidence
  is available. A live incident demo is no-go until telemetry is flowing and
  the Wednesday minimum is deployed and passes its acceptance checks.

## Evidence summary

- `az account show --subscription 1503a631-0ad7-4e1b-a0f3-dc247476e04a` →
  `state: Enabled`.
- Approved `az group create --name rg-g2a-lab --location southcentralus ...` →
  `provisioningState: Succeeded`; subsequent `az group show` confirms the group.
- `az group show --name rg-g2a-agent ...` → `ResourceGroupNotFound`.
- `az resource list --resource-group rg-g2a-lab` → 23 resources; `cae-g2a` is
  `Succeeded`. `az resource list --resource-group rg-g2a-agent` →
  `ResourceGroupNotFound`.
- App revision/replica lists → expected replica counts and ingress settings.
  Post-PR #15 reads show `notifier`, `fleet-portal`, and `gate-sim`
  healthy/running; `alert-engine` remains Activating with a Blob checkpoint
  `AuthorizationFailure` (403).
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
  both Private DNS links are `Completed`.
- Storage readback → `publicNetworkAccess: Disabled`; no private endpoint or
  Blob private DNS zone exists. Bicep now declares a private endpoint subnet,
  Blob endpoint, and `privatelink.blob.core.windows.net` zone/link; deployment
  and DNS resolution remain pending.
- `az role assignment list --assignee-object-id ... --all` → runtime roles are
  scoped to ACR, the `gate-readings` hub, or the `checkpoints` container as
  designed; bootstrap has no Azure RBAC assignments.
- §B5 SLI, segmentation, and `AppMetrics` queries with valid single-quoted KQL
  literals over 30 minutes returned `[]`; current p95, attributes, and exported
  pool metric are not measurable.
- `az consumption usage list` for 2026-11-25 through 2026-12-01 returned `[]`;
  this is unavailable cost evidence, not proof of zero cost. `Usage` query for
  seven days also returned `[]`.
- `git tag` / `git ls-remote` → no `alert-engine-v*` tags; exact-title PR search →
  no matching merged PR.
- `gh run view 46695237501` → `completed`, conclusion `success`; this deployed
  the Docker startup fix. The private endpoint change is not yet deployed.

The workflow directly targeted only the approved `rg-g2a-lab` resource group.
Azure Container Apps created its platform-managed `ME_cae-g2a_rg-g2a-lab_southcentralus`
resource group for the environment; the workflow did not target `rg-g2a-agent`
or any other resource group.
