# Gate-to-alert Phase 2 plan

This is the proposed implementation order for the Wednesday minimum in §B12.
Nothing in this plan authorizes an Azure write; Phase 3 implementation and any
deployment require separate approval. The Phase 1 audit found neither target
resource group in the selected subscription and no workload implementation.
Creating the two exact resource groups and workload resources is therefore a
deployment decision, not an already-existing environment to modify.

## Repository and deployment boundaries

- The current branch includes design commit `9b17463`; preserve that design and
  the Phase 1 audit files while adding the isolated implementation.
- The repository uses Bicep for its lab infrastructure. Add a separate
  `workloads/gate-to-alert/infra/` deployment; do not edit the existing
  `infra/main.bicep`, `infra/stages/*`, Terraform deployment, or existing lab
  workflows.
- Put service source, tests, scripts, and operational notes under
  `workloads/gate-to-alert/`. Add a dedicated GitHub Actions workflow using OIDC
  (`id-token: write`) and a narrowly scoped identity. It may operate only on
  `rg-g2a-lab` and `rg-g2a-agent`; never use secrets for Azure authentication.
- Each §B12 phase is its own PR and uses its dedicated, manually dispatched
  workflow for Azure deployment or scenario actions. Portal-only configuration
  goes in `workloads/gate-to-alert/ops/SETUP-CHECKLIST.md` with a readback step.
- Update root `docs/STATUS.md` and `docs/VERIFIED.md` with measured evidence after
  each accepted phase. Verify every resource schema/API version, metric/table
  name, and Azure command against current Microsoft Learn docs before use.
- Because both resource groups are absent, add a copy-paste checklist step for
  the user to create exactly `rg-g2a-lab` and `rg-g2a-agent` after separate
  approval. Then scope the OIDC deploy identity to those groups only; do not
  give it subscription-wide deployment rights merely to create the groups.
- The user explicitly approved one narrow networking exception: Azure may
  create the Container Apps service-managed `ME_*` resource group required by
  the custom-VNet environment. This is platform-managed infrastructure, not an
  additional deployment target. All user-managed resources, commands, role
  assignments, and deployment scopes remain limited to `rg-g2a-lab` and
  `rg-g2a-agent`; do not directly modify or delete the generated resource group.
- The user also explicitly approved `id-g2a-bootstrap`, a fifth user-assigned
  identity that is not attached to any runtime service. It is the PostgreSQL
  Entra administrator used by a manually triggered, one-shot registry seed job.
  Keep its database-admin scope limited to `psql-g2a`; grant it no Azure RBAC
  roles, do not attach it to the four workload apps, and do not delete it. The
  seed job also attaches `id-g2a-gatesim` solely to pull its image through the
  existing `AcrPull` assignment; database token selection remains on
  `id-g2a-bootstrap`.

## Priority 1 — §B12 Phase 1: workload and telemetry

**Files:** Add `workloads/gate-to-alert/infra/main.bicep` and isolated Bicep
modules/parameters; .NET 10 projects and tests under
`workloads/gate-to-alert/src/` and `workloads/gate-to-alert/tests/`; container
build definitions; `workloads/gate-to-alert/scripts/seed-registry.ps1`; a
dedicated OIDC build/push/deploy workflow; and any directly related workload
README/setup notes. Do not edit the existing lab's IaC or deployment workflow.

**Azure resources:** Only the two exact `g2a` resource groups; the workspace,
workspace-based Application Insights, Event Hubs, checkpoint storage, Basic ACR,
Container Apps environment/apps, PostgreSQL flexible server and database, four
app identities, and the per-app least-privilege roles from §B3. Per the approved
network choice, add a workload VNet, separate subnets for Container Apps and
PostgreSQL, and private DNS for the database. The user approved the single
exception for the Azure-managed `ME_*` resource group that Container Apps
creates for VNet infrastructure. The user also approved the isolated
`id-g2a-bootstrap` PostgreSQL Entra administrator for the registry seed job;
it has no Azure RBAC assignments and is not attached to runtime apps. Bicep
must otherwise target only these resources and include no unrelated
existing-lab references.

**Risk to the existing lab:** Low if deployment is isolated by resource group,
names, Bicep entry point, OIDC scope, and script guards. Main risks are new
resource cost, regional availability/quota, VNet/subnet sizing, the retained
database-admin identity, and accidental scope expansion. Validate the Bicep
deployment what-if and identity grants before any apply.

**Rollback:** Restore the last known app image/configuration, stop gate-sim
traffic, and leave the created Azure resources intact. Do not delete resources
or change the existing lab. Any pause/stop operation must be documented and
explicitly approved before execution.

**Acceptance:** §B10.1: after 30 minutes at baseline, measured p95 is under
30 seconds and no `slo-*` or `anomaly-*` alert has fired. Record query, time
range, row count, p95, and alert check in `docs/STATUS.md`.

## Priority 2 — §B12 Phase 2: fault and scripts

**Files:** Add the `alert-engine` 1.15.0 fast path behind
`Features__ReadingFastPath`, targeted tests, workload `CHANGELOG.md`, and
workload-scoped scripts for `inject`, `release`, `firmware`, `wave`, `rollback`,
`reset`, `rehearse`, `export-links`, `pause`, `resume`, and `teardown`, plus
tests and pipeline dispatch entry points. Reuse
`scripts/send-release-annotation.ps1` with explicit `-ResourceGroup` and
`-AppInsightsName` rather than editing the shared helper; verify the live result
only after `appi-g2a` exists. Create the 1.14.2/1.15.0 release tags only against
the corresponding verified commits; do not invent a SHA or backdate a release.

**Azure resources:** Only `alert-engine` and `gate-sim` in `rg-g2a-lab`, and
`appi-g2a` for the release annotation. No changes to the existing lab's
workloads or release process.

**Risk to the existing lab:** Low with the dedicated resource group and strict
script allowlist. The intentionally faulty early-return path can exhaust the
G2A connection pool; it must only be deployable through the G2A workflow, with
an explicit release/firmware/wave confirmation and a tested rollback path.

**Rollback:** Dispatch the approved rollback to the verified 1.14.2 image and
SHA, disable the fast-path flag, restore firmware share to zero and departure
wave to one, and verify recovery. Retain all Azure resources.

**Acceptance:** Run the §B10.5 reset test after Phase 1 supplies baseline
telemetry. §B10.2 and §B10.4 are end-to-end checks that require the SLO/anomaly
alerts, SRE Agent response plan, and approval path from Phase 3; record them as
pending until Phase 3 rather than claiming a Phase 2 pass without those
prerequisites. After Phase 3, run §B10.2 (anomaly ≤8 min, SLO ≤15 min, automatic
agent thread), §B10.3 (evidence-backed root cause identifies firmware 3.8,
release 1.15.0, and the missing-dispose location), and §B10.4 (approved rollback
recovers p95 below 120 seconds within 5 minutes). Record observed T+ timings.

## Priority 3 — §B12 Phase 3: minimum operations layer

**Files:** Add workload-scoped Bicep for the on-call action group, SLO/anomaly
rules, SRE Agent resource and exact RBAC; `workloads/gate-to-alert/infra/estate/`
and `expected.json`; knowledge files under `workloads/gate-to-alert/ops/knowledge/`;
`workloads/gate-to-alert/ops/SETUP-CHECKLIST.md`; and update
`docs/STATUS.md`/`docs/VERIFIED.md`. Keep the initial estate to about 60 rules
across the §B7 categories and make `expected.json` the count source of truth.
Defer the optional dynamic-threshold alert and health model until after the
Wednesday minimum.

**Azure resources:** Only `slo-gate-to-alert-p95`, `anomaly-registry-connections`,
`ag-g2a-oncall`, the approximately 60 tagged seed rules using
`ag-g2a-estate-noop`, and `sre-g2a` in the two allowed resource groups. The
agent's only write role is Container Apps Contributor scoped to `alert-engine`;
all other access is read-only as in §B3.

**Manual portal setup:** For connectors, response plan, scheduled tasks, tool
policies, and hooks, use a documented API only if one is verified at build time.
Otherwise list exact portal steps and readback checks in the setup checklist.
The response plan stays in Review mode; it never grants an agent independent
approval. Verify whether Teams approvals are enabled in the tenant and use
portal approvals if not.

**Risk to the existing lab:** Medium due to alert volume, agent spend, and RBAC
mis-scoping. Isolate all rules and the agent scope to the G2A resource groups;
use the no-op action group for every seed rule; reject any role broader than
the §B3 allowance. Verify AAU cap and provider/region before provisioning.

**Rollback:** Disable only the G2A rules/response plan or restore their prior
configuration; remove no resources. Revoke only G2A-scoped assignments through
an explicitly approved pipeline change if a role is wrong. Keep portal-only
changes documented with their previous values for manual reversal.

**Acceptance:** Finish deferred §B10.2–4 checks; §B10.6 estate outcomes within
±10% of `expected.json` and one grouped review PR; §B10.7 agent threads and AAU
visible; §B10.8 `lab-links.json` has every field populated and imports correctly;
§B10.9 measure daily spend against the §B11 guardrails. §B11 defines no numeric
dollar target, so record actual spend and do not claim a numeric pass threshold
without an approved budget. Also verify alert query, severity, frequency, action
group, enabled state, and recent firing history before marking the alert rows
Done.

## Priority 4 — §B12 Phase 4: optional Observability Agent

**Files:** Only if time remains, add the workload-scoped deployment and
instructions under `workloads/gate-to-alert/ops/observability-agent/`, and
update the status/verification docs.

**Azure resources:** Optional Observability Agent and same-region Azure Monitor
workspace, scoped to `appi-g2a`; no other resource group.

**Risk to the existing lab:** Low when isolated; preview availability and
additional cost are the principal risks.

**Rollback:** Disable or remove the optional configuration through an
approved, documented path; do not delete Azure resources under the current
ground rules.

**Acceptance:** No mandatory §B10 check. Verify *Investigate* on a fired G2A
alert in the portal; do not make this optional feature a demo dependency.

## Constraints and acceptance dependencies

- **No-delete conflict:** §B6 describes `teardown.ps1` as removing resources,
  while the governing ground rules say never delete Azure resources. This plan
  honors the no-delete rule: `teardown.ps1` must be a non-destructive
  decommission/status helper (and clearly say resources are retained), unless
  that higher-priority rule is explicitly changed. It must not call resource
  deletion APIs or delete a resource group.
- **Phase 2 acceptance dependency:** B10.2 and B10.4 require Phase 3 alert and
  agent configuration. Keep those checks pending after Phase 2 and complete
  them after Phase 3; do not add Phase 3 resources early or report a false pass.
- **Subscription/scope:** Because both resource groups were absent, confirm the
  selected subscription and the exact two-resource-group scope immediately
  before any deployment approval. The only approved exception is the
  Azure-created Container Apps `ME_*` service-managed resource group; it is not
  a direct deployment target and must not be modified or deleted.
- **Manual tasks:** Preview availability and portal-only configuration must be
  reported as **Manual – verify in portal** until read back. If Teams approvals
  are unavailable, the fallback is portal approvals, a prepared rehearsal
  thread, and a prepared fix PR.
- **Wednesday readiness:** Do not call the demo ready until the B10 checks for
  the required phases pass, estate review has run once, and manual fallbacks
  have been prepared and verified.
