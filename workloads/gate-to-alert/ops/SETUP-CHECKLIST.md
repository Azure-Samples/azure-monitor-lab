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

- [ ] Before Phase 3, verify a supported SRE Agent region and obtain separate
  approval before creating `rg-g2a-agent`.

  ```powershell
  az group create --name rg-g2a-agent --location <verified-agent-region> --subscription <approved-subscription-id>
  ```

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

No portal-only Phase 1 configuration is identified. Phase 3 connectors,
response plans, scheduled tasks, tool policies, and hooks must be added here
with explicit setup and readback steps if no documented GET/API is verified.
