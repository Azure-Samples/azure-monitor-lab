# Azure Observability Lab Control Center

The Control Center is the operational interface for the Azure Observability Lab: check infrastructure health, generate application traffic, run approved lab scripts, try the existing Foundry agents, generate deterministic agent-failure telemetry, and use direct SRE MCP management tools from the deployed web app. It brings those activities together without replacing the Azure portal or the lab's [guided scenarios](DEMO-SCENARIOS.md).

![Infrastructure Health first tab with resource counts and separate platform and telemetry signals](images/infrastructure-health.png)

![Control Center Traffic and Faults view with example resource context, request metrics, and scenario links](images/lab-control-center.png)

The screenshots use example resource names, simulated health results, and local test traffic. They are not live health reports.

Controls have inset card spacing, and the tab bar scrolls horizontally on narrow screens without clipping its labels. Panel changes and dialogs use brief entrance transitions; the interface respects the operating system's reduced-motion preference.

## Choose Your Starting Point

| Experience | Start here |
|---|---|
| Guided Scenarios | Follow [Demo Scenarios](DEMO-SCENARIOS.md) for the story, prerequisites, portal steps, queries, and expected observations. All existing workflows remain available. |
| Lab Control Center | Open the deployed application to generate activity and interact with the configured agents. Use Related Scenarios links to continue the relevant walkthrough. |

## Open The Application

1. Deploy the lab using one of the [documented deployment options](../README.md#deploy). The portal option includes the required Cloud Shell follow-up that publishes the application.
2. In the Azure portal, open the lab resource group, select its **App Service**, and choose **Browse**. The app opens at `/` with **Infra Health** selected. **Traffic & Faults** remains available without health or agent access.
3. Check the resource group and App Service shown in the environment strip before sending traffic or approving an operation.
4. For **Infra Health**, **Health Model**, **Lab Operations**, **Foundry Playground**, or **SRE MCP Assistant**, select **Sign In** with an approved lab operator account when prompted. Normal deployment configures console sign-in and permissions automatically. Optional agent tabs require their infrastructure stages to be selected.

The Control Center runs in the lab's existing App Service. It is not a separate Azure resource or a replacement for the Azure Resource Manager control plane. For local use, see the [web app developer guide](../workloads/webapp/README.md#run-locally).

## Customer-Facing Usage Experience

The optional `enableCustomerDependencies` extension replaces the dedicated customer app's static catalogue and synthetic successful checkout with real SQL catalogue/order calls, Service Bus submission, and Azure Functions processing. It remains off by default. The Control Center is not given customer database/queue access. Queue acceptance is shown as **Order accepted**; only a SQL `Completed` status becomes **Order confirmed** after refreshing. Submission retries preserve an order UUID instead of silently creating another order. Support and payment-decline profiles remain synthetic. See [Scenario 73](DEMO-SCENARIOS.md#s73) for prerequisites, cost, dependency monitoring, fault investigation and recovery.

For general incidents use the repository [application-troubleshooter agent](../.github/agents/application-troubleshooter.agent.md) in VS Code or Copilot CLI. It follows verified Health Model dependencies when available and correlates them with observed application telemetry, metrics and changes; model status alone is not root cause. [Scenario 72](DEMO-SCENARIOS.md#s72) documents tool setup, SRE MCP collaboration, optional human-mediated Observability Agent handoff and approval-gated starter prompts.

Open `/customer/` from the **Customer app** link in the header to run a customer journey that is intentionally separate from the operator interface, with the Azure Observability Lab title and logo. Without the slot scenario it shares the Control Center App Service; with the opt-in slot scenario it runs on a dedicated customer Web App on the shared plan, and its root redirects to `/customer/`. Both use the same Application Insights resource. Page views and business events cover a six-step commerce funnel, support-agent detours, synthetic cohorts, A/B variants, abandonment, payment decline, completion, and repeat sessions.

Use **Lab Operations → Generate Customer Traffic** to drive 1-100 isolated browser users through the real interface with bounded concurrency and repeat sessions. The approval freezes every parameter and exact target before the independent job starts. The same generator remains available as `scripts/generate-usage-traffic.ps1` for local or administrative use. Then follow [Scenario 70](DEMO-SCENARIOS.md#s70) through Application Insights Users, Sessions, Events, Funnels, User Flows, Cohorts, saved queries, and the customer-usage workbook. The Control Center remains the operations plane and does not contaminate the customer funnel.

## Workspaces

### Customer Slot Permission Migration

Runner discovery and slot trigger/rollback scripts read site metadata with `az resource show`, not `az webapp show`. The latter also requests runtime configuration and publishing profiles in current Azure CLI versions; those reads are deliberately outside the scoped slot role. Publication must finish before the slot is armed: customer production `/healthz` must return 200, and the broken slot must return 503. A 404 indicates that the application is not serving the expected endpoints; do not retry a swap.

The opt-in customer slot operation uses a role assignment scoped to the dedicated customer Web App. Its assignment name includes a scope-migration seed so redeployment does not attempt to change an existing resource-group assignment's immutable scope. Older resource-group-scoped slot grants are not automatically deleted; review and remove them only after verifying the replacement customer-app grants for both the runner and SRE action identities.

| Tab | Available activities | Requirements |
|---|---|---|
| Infra Health (first/default) | Check only VMs, VM scale sets, AKS clusters, and web apps. Inspect Azure platform availability, VM heartbeats, AKS reporting, and App Service server errors. | Enabled read-only backend access to the lab resource group and central workspace, plus an approved signed-in operator. No AI or SRE stage is required. |
| Health Model | View a health model's entities as a tree with each entity's state and its signals' current values. Send one Degraded external report to a chosen entity. | Enabled health access, an approved signed-in operator, and roles for the app identity on each model (see [Health Model](#health-model)). |
| Traffic & Faults | Health checks, deliberately slow requests and errors, dependency calls, checkout outcomes, bounded traffic runs, and a confirmation-gated performance experiment. Inspect request history, latency, and trace IDs. | The published lab web app. The optional AI and SRE stages are not required. |
| Lab Operations | Start, break, or restore the lab; start the load ramp; generate customer usage traffic; simulate high CPU on both demo VMs; send custom logs; add a release marker; or, when explicitly enabled, change customer production to the broken or working deployment slot. Review exact targets and parameters, then track the independent job. | Azure job, pinned image with Chromium, managed identities, private journal, and operator access, all configured by deployment. Customer traffic requires the deployed `/customer/` experience; CPU simulation requires both VMs running with ready VM Agents. Slot changes require `enableSlotFailureScenario` and a verified recovery path; only the dedicated customer app is swapped, while the Control Center stays available. |
| Foundry Playground | Run an approved task against an existing lab agent; generate eleven deterministic broken/fixed agent, model, handoff, tool, retry, trace-quality, and token-efficiency profiles; follow the end-to-end Application Insights checklist; run a bounded mixed alert storm for Scenario 64; or generate a separately consented, billable token anomaly for Scenario 65. | App Service authentication and an approved operator. Deterministic scenarios are metadata-only and do not call a model. Real agent and token-anomaly calls also require Stage AI; deployment prepares the four agents and access. |
| SRE MCP Assistant | Ask questions about configured SRE resources and use allowed management tools. Review exact tool arguments before approving a change and inspect the operation log afterward. | Stages AI and SRE Agent, plus an approved operator. Deployment packages MCP and configures host-model access. |

The SRE MCP Assistant does **not** create SRE investigation threads or run autonomous investigations. Its host model selects direct MCP tools. The investigation scenarios remain separate workflows in the SRE portal. Foundry tasks continue to use their existing temporary Foundry threads; that is a different service and workflow.

## Infrastructure Health

The first tab checks the configured lab resource group when opened. **Refresh** requests a new snapshot after the one-minute cache expires; switching tabs does not poll Azure. The time shown is the snapshot time, and individual signals show their observation times. If refresh fails, the previous snapshot stays visible with a warning. The shared **Web app health** field checks `/healthz` automatically on page load and each infrastructure refresh. This independent endpoint check can succeed even when Azure access or telemetry checks fail.

The resource table and status totals include **only virtual machines, VM scale sets, AKS clusters, and web apps**. Workspaces, Application Insights components, App Service plans, storage, networking, and other supporting resources are excluded. The table keeps **platform availability** and **workbook telemetry** separate: a platform-available app can still have critical request failures. No data, inaccessible workspaces, partial queries, and stale platform reports are not silently converted to green.

| Signal | Healthy | Warning | Critical / Unknown |
|---|---|---|---|
| VM heartbeat, last hour | At most 5 minutes old | More than 5, at most 15 minutes old | More than 15 minutes: Critical. No heartbeat within the hour: Unknown. |
| AKS, 15-minute samples | Nodes reporting, at most 5 reported restarts | More than 5 reported restarts | No nodes reporting after a successful query: Critical; query or pod data unavailable: Unknown. |
| App Service HTTP logs, 15 minutes | Requests recorded, no HTTP 5xx | 1-4 HTTP 5xx | At least 5: Critical; no requests: Unknown. |
| Azure Resource Health | Available | Degraded | Unavailable: Critical. No assessment or report older than 30 minutes: Unknown. |

Telemetry thresholds follow the [Health Dashboard workbook](../infra/modules/workbook.bicep). AKS restarts are the workbook's sum of reported per-pod maximum counters in the sample window, not a calculated restart increase. Missing tables, collection delay, intentional failures, and stopped resources can affect results. AKS-managed resources in a separate `MC_` group are outside the inventory scope; node and pod signals still come from this lab's cluster telemetry. VM scale sets use platform availability only, not per-instance telemetry checks, and remain **Unknown** when no current assessment is available.

The tab does not start investigations, use a model, probe arbitrary endpoints, restart resources, or make configuration changes. **Health Dashboard** opens the existing workbook for trends and deeper analysis. See [health access setup](../workloads/webapp/README.md#infrastructure-health).

## Health Model

![Health Model tab with the café model's entity tree, signal values and a Degraded user flow after a report](images/health-model.png)

The screenshot uses example data.

The **Health Model** tab reads one of the configured models when opened: the lab's user-flow model `hm-amlab-flows` (deployed by `scripts/deploy-lab-healthmodel.ps1`) or the café tutorial model `hm-lab-cafe` (built by `scripts/build-healthmodel-tutorial.ps1`). Entities appear as a tree from the root, each with its state and its signals' latest values. **Refresh** reads the model again.

**Send Degraded Report** sends one external health report (`ingestHealthReport`) to the chosen entity, by default a user flow (`shop-demo` or `order-coffee`). The report uses the signal `control-center-report`, value 1, and expires after 15 minutes, so the entity returns to its signal-based state on its own. If the entity has a Degraded alert, as `shop-demo` does, the alert fires and notifies its action group. The view refreshes a few times after sending; the model can take up to a minute to show the change. This is the console form of `az monitor health-models entity ingest-health-report`.

Targets live in `LabConsole:HealthModels` (`workloads/webapp/appsettings.json`) and can be overridden with app settings such as `LabConsole__HealthModels__1__ResourceGroup`. The lab model has no resource group there, so it uses the lab's own group (`LabConsole:ResourceGroup`). The subscription comes from `LabConsole:Health:SubscriptionId`. The app identity needs a custom *Health Model Reporter* role on each model, since no built-in role has the report action. `scripts/deploy-lab-healthmodel.ps1` grants it on `hm-amlab-flows`. For the café, pass the app identity to `scripts/build-healthmodel-tutorial.ps1 -ControlCenterPrincipalId <id>` (`az webapp identity show -g <lab resource group> -n <app> --query principalId -o tsv`). Pass it on the first build: a rerun replaces every café entity and removes changes made by hand, such as the tutorial's §4 signal. Without the role the tab shows the denied read or report.

## Lab Operations

![Lab Operations with the approved script actions and an example completed run](images/lab-operations.png)

The screenshot uses example configuration and a simulated run. No real operation was executed to produce it.

The allowlisted actions reuse repository scripts through an independent Azure Container Apps Job. Every action requires a five-minute proposal, review of the script, exact lab target and image digest, resource-group confirmation, and approval of changes and charges. The UI shows Azure execution status and links to the job's execution history. Switching away stops automatic status checks, not the job.

**Generate Customer Traffic** discovers the single app-prefixed Web App, verifies `/customer/`, then runs the real Chromium journey generator with 1-100 users, concurrency 1-10, and repeat users no greater than total users. The default is 24 users, 4 concurrent browsers, and 6 repeat users. The job is not automatically retried; inspect run history and ingested telemetry before submitting another operation.

Use **Stop Lab** when the environment is idle. It deallocates VMs and VMSS instances, stops AKS, and stops the other Web Apps in the resource group, including the separate customer app. The Control Center stays running so you can check progress and select **Start Lab** later. Fixed services, retained resources, telemetry, and optional agents can continue billing.

Customer slot operations are part of **Break the customer app**, not a separate button. No choice is preselected. Review shows the exact script, target, and impact before resource-group confirmation and explicit approval. **Broken deployment slot** uses the guarded trigger (`slot-failure`). In a slot-only lab, **Restore working customer slot** uses the guarded rollback (`slot-restore`), which does nothing if production is healthy and the broken slot is armed, and refuses ambiguous states. With dependencies enabled, recovery uses **Restore customer application** instead. The Control Center remains available. See [Scenario 71](DEMO-SCENARIOS.md#s71) for the separately configured, narrowly scoped Azure Monitor/SRE Agent recovery plan; keep Autonomous recovery off when idle.

**Simulate High CPU** submits fixed 10-minute loads to the Linux and Windows demo VMs without restarting them or using AKS. It validates both tagged targets and their VM Agents first, uses guest overlap locks and expiry, and reports submission rather than confirmed CPU or alert success. Watch **Percentage CPU** for each VM in Azure Monitor; VM health rows here assess heartbeats, not CPU. B-series CPU credits and alert evaluation windows can affect the observed result. Cancellation or Restore Lab does not stop an accepted CPU command. See [CPU simulation details](../workloads/webapp/LAB-OPERATIONS.md#simulate-high-cpu).

**Break Lab is disruptive.** Start and Restore can increase costs, the ramp generates about an hour of load, and ingested events/annotations are not undone by cancellation. Failed scripts can leave partial changes. The app never automatically resends an uncertain dispatch; refresh its status and inspect the resources first.

**Break the customer app** is the single customer-only exercise menu: choose **Broken deployment slot**, **Slow SQL-backed customer operations** (a fixed 3-second application-side delay, not SQL database degradation), or **Fail customer order processing**. Dependency choices appear only with the real backend and updated runner configured. The existing review, exact resource-group confirmation and approval are required; opening the menu creates no fault or traffic. Faults persist until explicit recovery, and the journal prevents stacking another customer fault, even after partial failure or browser/app restart. If choices are disabled, their labels and the menu explain that a previous exercise needs approved recovery. External recovery does not clear the journal lock: approve the offered recovery even if the customer app already appears healthy.

After requesting a fault, use **Copy troubleshooting prompt**, **Open SRE Agent**, or **Open customer Health Model** from the investigation panel. The prompt describes symptoms and the dispatch reference time without naming the injected setting. Paste it into the `application-troubleshooter` agent in VS Code/Copilot CLI or SRE Agent; opening a link never submits a task or approves mitigation. Unknown/stale Health Model signals must be cross-checked against real telemetry.

**Restore application** resets both customer slots' delay and processor failure, restarts only the dedicated customer targets, restores the working slot and checks HTTP health/SQL catalogue. It does not create or replay orders, recover dead letters, or prove prior fulfilment. The menu's **Restore customer application** choice uses the same full recovery. See [fault menu details and permissions](../workloads/webapp/LAB-OPERATIONS.md#break-the-customer-app). Existing labs need an updated Control Center package, independent runner image and bootstrap/RBAC, not just the browser bundle. Start and Restore can increase costs, the ramp generates about an hour of load, and ingested events/annotations are not undone by cancellation. Failed scripts can leave partial changes. The app never automatically resends an uncertain dispatch; refresh its status and inspect the resources first.

Normal deployment provisions the registry, environment, image, job, sign-in, roles, and persistent journal automatically. No GitHub credentials or manual enablement are needed. The Web App starts one approved job rather than executing shell commands locally. Deployment prerequisites, delegated runner permissions, costs, and recovery are in the [Lab Operations reference](../workloads/webapp/LAB-OPERATIONS.md).

**Start Lab with Fabric:** the runner needs `Microsoft.Fabric/capacities/read` and `Microsoft.Fabric/capacities/resume/action`, assigned only on the lab's F2 capacity. Deployment and console bootstrap configure this separate role when Fabric is present. If an older runner fails after starting the VMs/AKS while F2 stays paused, inspect its execution logs and capacity-scoped access before retrying; resource-group Reader access cannot resume Fabric. Refresh console bootstrap after adding Fabric to an existing lab. Resuming F2 restarts active-capacity billing.

## Connection Status

The environment strip remains visible across tabs. Statuses reflect the most recent requested check, not continuous monitoring:

- **Resource group / App Service:** deployment context supplied by the backend, not an environment selector.
- **Web app health:** the latest `/healthz` result and response time, checked on page load, infrastructure refresh, and manual health actions. It shows Checking while pending and Unavailable on HTTP, network, or timeout failures. It is not the health of the whole lab.
- **SRE MCP runtime:** checked when its tab opens or its connection is refreshed. Runtime connected means MCP tool discovery succeeded; it does not prove every Azure permission or model call will succeed.
- **Foundry catalog:** checked when its tab opens or its availability is refreshed. An available-agent count means discovery succeeded, not that a task has run.
- **Not checked, Sign-in required, or Unavailable:** no successful check has established availability. Use the status details in the corresponding tab before continuing.

Opening tabs checks availability only; model execution still requires usage consent. Missing services are not provisioned by opening the Control Center.

## From Controls To Scenarios

| Control Center activity | Guided scenario | What to observe |
|---|---|---|
| Infrastructure health snapshot | [1: Health Dashboard](DEMO-SCENARIOS.md#s1) | Resource-scoped availability and workbook-derived traffic lights, including unavailable or stale data. |
| Health model view and Degraded report | [45: Service Group + Health Model](DEMO-SCENARIOS.md#s45), [Health model tutorial](HEALTH-MODEL-TUTORIAL.md) | Entity states and signal values, and a user flow that turns Degraded until the external report expires. |
| Start, break, and restore lab scripts | [8: Break the lab](DEMO-SCENARIOS.md#s8) | Resource changes and delayed telemetry/alerts after an explicitly approved job. |
| Simulate High CPU | [7: Alerts](DEMO-SCENARIOS.md#s7), [17: Dynamic Thresholds](DEMO-SCENARIOS.md#s17) | Each VM's Percentage CPU, the static CPU alert, and a dynamic baseline when enough history exists. |
| Load ramp, custom logs, and release markers | [13: Smart Detection](DEMO-SCENARIOS.md#s13), [24: Custom Logs](DEMO-SCENARIOS.md#s24), [33: Release annotations](DEMO-SCENARIOS.md#s33) | The corresponding script-driven workload and monitoring evidence. |
| Health, slow, error, and dependency requests | [3: Application Insights](DEMO-SCENARIOS.md#s3) | Server requests, failures, dependencies, and correlated traces. |
| Checkout and payment outcomes | [28: Custom metrics and events](DEMO-SCENARIOS.md#s28) | Business telemetry and checkout outcomes. |
| Controlled traffic and error bursts | [7: Alerts](DEMO-SCENARIOS.md#s7), [13: Smart Detection](DEMO-SCENARIOS.md#s13) | The relationship between generated activity, telemetry, and detection. Follow the scenario's dedicated ramp or threshold requirements where needed. |
| Deterministic agent scenarios | [69: End-to-end Application Insights incident](DEMO-SCENARIOS.md#s69), [61–63: Agent failures](DEMO-SCENARIOS.md#s61) | Browser-to-request correlation; agent/model/handoff/tool hierarchy; technical, task, performance, trace, retry, token, cohort, and version evidence; broken-versus-fixed verification. |
| Performance experiment | [18: Code Optimizations](DEMO-SCENARIOS.md#s18), [29: Profiler and Snapshot Debugger](DEMO-SCENARIOS.md#s29) | Profiling and diagnostic evidence after the required traffic and collection interval. |
| Foundry agent tasks | [53: AI FinOps](DEMO-SCENARIOS.md#s53) | Reported model usage, traces, and cost analysis; use the scenario's setup for its full workload. |
| SRE resource, connector, and readiness questions | [54: SRE Agent readiness](DEMO-SCENARIOS.md#s54) | Agent configuration and access prerequisites, without automatically starting an investigation. |
| Open the Workbook or Grafana destination | [1: Traffic-Lights Workbook](DEMO-SCENARIOS.md#s1), [4: Kubernetes and Grafana](DEMO-SCENARIOS.md#s4) | The broader monitoring views in Azure. The Control Center does not replace those dashboards. |

Related Scenarios links are navigation, not execution shortcuts. The [scenario catalog](DEMO-SCENARIOS.md) remains the source of truth for prerequisites and complete click-paths. Browser traffic alone does not guarantee an alert, a Smart Detection incident, or a profiler recommendation; ingestion, sampling, thresholds, and collection time still apply.

## Safety And Access

- Traffic targets the deployed demo application. Errors and delays are intentional; the performance experiment can affect other users of that app. Browser runs are capped at 30 requests, and Stop prevents subsequent requests rather than undoing work already sent.
- Traffic counters and request history include deliberate actions and traffic runs, not automatic header checks. Clearing results preserves the latest header health result and does not delete Azure telemetry.
- Infrastructure health and optional agent access are configured by deployment and require operator-restricted App Service Authentication. Backend service calls use the app's managed identity, not delegated permissions from each browser user.
- Lab Operations has a separate runner identity and single-use script approvals. Cancellation does not undo Azure changes; the ramp and bounded VM CPU loads can keep running after the Azure job completes. VM Run Command access is elevated guest execution scoped to the two demo VMs.
- Foundry tasks and MCP host-model questions require usage consent. Existing model charges apply. Do not submit secrets or sensitive data.
- MCP writes require a separate, expiring approval of the exact tool and arguments. A lost or timed-out response can leave the operation outcome unknown; check Azure before repeating it. Stop Waiting is not a guarantee of cancellation.
- Opening a tab creates no roles or resources. Deployment, not a browser request, configures access. Existing agent API contracts and approval gates are unchanged.

## Setup And Reference

- [Lab deployment options](../README.md#deploy).
- [Infrastructure health configuration and read-only access](../workloads/webapp/README.md#infrastructure-health).
- [Lab Operations runner configuration, permissions, and recovery](../workloads/webapp/LAB-OPERATIONS.md).
- [Foundry access and developer reference](../workloads/webapp/README.md#enable-foundry-access).
- [SRE MCP configuration, permissions, limits, and recovery](../workloads/webapp/SRE-MCP.md).
- [Observability Agent deployment, cost, privacy, and demo workflow](STAGE-OBSERVABILITY-AGENT.md).
- [Complete guided scenarios](DEMO-SCENARIOS.md).

The app's Guide and Scenarios links target the published `main` documentation. When previewing an unmerged feature branch, read this guide from that branch until it is merged. No Azure redeployment is performed by reading the guide.