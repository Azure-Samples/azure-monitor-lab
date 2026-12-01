# Gate-to-alert remaining work plan

This plan tracks the implementation order for the Wednesday minimum in §B12.
The user has approved proceeding through the remaining work. PR #15 fixed
Docker startup and PR #16 added private checkpoint connectivity; deployment
run `46707096563` succeeded. The private endpoint is approved, DNS is linked,
and live telemetry is flowing. A database-backed Container Apps GET confirmed
PostgreSQL name resolution/connectivity over the peering. B10.1 now passes:
the 30-minute SLI query through `18:37:19Z` returned 279 alerts at p95
249.7409 ms, with no SLO/anomaly rules present. Exact gate and vehicle table
counts remain unverified and are tracked as a partial Phase 1 audit item.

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
- `rg-g2a-lab` exists and contains the initial workload deployment;
  `rg-g2a-agent` remains absent. Keep the existing deployment identity scoped
  to `rg-g2a-lab`; create the agent group only through an approved, scoped
  Phase 3 deployment path.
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

## Priority 1 — §B12 Phase 1: restore checkpoint access and accept baseline

**Files:** Phase 1 implementation is complete: the Blob private-endpoint
subnet, endpoint, DNS zone/link, status evidence, and verification references
are merged. B10.1 has now passed; the broader audit still has unverified gate
and vehicle table counts, which do not block Phase 2.

**Azure resources:** The private-endpoint subnet, Storage Blob private
endpoint, and private DNS zone/link are deployed in `rg-g2a-lab` through the
protected G2A workflow. Storage public access remains disabled.

**Risk to the existing lab:** Low and isolated to the G2A VNet/Storage account.
The endpoint adds cost; public access remains disabled and the shared lab is
unchanged.

**Rollback:** No rollback is indicated; the endpoint is healthy and restores
the private checkpoint path. Retain all Azure resources and do not modify the
existing lab.

**Acceptance:** Storage private endpoint/DNS state is confirmed and the worker
reports successful Blob operations. A database-backed Container Apps GET also
confirmed PostgreSQL name resolution/connectivity over the peering. The
refreshed 30-minute window passed with 279 delivered alerts and p95 249.7409 ms;
no `slo-*` or `anomaly-*` rule exists. Phase 2 is unblocked. Exact gate and
vehicle table counts remain a partial audit item, not a B10.1 blocker.

## Priority 2 — §B12 Phase 2: fault and scripts

**Files:** PR #17 merged the `alert-engine` 1.15.0 bounded simulation behind
`Features__ReadingFastPath`, targeted cap/disposal tests, workload
`CHANGELOG.md`, and workload-scoped scripts for `inject`, `release`,
`firmware`, `wave`, `rollback`, `reset`, `rehearse`, `export-links`, `pause`,
`resume`, and `teardown`. Added a master-only OIDC scenario workflow and
script/test validation. `teardown` is inventory-only to honor the no-delete
boundary. Reuse
`scripts/send-release-annotation.ps1` with explicit `-ResourceGroup` and
`-AppInsightsName`. The first release run exposed that the shared resolver
assumed every component had optional tags; PR #20 fixes this without changing
customer-target exclusions and adds a StrictMode regression test. Create the
1.14.2/1.15.0 release tags only against corresponding verified commits; do not
invent a SHA or backdate a release.

**Azure resources:** Only `alert-engine` and `gate-sim` in `rg-g2a-lab`, and
`appi-g2a` for the release annotation. No changes to the existing lab's
workloads or release process.

**Safety decision:** The user selected a bounded, non-leaking simulation. For
firmware 3.8 readings without temperature, cap the simulation at two concurrent
faulted events and four read-only connections per event, held for at most 90
seconds; always dispose connections and release the concurrency slot in a
`finally` path. This caps usage at eight of the observed 50 pool connections
per replica and uses real pool/lag telemetry; it does not reproduce a leak.

**Risk to the existing lab:** Low with the dedicated resource group and strict
script allowlists. The scenario causes a temporary, capped processing delay;
no unbounded load, connection leak, or resource deletion is permitted.

**Rollback:** Dispatch the rollback to the verified prior image/SHA, disable
the fast-path flag, restore firmware share to zero and departure wave to one,
and verify recovery. Retain all Azure resources.

**Current state:** PR #17 merged to `master` at `26a3764837f0d157ff3de798507deee18d2217c3`.
Protected release workflow run `46722961726` updated `alert-engine` to
revision `alert-engine--0000003`, image/SHA
`26a3764837f0d157ff3de798507deee18d2217c3`, with version `1.15.0` and the
fast path disabled. The job then failed while resolving the untagged
`appi-g2a` component for the release annotation. PR #20 fixes that resolver;
after it merges, rerun the protected release and verify the annotation.

**Local validation:** Four bounded-simulation tests pass; the PowerShell
scope/syntax test passes for 12 scripts; the Phase 2 protected workflow passed
its validation job, and the Phase 3 alert template compiles locally. The
The release annotation and named release tags remain pending; B10.2–5 still
require the Phase 3 prerequisites.

**Acceptance:** Run the §B10.5 reset test after Phase 1 supplies baseline
telemetry. §B10.2 and §B10.4 are end-to-end checks that require the SLO/anomaly
alerts, SRE Agent response plan, and approval path from Phase 3; record them as
pending until Phase 3 rather than claiming a Phase 2 pass without those
prerequisites. After Phase 3, run §B10.2 (anomaly ≤8 min, SLO ≤15 min, automatic
agent thread), §B10.3 (evidence-backed root cause identifies firmware 3.8,
release 1.15.0, and the bounded simulation code location without claiming a
leak), and §B10.4 (approved rollback recovers p95 below 120 seconds within
5 minutes). Record observed T+ timings and measured pool headroom.

## Priority 3 — §B12 Phase 3: minimum operations layer

**Files:** PR #18 merged the on-call action group, SLO/anomaly rules, knowledge
files, protected operations workflow, and checklist changes. PR #19 merged
`workloads/gate-to-alert/infra/estate/expected.json`, its Bicep deployment, and
a focused manifest test; it defines the 60-rule Wednesday-minimum slice
without orphan resources. The health model and dynamic-threshold alert remain
deferred.

**Current state:** PRs #18 and #19 are merged, but the Azure deployment did not
run. The seed manifest defines 60 rules and passed Bicep and PowerShell
validation. Complete the approved Phase 2 release first; then the protected
workflow can validate and deploy the alert foundation and seed estate together,
only to `rg-g2a-lab`.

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
- **Subscription/scope:** `rg-g2a-lab` exists and `rg-g2a-agent` is still
  absent. Confirm the selected subscription and exact resource-group scope
  immediately before each deployment. The only approved resource-group
  exception is the
  Azure-created Container Apps `ME_*` service-managed resource group; it is not
  a direct deployment target and must not be modified or deleted.
- **Manual tasks:** Preview availability and portal-only configuration must be
  reported as **Manual – verify in portal** until read back. If Teams approvals
  are unavailable, the fallback is portal approvals, a prepared rehearsal
  thread, and a prepared fix PR.
- **Wednesday readiness:** Do not call the demo ready until the B10 checks for
  the required phases pass, estate review has run once, and manual fallbacks
  have been prepared and verified.
