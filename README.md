<h1 align="center">
  <img src="docs/azure-observability-lab-logo.svg" alt="Azure Observability Lab" width="680">
</h1>

A self-contained demo centered on Azure Monitor, AI, Azure Copilot Observability Agent, and Azure SRE Agent, with optional Microsoft Sentinel and Microsoft Fabric Real-Time Intelligence scenarios. Everything runs from a single config file that stays out of git, so you can stand the whole thing up in your own subscription and tear it back down when you're finished.

Azure Observability Lab is the new name for Azure Monitor Lab. Repository and
GitHub Pages URLs, existing short links, resource names such as
`rg-azure-monitor-lab`, and internal `amlab` identifiers remain unchanged for
compatibility. Azure Monitor remains the name of the Azure service. Redeploy
templates and republish the web app to update existing dashboards and UI;
existing Fabric workspace/agent names and custom RBAC role names are preserved
so setup and cleanup continue to find the same resources.

- One primary resource group: Azure resources land in `rg-azure-monitor-lab`.
- Three ways to deploy it: a [Deploy to Azure](#option-1-deploy-to-azure-portal-no-local-setup) portal wizard, a scripted one-shot deployment using PowerShell, or a five-stage core workshop with optional AI, SRE Agent, Observability Agent, and Fabric extensions.
- **81 numbered demo scenarios**, plus a 30-second introductory pitch, covering Azure Monitor, user-flow Health Models, agentic-application observability, customer application dependencies, GitHub Copilot CLI, Azure SRE Agent, and Fabric Real-Time Intelligence.

It's built for demos, microhacks, and hackathons. Deploy it, poke around, break it, restore it, and tear it down.

## Use The Lab

| Experience | Start here |
|---|---|
| **Guided Scenarios** | Follow the existing [scenario walkthroughs](docs/DEMO-SCENARIOS.md) for the story, Azure portal steps, queries, and expected results. |
| **Interactive field guide** | [Explore the architecture and scenario catalog](https://azure-samples.github.io/azure-monitor-lab/) on GitHub Pages; use the linked walkthroughs for complete setup and recovery details. |
| **Agentic AI Observability** | Run the [three-demo walkthrough](docs/agentic-ai-observability.md): retry amplification, wrong tool selection, and real Foundry token-growth investigation with an approval-gated SRE Agent handoff. |
| **Lab Control Center** | Check infrastructure health, generate traffic, try Foundry agents, and perform approved SRE MCP operations. Open the [Control Center guide](docs/LAB-CONTROL-CENTER.md) for screenshots, access requirements, and linked scenarios. |
| **Health Model Demo** | Add Café and lab user-flow models through the [optional stage](docs/STAGE-HEALTH-MODEL-DEMO.md), then follow [scenario 81](docs/DEMO-SCENARIOS.md#s81) for a focused failure-and-recovery demo. Alternatively, take the independent 45-minute [Café tutorial](docs/HEALTH-MODEL-TUTORIAL.md) without deploying the lab. |

The guided scenarios and the Control Center are complementary entry points into the same lab. The Control Center links to the guided scenarios; it does not replace their setup or walkthroughs. The health model tutorial is a standalone course with its own small workload.

### Scenario coverage

Explore the [guided scenarios](docs/DEMO-SCENARIOS.md) for walkthroughs, queries, and expected results. Optional scenarios require their corresponding stages, permissions, and preparation.

## Architecture

The lab combines application, infrastructure, and AI workloads with Azure Monitor to demonstrate end-to-end observability, alerting, troubleshooting, and agent-assisted operations. See the [resource inventory](docs/REFERENCE.md#what-gets-deployed) for deployed components.

[![Azure Observability Lab architecture: operational telemetry and response, customer application, and optional Event Hubs to Fabric Real-Time Intelligence analytics](docs/architecture-overview-sre.svg)](docs/architecture.drawio)

### Microsoft Fabric observability architecture

[Stage Fabric](docs/STAGE-FABRIC.md) is optional. Azure Monitor remains the operational monitoring system. Fabric adds two ways to analyze Azure telemetry and a third way to monitor Fabric itself.

```mermaid
flowchart TB
    subgraph live["Stream Azure diagnostics"]
        direction TB
        hub["Azure Event Hubs<br/>diagnostics"] -->|Workspace identity| stream["Extended Eventstream<br/>AzureMonitorEvents"]
        stream -->|Ingest| db["MonitoringTelemetry<br/>AzureDiagnosticsRaw"]
        db -->|KQL| liveView["Live Health dashboard"]
    end
    subgraph mirror["Mirror Azure Monitor logs"]
        direction TB
        laws["Central workspace<br/>App Insights workspace"] -->|Selected tables| catalogs["Two mirrored catalogs<br/>Preview"]
        catalogs -->|OneLake shortcuts| endpoints["Eventhouse KQL endpoints<br/>Read-only external tables"]
        endpoints -->|KQL| views["Two mirrored dashboards"]
    end
    subgraph native["Monitor Fabric workloads"]
        direction TB
        items["Fabric items<br/>Jobs and operations"] -.->|Enable collection| monitor["Monitoring Item<br/>Preview"]
        monitor -.->|Workspace telemetry| logs["Monitoring destination<br/>KQL database"]
        logs -.->|Investigate| jobs["Job failures and duration"]
    end
    style live fill:#f3faf8,stroke:#82baae,color:#104b42
    style mirror fill:#f3f8ff,stroke:#8cadd0,color:#143956
    style native fill:#fffbf2,stroke:#d4b671,color:#663f08
    classDef azure fill:#e8f3ff,stroke:#2873ac,color:#143956
    classDef fabric fill:#e4f6f1,stroke:#087e72,color:#104b42
    classDef guided fill:#fff5db,stroke:#aa7219,color:#663f08
    class hub,laws azure
    class stream,db,liveView,catalogs,endpoints,views fabric
    class items,monitor,logs,jobs guided
```

**Solid arrows** show the default setup paths when prerequisites are met. **Dashed arrows** show a guided configuration. The Azure resource group contains the **F2 capacity** (Sweden Central); the workspace and its items belong to the Fabric tenant. F2 bills while active and [suspends daily at 20:00 UTC by default](docs/STAGE-FABRIC.md#default-daily-suspension).

| Investigation | Where to start |
|---|---|
| Did a new event arrive? | [Trace the live stream](docs/FABRIC-OBSERVABILITY.md#stream) from the diagnostic setting through Event Hubs and Eventhouse to the dashboard. The separate `LabSampleEvents` tile shows synthetic orders and cannot verify live ingestion. |
| Can I query existing logs without copying them? | [Compare both mirrors](docs/FABRIC-OBSERVABILITY.md#mirrors). Azure Monitor controls storage and retention; Fabric queries consume capacity. Check Fabric permissions separately. |
| Did a Fabric job fail or was it throttled? | Start in Monitor Hub and [Capacity Metrics](docs/FABRIC-OBSERVABILITY.md#capacity), then [query workspace events](docs/FABRIC-OBSERVABILITY.md#workspace). [Activator and Operations Agent](docs/FABRIC-OBSERVABILITY.md#alerts) are guided options, not automatically enabled. |

Run the [five read-only KQL checks](docs/FABRIC-OBSERVABILITY.md#checks) against the indicated databases, or explore [workload diagnostics](docs/FABRIC-OBSERVABILITY.md#workloads), [Azure integrations](docs/FABRIC-OBSERVABILITY.md#integrations), [governance](docs/FABRIC-OBSERVABILITY.md#governance) and [accelerators](docs/FABRIC-OBSERVABILITY.md#accelerators).

## Prerequisites

- An active Azure subscription
- Azure permissions to deploy resources and create custom roles and role assignments, plus Microsoft Entra permissions to manage the application and service principal used for Control Center sign-in and validate operator users. See [console deployment prerequisites](workloads/webapp/LAB-OPERATIONS.md#prerequisites) for details; Azure ownership does not override tenant restrictions on application registration.
- Azure CLI (`az`) 2.60 or later, logged in with `az login`
- `kubectl` (any recent version)
- Bicep CLI (bundled with `az` 2.20+), or Terraform 1.6+ if you take the Terraform path
- PowerShell 7+
- .NET 8 SDK for publishing the Control Center
- Optional AI stage: [Python 3.10+](https://www.python.org/downloads/)
- Optional SRE Agent stage: [npm](https://docs.npmjs.com/downloading-and-installing-node-js-and-npm) and [tar](https://www.gnu.org/software/tar/)

## Deploy

### Option 1: Deploy to Azure (portal, no local setup)

<details>
<summary><b>Check for Network Watcher in your subscription and region - if missing, prepare it here</b></summary>

In the Azure portal, check that `NetworkWatcher_<region>` exists in `NetworkWatcherRG` for your target subscription and is ready. If it is, skip preparation. If missing, open **[Cloud Shell](https://learn.microsoft.com/en-us/azure/cloud-shell/get-started/ephemeral?tabs=azurecli#start-cloud-shell)** in **PowerShell** and run the commands below. Use the same subscription and region in the portal wizard:

```powershell
git clone --branch main https://github.com/Azure-Samples/azure-monitor-lab.git
cd azure-monitor-lab
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$tenantId = Read-Host 'Tenant ID'
$subscriptionId = Read-Host 'Subscription ID'
$resourceGroup = Read-Host 'Resource group name'
$location = Read-Host 'Azure region (for example northeurope)'
$namePrefix = Read-Host 'Name prefix (press Enter for amlab)'
if ([string]::IsNullOrWhiteSpace($namePrefix)) { $namePrefix = 'amlab' }
az login --tenant $tenantId --use-device-code --output none
az account set --subscription $subscriptionId
. ./scripts/network-watcher.ps1
Ensure-LabNetworkWatcher -SubscriptionId $subscriptionId -TenantId $tenantId -Location $location -Confirm
```

Existing shared resources are preserved; only a missing group/watcher is created.

</details>

Once Network Watcher is ready, open the wizard:

<div align="center">

[![Deploy to Azure](https://aka.ms/deploytoazurebutton)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2FAzure-Samples%2Fazure-monitor-lab%2Fmain%2Finfra%2Fmain.json/createUIDefinitionUri/https%3A%2F%2Fraw.githubusercontent.com%2FAzure-Samples%2Fazure-monitor-lab%2Fmain%2Finfra%2FcreateUiDefinition.json)

</div>

The button opens the `main` portal wizard. In **Basics**, select your subscription, resource group and region, then enter an alert email and VM password. Adjust **Workloads** and **Monitoring & cost** as needed; all **Optional stages** (including the customer application) start off. Optional stages can incur charges.

If you enable the customer application's SQL dependencies, enter an Entra administrator **group** ID and name when prompted. No SQL password is needed.

After the portal deployment succeeds, open **[Cloud Shell](https://learn.microsoft.com/en-us/azure/cloud-shell/get-started/ephemeral?tabs=azurecli#start-cloud-shell)** in **PowerShell** and run the complete block below. Enter the same tenant, subscription, resource group and name prefix used in the portal deployment. It clones the repository if needed, or reuses your existing clone from preparation.

```powershell
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
if (-not (Test-Path -LiteralPath ./scripts/post-cloud-shell-deploy.ps1)) {
    if (-not (Test-Path -LiteralPath ./azure-monitor-lab)) {
        git clone --branch main https://github.com/Azure-Samples/azure-monitor-lab.git
    }
    Set-Location ./azure-monitor-lab
}
git switch main
git pull --ff-only origin main

$tenantId = Read-Host 'Tenant ID'
$subscriptionId = Read-Host 'Subscription ID'
$resourceGroup = Read-Host 'Resource group name'
$namePrefix = Read-Host 'Name prefix (press Enter for amlab)'
if ([string]::IsNullOrWhiteSpace($namePrefix)) { $namePrefix = 'amlab' }

./scripts/post-cloud-shell-deploy.ps1 -TenantId $tenantId -SubscriptionId $subscriptionId -ResourceGroup $resourceGroup -NamePrefix $namePrefix
```

The wrapper completes enabled stages and reports remaining manual actions. If AI is enabled, it starts **billable** traffic in the background; keep Cloud Shell open until it finishes. Use `-EnableStageAI:$false` to skip that traffic. See [AI setup](docs/STAGE-AI.md) for another batch and [Fabric workspace isolation](docs/STAGE-FABRIC.md#workspace-isolation-and-configuration) for custom workspace names.

**Already partially completed?** Do not blindly rerun setup; follow [partial-completion recovery](docs/POST-DEPLOYMENT.md#recovery-after-partial-completion). After completion, follow the [manual scenario setup](docs/POST-DEPLOYMENT.md) for the demos you need.

Local and Cloud Shell completion automatically start stopped lab compute/Web Apps
and wait for running states before publication, then verify AKS API readiness
before applying workloads. This resumes normal compute charges; Fabric is resumed
only when its completion is enabled. See [startup/readiness behavior](scripts/README.md#completion-startup-and-readiness).

### Option 2: Scripted one-shot (Bicep / Terraform, full control)

```powershell
# 1. Clone the repo and enter it
git clone --branch main https://github.com/Azure-Samples/azure-monitor-lab.git
cd azure-monitor-lab
git switch main

# 2. Copy the template and fill in basicConfiguration for your subscription
Copy-Item lab.config.json.example lab.config.json
notepad lab.config.json
# Save your changes and close Notepad before continuing.
# One-shot ignores enableStageA-E; AI, SRE Agent, Observability Agent, and customer scenarios remain optional.

# 3. Deploy (deploy.ps1 calls sync-config.ps1 for you)
./scripts/deploy.ps1
```

Fill in `basicConfiguration` in your local `lab.config.json` for a default deployment, including the resource group and regions. `advancedConfiguration` groups compute sizes, monitoring, access, and optional stage toggles. Existing flat configs still work. Defaults are `rg-azure-monitor-lab` and `northeurope`; the group is created or reused. Deployment can take tens of minutes and includes Control Center setup and selected optional agents. See [config layout](docs/REFERENCE.md#config-layout-and-compatibility) and [deployment reference](docs/REFERENCE.md#deploy).

<details>
<summary><b>VM and AKS node SKU choices</b></summary>

New portal, Bicep, Terraform, and scripted defaults match the [config example](lab.config.json.example): `Standard_EC2as_v5` for VMs and VMSS, and two `Standard_EC4as_v5` AKS system nodes. Existing explicit config values are preserved. These confidential-compute choices are not burstable or guaranteed for every subscription/region. Adjust `vmSize`, `vmssSize`, and `aksNodeVmSize` under `advancedConfiguration.compute` for availability and quota; VM/VMSS replacements must support the templates' confidential-VM security settings. Pre-flight checks availability, quota, and AKS system-pool minimums, not all service-specific compatibility requirements, and does not select replacements automatically.

</details>

<details>
<summary><b>Pre-flight check</b> (region SKU / quota validation before deploy)</summary>

Before creating anything, `deploy.ps1` runs [`scripts/preflight-check.ps1`](scripts/preflight-check.ps1), which checks in about 15 seconds that every VM SKU, vCPU quota, and PaaS resource type the lab needs is actually available in the region you picked for your subscription. It fails fast with a PASS/WARN/FAIL table instead of blowing up 20 minutes into the deployment. You can run it on its own to vet a region before committing (`./scripts/preflight-check.ps1 -Location westeurope`), or skip it with `./scripts/deploy.ps1 -SkipPreflight`.

If compute checks fail, pre-flight names the config keys to edit and lists candidates from a curated shortlist using the subscription's live SKU inventory and quota. Candidates are not automatically selected, price-ranked, or guaranteed to pass service-specific deployment validation. Their headroom is checked per setting; rerun deployment after editing to validate combined demand. The VMSS quota check covers its initial instance, not its autoscale maximum. A standalone pre-flight invocation uses its command-line defaults, not your local config; to check the example sizes explicitly:

```powershell
.\scripts\preflight-check.ps1 -Location northeurope -VmSize Standard_EC2as_v5 -AksNodeVmSize Standard_EC4as_v5 -AksNodeCount 2 -VmssSize Standard_EC2as_v5
```

For **insufficient quota**, open Azure Portal > Quotas > Compute, select the checked subscription and region, and request a new total family/regional vCPU limit covering existing usage plus lab demand. For **NotAvailableForSubscription**, more quota may not remove SKU restrictions: use an eligible size or region, or request SKU access through Help + support if needed. Do not copy an EC2as_v5 workaround into AKS: system pools require non-B-series nodes with at least 4 vCPUs and 4 GiB RAM, and at least two nodes ([AKS requirements](https://learn.microsoft.com/azure/aks/use-system-pools)). Keep pre-flight enabled rather than bypassing known blockers.

The pre-flight checks *availability and quota*, not *live service capacity*. Transient, region-wide shortages like AKS `AksCapacityHeavyUsage` have no pre-check API and only surface at deploy time. If one hits, change `location` in your local `lab.config.json` or retry (`-MaxDeployRetries 3`), since capacity frees up as other clusters are deleted.

</details>

**Deployment blocked by region access?** For `RequestDisallowedByAzure` / "The selected region is currently not accepting new customers", change the affected region in your local `lab.config.json` and rerun deployment. `location` controls the main infrastructure; `appServiceLocation` controls web apps, customer dependencies, diagnostic storage, and Event Hubs; `observabilityAgentLocation` controls the optional Observability Agent and its workspace. Region eligibility varies by subscription and service. Changing config does not move existing resources: after a partial deployment, review what was created and use a new resource group when resources cannot be relocated. See [known issues and recovery steps](docs/REFERENCE.md#troubleshooting), including SKU/quota restrictions, stopped AKS, and Fabric update failures.

A successful `deploy.ps1` run completes the selected setup. Continue with the [manual scenario setup](docs/POST-DEPLOYMENT.md) for only the scenarios you plan to present.

### Option 3: Staged workshop (progressive deployment)

Use the staged approach when you want to pause between capabilities, walk through the lab with an audience, or deploy only the stages needed for a particular demo. Select stages under `advancedConfiguration.stageToggles` in `lab.config.json` (`stageToggles` in legacy flat configs). The optional AI, SRE Agent, Observability Agent, and Fabric stages have separate toggles and prerequisites. Bicep deploys SRE Agent with `infra/stages/60-sre-agent.bicep`; Terraform deploys the compiled stage when `enable_stage_sre_agent = true`.

Step-by-step guides:

- [Bicep staged deployment](docs/DEPLOY-BICEP-STEP-BY-STEP.md)
- [Terraform staged deployment](docs/DEPLOY-TERRAFORM-STEP-BY-STEP.md)

Each staged guide includes the required completion command for every selected stage. After completion, use the [manual scenario setup](docs/POST-DEPLOYMENT.md) for only the scenarios you plan to present.

**Optional [Health Model Demo](docs/STAGE-HEALTH-MODEL-DEMO.md):** enable `advancedConfiguration.stageToggles.enableStageHealthModelDemo` to add the Café tutorial and lab user-flow model to the same resource group. It defaults off. Normal completion publishes the Café, connects both models to the Control Center, and verifies real requests, stored orders and telemetry.

### Lab Control Center

The [Lab Control Center](docs/LAB-CONTROL-CENTER.md) runs in the lab's existing **Web App**. Use it to control the lab from your browser, including starting, breaking, and restoring it.

Retrieve its URL in PowerShell or Azure Cloud Shell (PowerShell):

```powershell
$subscriptionId = Read-Host 'Subscription ID'
$resourceGroup = Read-Host 'Resource group name'
az webapp list --subscription $subscriptionId --resource-group $resourceGroup --query "[].defaultHostName" --output tsv | ForEach-Object { "https://$_" }
```

## Cost and lifecycle

> [!WARNING]
> **Ballpark:** Stages A-E: **EUR 6-10/day**; optional capabilities with light AI and agent use: **EUR 10-25/day**, assuming an eligible SRE Agent trial and automatic Observability Agent investigations remain off. These September 2026 estimates are not quotes or spending caps; region, telemetry, traffic, and usage can increase costs. See the [cost guide](docs/COST-GUIDE.md) for assumptions and service-specific charges.

> [!IMPORTANT]
> **Control costs:** Use **Control Center → Lab Operations → Stop Lab** when idle. VMs also auto-shutdown at **23:00 CET/CEST**. Fixed services and retained data still bill.

When finished, run teardown for your lab's resource group and verify deletion:

```powershell
$rg = "rg-azure-monitor-lab"   # change this to the RG used for your deployment
./scripts/teardown.ps1 -ResourceGroup $rg -Force   # deletes the whole resource group
```

Some resources, such as Key Vault and Microsoft Foundry accounts, retain their names during a soft-delete retention period after teardown. Because this lab generates resource names from the resource group ID, redeploying with the same resource group name can be blocked until retention expires or the affected resource is explicitly recovered or purged (where permitted).

`NetworkWatcherRG` is preserved by default. To also delete that **entire shared resource group**, explicitly opt in with `./scripts/teardown.ps1 -ResourceGroup $rg --delete-networkwatcherrg yes`. This can disrupt monitoring for unrelated workloads in the same subscription. `-Force` only skips confirmation; it does not enable Network Watcher cleanup.

Bicep script deployments recreate a missing regional watcher before deployment. For portal/raw Bicep redeployment after deleting this group, [restore the Network Watcher prerequisite](https://github.com/Azure-Samples/azure-monitor-lab/blob/feature/fabric-stage/scripts/README.md#network-watcher-prerequisites) first.

Verify cleanup of any tenant-scoped items too; deleting the Azure resource group or running `terraform destroy` alone does not remove Fabric workspace items. See [optional Fabric lifecycle and cleanup](docs/STAGE-FABRIC.md#suspend-and-resume).

## Documentation

| Doc | What's in it |
|---|---|
| [REFERENCE.md](docs/REFERENCE.md) | Full capability matrix · every deployed resource · demo walkthrough · cost breakdown · folder layout · optional add-ons · troubleshooting |
| [STAGE-FABRIC.md](docs/STAGE-FABRIC.md) | Optional F2 capacity, keyless Extended Eventstream, three dashboards, dual-workspace mirroring, verification, administrator prerequisites, scheduled suspension, and tenant-item cleanup |
| [Fabric observability labs](docs/FABRIC-OBSERVABILITY.md) | Trace a missing signal, correlate orders, investigate capacity and job failures, compare Azure Monitor integrations, and explore optional workloads with read-only KQL checks |
| [COST-GUIDE.md](docs/COST-GUIDE.md) | Dated resource inventory · public-rate examples · usage formulas · optional agents · stop-versus-delete guidance |
| [Lab Control Center](docs/LAB-CONTROL-CENTER.md) | Application guide, screenshot, traffic and agent capabilities, safety boundaries, and links to the guided scenarios |
| [HEALTH-MODEL-TUTORIAL.md](docs/HEALTH-MODEL-TUTORIAL.md) | Standalone course: explore, extend and break a user-flow health model on a small café workload; the [lab user-flow model plan](docs/healthmodel/lab/plan.md) is a bigger model of the same kind for this lab |
| [DEMO-SCENARIOS.md](docs/DEMO-SCENARIOS.md) | 80 numbered scenarios plus an introductory pitch, with stories, click-paths, starter prompts, and workload-based shortlists; includes [application troubleshooting](docs/DEMO-SCENARIOS.md#s72), [real customer PaaS dependencies](docs/DEMO-SCENARIOS.md#s73), and [Fabric Real-Time Intelligence](docs/DEMO-SCENARIOS.md#s74) |
| [POST-DEPLOYMENT.md](docs/POST-DEPLOYMENT.md) | Manual and optional preparation required by specific demo scenarios after deployment is complete |
| [PM feature integration guide](docs/PM-FEATURE-INTEGRATION-GUIDE.md) | End-to-end workflow and validation checklist for product managers adding new Azure features to every deployment path |
| [docs/DEPLOY-BICEP-STEP-BY-STEP.md](docs/DEPLOY-BICEP-STEP-BY-STEP.md) · [docs/DEPLOY-TERRAFORM-STEP-BY-STEP.md](docs/DEPLOY-TERRAFORM-STEP-BY-STEP.md) | Staged deployment tutorials |
| Stage notes: [A](docs/STAGE-A-FOUNDATION.md) · [B](docs/STAGE-B-WORKLOADS.md) · [C](docs/STAGE-C-ALERTING.md) · [D](docs/STAGE-D-SECURITY-POSTURE.md) · [E](docs/STAGE-E-OPTIONAL-ADVANCED.md) · [AI](docs/STAGE-AI.md) · [SRE Agent](docs/STAGE-SRE-AGENT.md) · [Observability Agent](docs/STAGE-OBSERVABILITY-AGENT.md) · [Fabric](docs/STAGE-FABRIC.md) | Per-stage speaker notes, including optional AI FinOps, agent evaluation, and Real-Time Intelligence stages |
| [docs/CUSTOMER-STAGE-HANDOUT.md](docs/CUSTOMER-STAGE-HANDOUT.md) | Per-stage time + cost cheat sheet |

## Support

Azure Observability Lab is not a production environment. It’s a safe place to experiment: deploy, explore, break things, learn, tear down, and repeat.

## Contributing & license

Contributions are welcome. See [CONTRIBUTING.md](.github/CONTRIBUTING.md) and the [Code of Conduct](.github/CODE_OF_CONDUCT.md). To report a security issue, see [SECURITY.md](.github/SECURITY.md).

Licensed under the [MIT License](LICENSE): free to use, modify, and redistribute (including for microhacks, hackathons, and your own demos), and provided as-is without warranty.
