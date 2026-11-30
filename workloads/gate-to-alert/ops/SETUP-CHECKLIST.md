# Gate-to-alert setup checklist

This checklist is a manual prerequisite record, not authorization to create
resources or deploy. Do not run any Azure write until the user approves the
specific subscription, resource groups, region, and deployment.

## Before Phase 1 deployment

- [ ] Confirm the selected subscription and obtain approval for Azure writes:

  ```powershell
  az account show --subscription <approved-subscription-id>
  ```

- [ ] After approval, create only the two named resource groups. Use the
  workload region for `rg-g2a-lab`; create `rg-g2a-agent` in a region verified
  for the SRE Agent before Phase 3.

  ```powershell
  az group create --name rg-g2a-lab --location southcentralus --subscription <approved-subscription-id>
  az group create --name rg-g2a-agent --location <verified-agent-region> --subscription <approved-subscription-id>
  ```

- [ ] Configure the `g2a-deploy` GitHub environment with a required reviewer.
- [ ] Configure an Entra application/service principal with a federated
  credential for issuer `https://token.actions.githubusercontent.com`,
  audience `api://AzureADTokenExchange`, and subject
  `repo:<OWNER>/<REPO>:environment:g2a-deploy`. Store identifiers as GitHub
  environment variables, not secrets:
  `G2A_AZURE_CLIENT_ID`, `G2A_AZURE_TENANT_ID`,
  `G2A_AZURE_SUBSCRIPTION_ID`, and `G2A_DEPLOYER_OBJECT_ID`.
- [ ] Scope the deployment principal's `Contributor` and
  `Role Based Access Control Administrator` permissions to `rg-g2a-lab` only.
  The latter can create role assignments within that group, so review every
  resulting assignment in the deployment what-if before applying. The principal
  must not receive subscription scope.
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
