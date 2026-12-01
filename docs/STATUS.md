# Gate-to-alert Phase 1 status

Azure audit date: 2026-12-01. Scope: the selected subscription and only
`rg-g2a-lab` and `rg-g2a-agent`. The selected subscription is enabled.
`rg-g2a-lab` was created in `southcentralus` after explicit approval. The
latest approved deployment created the Container Apps environment and other
base resources, but PostgreSQL provisioning failed because the subscription is
restricted from provisioning PostgreSQL in `southcentralus`. Fifteen resources
are present; no apps or database were deployed. `rg-g2a-agent` remains absent.
No live telemetry, alerts, agent settings, cost, or AAU values were measured.

The repository has Phase 1 workload code, an isolated Bicep template, a
guarded registry-seed script, and an OIDC deployment workflow. The deployment
workflow authenticated with OIDC and deployed the base resources except
PostgreSQL. The Container Apps subnet delegation fix is deployed. §B10.1
acceptance remains pending a resolution for the subscription's PostgreSQL
regional restriction and successful workload deployment.

| Area | Item | Expected | Found | Status | Evidence (command or query + key result) | Next action |
|---|---|---|---|---|---|---|
| A · Workload and telemetry | `rg-g2a-lab` | Workload resource group | Exists in `southcentralus`; 15 resources present after partial deployment | Partial | `az resource list --resource-group rg-g2a-lab` → 15; run `46662536768` created base resources but failed on PostgreSQL regional eligibility | Resolve the PostgreSQL regional restriction before retrying the gated workflow |
| A · Workload and telemetry | `rg-g2a-agent` | Agent resource group | Not found in selected subscription | Missing | `az group show --name rg-g2a-agent ...` → `ResourceGroupNotFound`; scoped `az graph query` → 0 records | Verify supported agent region and obtain separate approval before Phase 3 |
| A · Workload and telemetry | Workload and PostgreSQL VNets | South Central workload `/23`; Central US PostgreSQL delegated `/28`; global peering and private DNS links | Workload `/23` is delegated to `Microsoft.App/environments`; new PostgreSQL VNet, peering, and DNS link are approved but not deployed; old workload-VNet PostgreSQL subnet remains untouched | Partial | `az network vnet subnet show ... snet-g2a-containerapps` → `10.42.0.0/23`, delegation present; deployment has no `vnet-g2a-postgres` yet | Deploy Bicep changes via the gated workflow; verify reciprocal peering, DNS link state, and private connectivity |
| A · Workload and telemetry | `log-g2a` | PerGB2018, 30-day retention, 10 GB/day cap, 80% warning | Workspace exists from partial deployment; live settings and 80% warning not read back | Partial | `az resource list --resource-group rg-g2a-lab` → `log-g2a`; no settings audit yet | Read back settings after deployment resumes; add/verify the 80% warning in the operations phase |
| A · Workload and telemetry | `appi-g2a` | Workspace-based Application Insights | Component exists from partial deployment; workspace association not read back | Partial | `az resource list --resource-group rg-g2a-lab` → `appi-g2a`; no component GET audit yet | Read back workspace association after deployment resumes |
| A · Workload and telemetry | Event Hubs | Standard, 1 TU; `gate-readings`, 4 partitions, 1-day retention; `alert-engine` consumer group | Namespace exists from partial deployment; hub/consumer group and SKU/capacity not read back | Partial | `az resource list --resource-group rg-g2a-lab` → `evhns-g2a-27uz2bphha4ry`; no namespace property audit yet | Read back namespace, hub, consumer group, SKU, capacity, partitions, and retention |
| A · Workload and telemetry | Storage checkpoints | Storage account and `checkpoints` container | Storage account exists from partial deployment; container and role not read back | Partial | `az resource list --resource-group rg-g2a-lab` → `stg2a27uz2bphha4ry`; no data-plane or role audit yet | Read back container and scoped blob role |
| A · Workload and telemetry | ACR | Basic registry | Registry exists from partial deployment; SKU and assignments not read back | Partial | `az resource list --resource-group rg-g2a-lab` → `acrg2a27uz2bphha4ry`; no registry property audit yet | Read back SKU and `AcrPull` / `AcrPush` assignments |
| A · Workload and telemetry | `cae-g2a` | Consumption environment logging to `log-g2a` | Environment exists and is `Succeeded` in `southcentralus`; live log-workspace settings not fully read back | Partial | `az containerapp env show --name cae-g2a --resource-group rg-g2a-lab` → `provisioningState: Succeeded`; deployment operation in run `46662536768` → succeeded | Read back environment logging configuration after PostgreSQL deployment is unblocked |
| A · Workload and telemetry | `alert-engine` | Single revision; fixed min=max=2; no ingress; running expected image and settings | .NET worker and Bicep app definition exist; fast-path flag is false; app/image not deployed | Partial | `az containerapp list --resource-group rg-g2a-lab` → no apps; only the environment is deployed | Deploy and verify revision, replicas, image, app version, SHA, and feature flag |
| A · Workload and telemetry | `notifier` | Internal ingress; min 1/max 2 | .NET API and internal-ingress Bicep definition exist; not deployed | Partial | `src/G2a.Notifier/Program.cs`, `main.bicep`; .NET build succeeds | Deploy and verify ingress and database column grants |
| A · Workload and telemetry | `fleet-portal` | External ingress; one replica | .NET API/static page and external-ingress Bicep definition exist; not deployed | Partial | `src/G2a.FleetPortal/`, `main.bicep`; .NET build succeeds | Deploy and verify URL and health endpoint |
| A · Workload and telemetry | `gate-sim` | One replica; no ingress; 03:00–03:20 UTC nightly burst | Event Hubs producer and Bicep app definition exist; startup waits for seeded registry; nightly burst defaults to 3× traffic; not deployed | Partial | `src/G2a.GateSim/Program.cs`, `main.bicep`; .NET build succeeds | Seed database, then verify baseline traffic and burst resolution |
| A · Workload and telemetry | PostgreSQL and `fleetregistry` | Burstable B2s; Entra-only; 24 depots, 120 gates, 6,000 vehicles | Server and database are not deployed; provider is registered, but this subscription cannot provision PostgreSQL in `southcentralus` | Partial | Run `46662536768`, ARM operation for `psql-g2a-*` → `ParameterOutOfRange`, supported versions `[]`; `az postgres flexible-server list-skus --location southcentralus` → no editions/versions and a subscription-region restriction | Implement the user-approved Central US VNet, global peering, and private DNS change; deploy via the gated workflow and verify private connectivity |
| A · Workload and telemetry | Four app identities and roles | The four §B3 user-assigned identities; only the listed least-privilege app roles; AcrPull | Four workload identities exist; the deployment principal has Contributor and Role Based Access Control Administrator at `rg-g2a-lab`. App-role assignments are not fully read back. `id-g2a-bootstrap` has no Azure RBAC role | Partial | `az resource list` → four app identities; `az role assignment list` → deployment roles scoped only to `/resourceGroups/rg-g2a-lab` | Read back every app role assignment and compare exact scope/role with §B3 |
| A · Workload and telemetry | SLI telemetry, last 30 minutes | Run §B5 SLI query; report row count and current p95 | Not measurable; `appi-g2a` and `log-g2a` exist but no apps are deployed to emit telemetry | Missing | `az resource list` → workspace and component exist; no application telemetry | Run after apps deploy and at least 30 minutes of traffic |
| A · Workload and telemetry | Segmentation attributes | `gate.firmware`, `reading.has_temperature`, and `engine.path` present in §B5 segmentation query | Source adds these span attributes; no `AppRequests` data is deployed | Partial | `src/G2a.AlertEngine/Program.cs`; .NET build succeeds; no workspace to query | Verify all three in the deployed segmentation query |
| A · Workload and telemetry | Npgsql connection-pool metric | Identify actual emitted metric and state attribute | Instrument names verified from Npgsql docs/source; Azure `AppMetrics` export not measurable | Partial | `docs/VERIFIED.md`; no engine or `AppMetrics` data | Verify live metric name and attributes before configuring anomaly rule |
| A · Workload and telemetry | GitHub Actions build/push/deploy with OIDC | Gate-to-alert-specific workflow; report its latest run | OIDC sign-in and validation succeeded; latest base deployment failed only at PostgreSQL provisioning | Partial | Runs `46618763510` (build-only), `46624344205` (initial OIDC mismatch), `46659164816` (provider/subnet failures), `46662536768` (PostgreSQL regional restriction) | Resolve region eligibility before the next deployment run |
| A · Workload and telemetry | Latest repository workflow runs (context only) | Build and deployment run for this workload | Latest general lab deployment succeeded 2026-11-30 08:37 UTC; latest G2A deployment failed as detailed above | Partial | `gh run list --limit 5`; G2A deployment run `46662536768` | Do not treat the existing lab run as evidence for G2A |
| B · Fault and scripts | Fast path and intentional 1.15.0 connection leak | Match §B6 code exactly; guarded by `Features__ReadingFastPath` | Phase 1 has only the standard path; Bicep sets the flag false. The intentional leak is not implemented | Missing | `src/G2a.AlertEngine/Program.cs`, `main.bicep`; Phase 1 build passes | Implement and test the fault only in Phase 2 |
| B · Fault and scripts | Release tags | `alert-engine-v1.14.2` and `alert-engine-v1.15.0` | Neither local nor remote tag found | Missing | `git tag --list 'alert-engine-v*'` and `git ls-remote --tags origin 'refs/tags/alert-engine-v*'` → no matches | Establish tags as part of Phase 2 history |
| B · Fault and scripts | Merged fast-path PR | Merged PR titled “alert-engine: fast path for gate readings without temperature (firmware 3.8)” | No matching PR found | Missing | `gh pr list --state all --search ...` → `[]` | Create the requested history as part of Phase 2 |
| B · Fault and scripts | 1.15.0 changelog entry | Changelog entry for the fast-path release | No workload changelog exists in the checked-out branch | Missing | `git ls-tree -r` → no `workloads/gate-to-alert` implementation files | Add with Phase 2 |
| B · Fault and scripts | Fix branch | No fix branch prepared in advance | No matching `fix` branch among the inspected local/remote refs | Done | `git branch --all` and `git ls-remote origin 'refs/heads/*fix*'` → no matching branch | Keep absent until the incident flow requests a fix |
| B · Fault and scripts | Incident scripts | `inject`, `release`, `firmware`, `wave`, `rollback`, `reset`, `rehearse`, `export-links`, `pause`, `resume`, `teardown` | These Phase 2 scripts are not implemented; only the Phase 1 guarded `seed-registry.ps1` exists | Missing | `workloads/gate-to-alert/scripts/seed-registry.ps1`; no listed incident scripts | Implement required Phase 2 scripts; make them idempotent and scope-safe |
| B · Fault and scripts | Release annotation | Documented release annotation method works | Shared `scripts/send-release-annotation.ps1` exists and uses the Application Insights Annotations API; live use against `appi-g2a` cannot be tested | Partial | Script targets an explicit component and sends `PUT .../Annotations?api-version=2015-05-01`; Microsoft Learn confirms release annotations require wire-level category `Deployment` | Reuse with explicit `-ResourceGroup rg-g2a-lab -AppInsightsName appi-g2a`; verify a successful write/readback only after the resource exists and deployment is approved |
| C · Alerts and health | `slo-gate-to-alert-p95` | Enabled Sev 1 log alert; §B5 query, 5-minute frequency, `ag-g2a-oncall`; fired in last 7 days | Not found or measurable | Missing | Alert resource not present in the partially deployed `rg-g2a-lab` inventory | Implement in Phase 3 and verify rule properties and firing history |
| C · Alerts and health | `anomaly-registry-connections` | Enabled Sev 2 log alert; §B5 query, 5-minute frequency, 1-day range, `ag-g2a-oncall`; fired in last 7 days | Not found or measurable | Missing | Alert resource not present; no app metrics are being emitted | First verify the real Npgsql metric; implement and validate in Phase 3 |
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
| F · Cost | Month-to-date and last-7-day spend per resource group | Cost Management totals for both target groups | Not measured; `rg-g2a-lab` contains partially deployed resources and `rg-g2a-agent` is absent | Missing | Cost Management was not queried | Recheck after deployment; use documented Cost Management read APIs |
| F · Cost | Log Analytics daily-cap status | Cap usage and 80% warning state | Workspace exists, but cap usage and warning state were not measured | Missing | `log-g2a` exists; no cost or cap query was run | Recheck after deployment; ensure the cap will not trip during the session |
| F · Cost | Agent AAU against monthly cap | Usage versus configured cap | Not measurable; agent absent | Missing | `sre-g2a` not found | Recheck after agent setup; keep consumption below the verified cap |

## Demo-critical gaps

The §B12 minimum for Wednesday is not met. Some Phase 1 base resources exist, including the Container Apps environment, but
PostgreSQL, apps, and seed are not deployed;
§B10.1 cannot pass without live telemetry. Phase 2 scripts and the intentional
fast-path fault are still missing. The minimum also requires Phase 3
SLO/anomaly alerts, the SRE Agent response plan, GitHub and Teams (or portal
approvals), and about 60 seeded rules with the estate review run once. The
existing general lab is separate and was not changed.

## Phase 1 repository validation

- `dotnet build` for all six projects under `workloads/gate-to-alert/src/` —
  succeeded with zero warnings and zero errors.
- `dotnet test workloads/gate-to-alert/tests/G2a.GateSim.Tests` — six schedule
  boundary tests passed.
- `az bicep build --file workloads/gate-to-alert/infra/main.bicep` — succeeded.
- Python YAML parse of `.github/workflows/deploy-g2a.yml` — succeeded.
- Build-only workflow run `46618763510` succeeded. Deployment run
  `46659164816` authenticated via OIDC and partially provisioned base resources,
  then failed with the recorded ARM errors; no out-of-scope resource group was
  targeted.
- §B10.1 is **not run**: the workload app and database are not deployed.
  Baseline duration, p95, and alert state remain unmeasured.
- The approved workflow run `46662536768` failed during base deployment.
  Azure OIDC sign-in and validation succeeded; the Container Apps environment
  and subnet delegation succeeded. ARM failed PostgreSQL server provisioning
  with `ParameterOutOfRange` and an empty supported-version list for the
  subscription in `southcentralus`. Fifteen resources are present in
  `rg-g2a-lab`; no app or PostgreSQL server was created.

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
- `az resource list --resource-group rg-g2a-lab` → 15 resources after run
  `46662536768`; `cae-g2a` is `Succeeded`.
- `az provider show --namespace Microsoft.DBforPostgreSQL` →
  `registrationState: Registered`.
- `az network vnet subnet show ... snet-g2a-containerapps` → `/23`, delegated
  to `Microsoft.App/environments`; `cae-g2a` deployment succeeded.
- `az postgres flexible-server list-skus --location southcentralus` → empty
  `supportedServerVersions` and a subscription restriction. `centralus`,
  `northcentralus`, and `westus3` returned PostgreSQL 16 and `Standard_B2s` as
  supported. The user approved using Central US with a dedicated private VNet,
  global peering, and private DNS links; this change is not yet deployed.
- `git tag` / `git ls-remote` → no `alert-engine-v*` tags; exact-title PR search →
  no matching merged PR.
- `gh run view 46662536768` → deployment failed only at PostgreSQL server
  provisioning after OIDC validation and successful base resource creation;
  region eligibility is the outstanding deployment blocker.

The workflow directly targeted only the approved `rg-g2a-lab` resource group.
Azure Container Apps created its platform-managed `ME_cae-g2a_rg-g2a-lab_southcentralus`
resource group for the environment; the workflow did not target `rg-g2a-agent`
or any other resource group.
