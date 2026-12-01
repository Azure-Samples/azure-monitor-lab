# Gate-to-alert setup checklist

This checklist is a manual prerequisite record, not authorization to create
resources or deploy. Do not run any Azure write until the user approves the
specific subscription, resource groups, region, and deployment.

## Before Phase 1 deployment

- [x] Confirm the selected subscription and obtain approval for creating
  `rg-g2a-lab`:

  ```powershell
  az account show --subscription <approved-subscription-id>
  ```

- [x] Create only `rg-g2a-lab` in the workload region, after approval. It has
  been created in `southcentralus`.

- [ ] Before Phase 3 agent setup, confirm subscription availability and
  model-provider choices in the SRE Agent portal. Microsoft Learn lists
  `centralus` as supported, but subscription registration is tenant-specific.
  The user approved provisioning `sre-g2a` in Central US with a 2,000 monthly
  AAU cap; provider availability and choice still require a portal readback
  before creation. Create `rg-g2a-agent` in the portal; do not use a direct
  `az group create`.

- [ ] Configure the `g2a-deploy` GitHub environment with a required reviewer.
- [ ] Configure an Entra application/service principal with a federated
  credential for issuer `https://token.actions.githubusercontent.com`,
  audience `api://AzureADTokenExchange`, and subject
  `repo:HendrikTilleman@108725926/azure-monitor-lab@1374308622:environment:g2a-deploy`.
  GitHub issued immutable owner/repository IDs in this repository's OIDC
  subject; verify the exact subject from the failed Azure login message if the
  repository or owner changes. Store identifiers as GitHub environment
  variables, not secrets:
  `G2A_AZURE_CLIENT_ID`, `G2A_AZURE_TENANT_ID`,
  `G2A_AZURE_SUBSCRIPTION_ID`, and `G2A_DEPLOYER_OBJECT_ID`.
- [ ] Scope the deployment principal's `Contributor` and
  `Role Based Access Control Administrator` permissions to `rg-g2a-lab` only.
  The latter can create role assignments within that group, so review every
  resulting assignment in the deployment what-if before applying. The principal
  must not receive subscription scope.
- [ ] Before PostgreSQL deployment, obtain explicit approval to register the
  `Microsoft.DBforPostgreSQL` resource provider. This is a subscription-scoped
  action outside the resource-group deployment workflow; do not run it without
  approval. Verify `registrationState` with `az provider show` after approval.

  ```powershell
  az provider register --namespace Microsoft.DBforPostgreSQL --subscription <approved-subscription-id>
  ```

- [ ] Run the workflow once with `deploy` disabled to verify build and template
  compilation. A deployment run is permitted only after separate approval and
  only from `master`.
- [ ] After an approved deployment, verify `rg-g2a-lab` contains the workload
  resources, `rg-g2a-agent` remains untouched until Phase 3, and the only
  resource-group exception is the Container Apps environment's exact
  platform-managed `ME_*` group. Do not directly modify or delete that group.
- [ ] Start `registry-seed` only through the guarded
  `scripts/seed-registry.ps1`; verify its execution status and database row
  counts before treating baseline traffic as ready.
- [ ] Run §B10.1 only after at least 30 minutes of baseline telemetry. Record
  the measured SLI row count, p95, and absence/presence of `slo-*` and
  `anomaly-*` alerts in `docs/STATUS.md`.

## Portal-only configuration

No portal-only Phase 1 configuration is identified.

### Phase 2 release gate

- [x] Merge PR #20, which fixes the shared Application Insights target
  resolver for an explicitly selected untagged component and adds the
  StrictMode regression test.
- [x] Approve the protected `g2a-deploy` environment for successful release
  run `46734720777`; the 1.15.0 image was deployed with
  `Features__ReadingFastPath=false`.
- [x] Read back the running revision, image tag, `APP_VERSION`, `GIT_SHA`, and
  feature flag. Revision `alert-engine--0000004` is healthy and active on
  image/SHA `d5544c61699ea0054b5e698dabf6975d73cf2183`, version `1.15.0`,
  fast path `false`, with two replicas.
- [x] Read back the `Deployment` annotation using the documented
  Application Insights Annotations list operation (`2015-05-01`) with
  `start`/`end`: ID `a96c0bed-ae98-4582-923d-571cc58032ec`, event
  `2026-12-01T20:16:08Z`.
- [ ] Keep the simulation disabled until the rest of the demo path is verified.

### Phase 3 alert and estate deployment

- [ ] PR #18 merged the SLO/anomaly alert foundation and non-fault-specific
  knowledge files; PR #19 merged the 60-rule estate. Phase 2 is complete.
  Phase 3 run `46739256552` passed validation, scope checks, and what-if. The
  alert foundation deployed, but seed apply stopped at
  `silent-storage-capacity`: `UsedCapacity` rejects a 15-minute metric window.
  The manifest now uses the documented `PT1H` window for that metric. Merge
  the fix and rerun through `g2a-deploy`; then confirm the missing rule is
  created and all 60 seed rules meet the scope/tag/action-group checks.
- [ ] Add the presenter's email receiver to `ag-g2a-oncall` through the Azure
  portal. Do not put an address in code or commit history. Read back the group
  and receiver list before running the demo.
- [ ] Read back both scheduled query rules and their action-group IDs. Run the
  §B5 queries against `log-g2a`; do not report an alert as fired until it
  appears in Azure Monitor.
- [ ] Read back the seed-rule count and verify every seed has `estate=seed`,
  references `ag-g2a-estate-noop`, and has no `slo-`, `anomaly-`, or `health-`
  name prefix. Then run `alert estate review` once and retain the generated PR
  and outcome counts as B10.6 evidence.

### Azure SRE Agent setup and readback

- [ ] After explicit approval, create `sre-g2a` in `rg-g2a-agent` using the
  subscription-available `centralus` option and a provider explicitly selected
  from the portal's available choices. Set Review mode. Set the 2,000 AAU
  active-flow limit in **Build + setup > Monitor > Agent consumption** and
  record the value; always-on cost continues separately.
- [ ] Read back the ARM resource with documented API version
  `2025-05-01-preview`. Verify the managed scope is only `rg-g2a-lab` and
  compare the identity's assignments with §B3: Reader on `rg-g2a-lab`,
  Monitoring Reader, Log Analytics Reader on `log-g2a`, and Container Apps
  Contributor only on `alert-engine`.

  ```powershell
  az rest --method get --url "https://management.azure.com/subscriptions/<approved-subscription-id>/resourceGroups/rg-g2a-agent/providers/Microsoft.App/agents/sre-g2a?api-version=2025-05-01-preview"
  ```

- [ ] In the SRE Agent portal, connect Azure Monitor alerts scoped to
  `rg-g2a-lab`, this GitHub repository through the GitHub App, and Teams
  channel `gate-to-alert-ops (lab)` if available. Otherwise use portal
  notifications and portal approvals. Do not approve any agent action here.
- [ ] Upload the three files from `ops/knowledge/`. Create response plan
  `gate-to-alert degraded` in Review mode with the §B8.4 alert filter. Create
  the two §B8 scheduled tasks. Apply the allow/ask/deny policies and the
  resource-group boundary hook.
- [ ] Use documented GET readbacks where supported: ARM GET for agent
  connectors and scheduled-task sub-resources, plus the data-plane GET for
  hooks. The API reference documents those operations but does not establish
  the exact response-plan or tool-policy payload for this tenant; configure
  those in the portal and verify their visible state there instead of
  guessing an API body.
- [ ] Run `alert estate review` once only after the alert estate and
  `infra/estate/expected.json` are deployed. Compare outcome counts with the
  expected file and retain the generated review PR as evidence.
