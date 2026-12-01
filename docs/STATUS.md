# Gate-to-alert Phase 1 status

Azure audit date: 2026-11-30. Scope: the selected subscription and only
`rg-g2a-lab` and `rg-g2a-agent`. The selected subscription is enabled.
`rg-g2a-lab` was created in `southcentralus` after explicit approval;
`rg-g2a-agent` remains absent. The scoped Resource Graph query returned zero
workload resources. No live telemetry, alerts, agent settings, cost, or AAU
values were measured. No workload resource has been deployed.

The repository now has Phase 1 workload code, an isolated Bicep template, a
guarded registry-seed script, and an OIDC deployment workflow on
`hendriktilleman-gate-to-alert-verify`. These are repository artifacts only;
Azure workload deployment is approved subject to PR merge and OIDC setup;
§B10.1 acceptance remains pending deployment.

| Area | Item | Expected | Found | Status | Evidence (command or query + key result) | Next action |
|---|---|---|---|---|---|---|
| A · Workload and telemetry | `rg-g2a-lab` | Workload resource group | Exists in `southcentralus`; no workload resources deployed | Done | Approved `az group create --name rg-g2a-lab --location southcentralus --subscription 1503a631-0ad7-4e1b-a0f3-dc247476e04a` → `provisioningState: Succeeded`; scoped `az graph query` → 0 resources | After PR merge and OIDC setup, deploy only through the gated workflow |
| A · Workload and telemetry | `rg-g2a-agent` | Agent resource group | Not found in selected subscription | Missing | `az group show --name rg-g2a-agent ...` → `ResourceGroupNotFound`; scoped `az graph query` → 0 records | Verify supported agent region and obtain separate approval before Phase 3 |
| A · Workload and telemetry | `log-g2a` | PerGB2018, 30-day retention, 10 GB/day cap, 80% warning | Bicep defines PerGB2018, 30-day retention, and 10 GB/day cap; no deployed workspace or warning alert | Partial | `workloads/gate-to-alert/infra/main.bicep`; scoped Resource Graph query → 0 records | After PR merge and OIDC setup, deploy through the gated workflow; verify cap and retention; add/verify the 80% warning in the operations phase |
| A · Workload and telemetry | `appi-g2a` | Workspace-based Application Insights | Bicep links the component to `log-g2a`; no deployed component | Partial | `main.bicep` `Microsoft.Insights/components`; Resource Graph → 0 records | Deploy and read back workspace association |
| A · Workload and telemetry | Event Hubs | Standard, 1 TU; `gate-readings`, 4 partitions, 1-day retention; `alert-engine` consumer group | Namespace, hub, and consumer group defined in Bicep; not deployed | Partial | `main.bicep` `Microsoft.EventHub`; Resource Graph → 0 records | Deploy and read back SKU, capacity, partitions, retention, and consumer group |
| A · Workload and telemetry | Storage checkpoints | Storage account and `checkpoints` container | Standard LRS account and private container defined in Bicep; not deployed | Partial | `main.bicep` `Microsoft.Storage`; Resource Graph → 0 records | Deploy and verify container and scoped blob role |
| A · Workload and telemetry | ACR | Basic registry | Basic registry defined in Bicep; not deployed | Partial | `main.bicep` `Microsoft.ContainerRegistry/registries`; Resource Graph → 0 records | Deploy and verify `AcrPull` / `AcrPush` assignments |
| A · Workload and telemetry | `cae-g2a` | Consumption environment logging to `log-g2a` | Custom-VNet environment and Log Analytics settings defined in Bicep; not deployed | Partial | `main.bicep` `Microsoft.App/managedEnvironments`; Bicep compile succeeds | After PR merge and OIDC setup, deploy through the gated workflow; read back the generated managed-resource-group name |
| A · Workload and telemetry | `alert-engine` | Single revision; fixed min=max=2; no ingress; running expected image and settings | .NET worker and Bicep app definition exist; fast-path flag is false; no image/revision is deployed | Partial | `src/G2a.AlertEngine/Program.cs`, `main.bicep`; .NET build succeeds; Resource Graph → 0 records | Deploy and verify revision, replicas, image, app version, SHA, and feature flag |
| A · Workload and telemetry | `notifier` | Internal ingress; min 1/max 2 | .NET API and internal-ingress Bicep definition exist; not deployed | Partial | `src/G2a.Notifier/Program.cs`, `main.bicep`; .NET build succeeds | Deploy and verify ingress and database column grants |
| A · Workload and telemetry | `fleet-portal` | External ingress; one replica | .NET API/static page and external-ingress Bicep definition exist; not deployed | Partial | `src/G2a.FleetPortal/`, `main.bicep`; .NET build succeeds | Deploy and verify URL and health endpoint |
| A · Workload and telemetry | `gate-sim` | One replica; no ingress; 03:00–03:20 UTC nightly burst | Event Hubs producer and Bicep app definition exist; startup waits for seeded registry; nightly burst defaults to 3× traffic; not deployed | Partial | `src/G2a.GateSim/Program.cs`, `main.bicep`; .NET build succeeds | Seed database, then verify baseline traffic and burst resolution |
| A · Workload and telemetry | PostgreSQL and `fleetregistry` | Burstable B2s; Entra-only; 24 depots, 120 gates, 6,000 vehicles | Private B2s Entra-only server, conditional bootstrap administrator, manual seed job, schema, and idempotent data seed defined; not deployed/seeded | Partial | `main.bicep`, `src/G2a.RegistrySeed/Program.cs`, `scripts/seed-registry.ps1`; .NET and Bicep compile | After PR merge and OIDC setup, deploy through the gated workflow; run guarded seed job; verify exact row counts and auth mode |
| A · Workload and telemetry | Four app identities and roles | The four §B3 user-assigned identities; only the listed least-privilege app roles; AcrPull | Four identities and Bicep role assignments defined. Approved `id-g2a-bootstrap` has no Azure RBAC role; the seed job uses it for Entra DB admin and the GateSim identity for ACR pull. None deployed | Partial | `main.bicep`; Bicep compile succeeds; Resource Graph → 0 records | After deployment, list role assignments and compare every scope/role with §B3 |
| A · Workload and telemetry | SLI telemetry, last 30 minutes | Run §B5 SLI query; report row count and current p95 | Not measurable; no deployed `appi-g2a` or `log-g2a` | Missing | No workspace to query | Run after approved deployment and 30 minutes of traffic |
| A · Workload and telemetry | Segmentation attributes | `gate.firmware`, `reading.has_temperature`, and `engine.path` present in §B5 segmentation query | Source adds these span attributes; no `AppRequests` data is deployed | Partial | `src/G2a.AlertEngine/Program.cs`; .NET build succeeds; no workspace to query | Verify all three in the deployed segmentation query |
| A · Workload and telemetry | Npgsql connection-pool metric | Identify actual emitted metric and state attribute | Instrument names verified from Npgsql docs/source; Azure `AppMetrics` export not measurable | Partial | `docs/VERIFIED.md`; no engine or `AppMetrics` data | Verify live metric name and attributes before configuring anomaly rule |
| A · Workload and telemetry | GitHub Actions build/push/deploy with OIDC | Gate-to-alert-specific workflow; report its latest run | Dedicated manual workflow builds, compiles Bicep, and gates OIDC deployment; no run exists yet | Partial | `.github/workflows/deploy-g2a.yml`; YAML parsed; latest gate-to-alert workflow run unavailable | Configure OIDC/environment variables; run build-only, then deploy after PR merge |
| A · Workload and telemetry | Latest repository workflow runs (context only) | Build and deployment run for this workload | Latest general lab deployment succeeded 2026-11-30 08:37 UTC; not a gate-to-alert deployment. Latest listed secret scan succeeded 13:10 UTC | Partial | `gh run list --limit 5` → general lab deploy `success`; no gate-to-alert run | Do not treat the existing lab run as evidence of this workload |
| B · Fault and scripts | Fast path and intentional 1.15.0 connection leak | Match §B6 code exactly; guarded by `Features__ReadingFastPath` | Phase 1 has only the standard path; Bicep sets the flag false. The intentional leak is not implemented | Missing | `src/G2a.AlertEngine/Program.cs`, `main.bicep`; Phase 1 build passes | Implement and test the fault only in Phase 2 |
| B · Fault and scripts | Release tags | `alert-engine-v1.14.2` and `alert-engine-v1.15.0` | Neither local nor remote tag found | Missing | `git tag --list 'alert-engine-v*'` and `git ls-remote --tags origin 'refs/tags/alert-engine-v*'` → no matches | Establish tags as part of Phase 2 history |
| B · Fault and scripts | Merged fast-path PR | Merged PR titled “alert-engine: fast path for gate readings without temperature (firmware 3.8)” | No matching PR found | Missing | `gh pr list --state all --search ...` → `[]` | Create the requested history as part of Phase 2 |
| B · Fault and scripts | 1.15.0 changelog entry | Changelog entry for the fast-path release | No workload changelog exists in the checked-out branch | Missing | `git ls-tree -r` → no `workloads/gate-to-alert` implementation files | Add with Phase 2 |
| B · Fault and scripts | Fix branch | No fix branch prepared in advance | No matching `fix` branch among the inspected local/remote refs | Done | `git branch --all` and `git ls-remote origin 'refs/heads/*fix*'` → no matching branch | Keep absent until the incident flow requests a fix |
| B · Fault and scripts | Incident scripts | `inject`, `release`, `firmware`, `wave`, `rollback`, `reset`, `rehearse`, `export-links`, `pause`, `resume`, `teardown` | These Phase 2 scripts are not implemented; only the Phase 1 guarded `seed-registry.ps1` exists | Missing | `workloads/gate-to-alert/scripts/seed-registry.ps1`; no listed incident scripts | Implement required Phase 2 scripts; make them idempotent and scope-safe |
| B · Fault and scripts | Release annotation | Documented release annotation method works | Shared `scripts/send-release-annotation.ps1` exists and uses the Application Insights Annotations API; live use against `appi-g2a` cannot be tested | Partial | Script targets an explicit component and sends `PUT .../Annotations?api-version=2015-05-01`; Microsoft Learn confirms release annotations require wire-level category `Deployment` | Reuse with explicit `-ResourceGroup rg-g2a-lab -AppInsightsName appi-g2a`; verify a successful write/readback only after the resource exists and deployment is approved |
| C · Alerts and health | `slo-gate-to-alert-p95` | Enabled Sev 1 log alert; §B5 query, 5-minute frequency, `ag-g2a-oncall`; fired in last 7 days | Not found or measurable | Missing | No target resource group; scoped Resource Graph query → 0 records | Implement in Phase 3 and verify rule properties and firing history |
| C · Alerts and health | `anomaly-registry-connections` | Enabled Sev 2 log alert; §B5 query, 5-minute frequency, 1-day range, `ag-g2a-oncall`; fired in last 7 days | Not found or measurable | Missing | No target resource group or workspace; scoped Resource Graph query → 0 records | First verify the real Npgsql metric; implement and validate in Phase 3 |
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
| F · Cost | Month-to-date and last-7-day spend per resource group | Cost Management totals for both target groups | Not measurable; target groups are absent | Missing | Both `az group show` calls returned `ResourceGroupNotFound` | Recheck once resources exist; use documented Cost Management read APIs |
| F · Cost | Log Analytics daily-cap status | Cap usage and 80% warning state | Not measurable; workspace absent | Missing | `log-g2a` not found | Recheck after deployment; ensure the cap will not trip during the session |
| F · Cost | Agent AAU against monthly cap | Usage versus configured cap | Not measurable; agent absent | Missing | `sre-g2a` not found | Recheck after agent setup; keep consumption below the verified cap |

## Demo-critical gaps

The §B12 minimum for Wednesday is not met. Phase 1 repository artifacts now
exist, but the workload is not deployed and §B10.1 cannot pass without live
telemetry. Phase 2 scripts and the intentional fast-path fault are still
missing. The minimum also requires Phase 3 SLO/anomaly alerts, the SRE Agent
response plan, GitHub and Teams (or portal approvals), and about 60 seeded rules
with the estate review run once. The existing general lab is separate and was
not changed.

## Phase 1 repository validation

- `dotnet build` for all six projects under `workloads/gate-to-alert/src/` —
  succeeded with zero warnings and zero errors.
- `dotnet test workloads/gate-to-alert/tests/G2a.GateSim.Tests` — six schedule
  boundary tests passed.
- `az bicep build --file workloads/gate-to-alert/infra/main.bicep` — succeeded.
- Python YAML parse of `.github/workflows/deploy-g2a.yml` — succeeded.
- The deployment workflow was not run. No Azure write, what-if, or deployment
  was performed.
- §B10.1 is **not run**: both target resource groups are still absent. Baseline
  duration, p95, and alert state remain unmeasured.

## Risks for Wednesday

- At 09:00 CET on 2 December, it is 02:00 in America/Chicago. A `departure readiness`
  task scheduled for 05:00 Chicago will not have run; plan to run it on demand.
- `NIGHTLY_BURST` resolution cannot be established: `gate-sim` is absent, so there
  is no live burst state to observe.
- The anomaly rule's 24-hour band and any interruption from `pause.ps1` cannot be
  established: the workspace, rule, and pause script are absent.
- No preview feature's tenant availability was verified. Treat Teams chat and Entra
  Agent ID as unavailable until confirmed in the portal; portal approvals are the
  documented fallback.
- No live SLI, segmentation, alert history, agent thread, AAU, or cost evidence is
  available. A live incident demo is no-go until the Wednesday minimum is deployed
  and its acceptance checks pass.

## Read-only evidence summary

- `az account show --subscription 1503a631-0ad7-4e1b-a0f3-dc247476e04a` →
  `state: Enabled`.
- Approved `az group create --name rg-g2a-lab --location southcentralus ...` →
  `provisioningState: Succeeded`; subsequent `az group show` confirms the group.
- `az group show --name rg-g2a-agent ...` → `ResourceGroupNotFound`.
- `az graph query --subscriptions <selected subscription> -q "Resources | where
  resourceGroup =~ 'rg-g2a-lab' or resourceGroup =~ 'rg-g2a-agent' | project
  resourceGroup, name, type, location"` → `total_records: 0`.
- Phase 1 Bicep, .NET projects, seed script, Dockerfile, and dedicated
  deployment workflow are submitted for review; `master` remains design-only.
- `git tag` / `git ls-remote` → no `alert-engine-v*` tags; exact-title PR search →
  no matching merged PR.
- `gh run list --limit 5` → recent general lab deployment succeeded; no
  gate-to-alert-specific run.

Only the approved `rg-g2a-lab` resource group was created. No workload
resources were created, updated, deleted, or deployed; the deployment workflow
has not run.
