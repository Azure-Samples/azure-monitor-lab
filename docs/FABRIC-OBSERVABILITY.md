# Fabric observability labs

**A dashboard has gone quiet. Did the application stop, did the stream break, or did the capacity pause?** Start with the practice dashboard or follow the live investigation below. These exercises extend [scenarios 74-80](DEMO-SCENARIOS.md#s74) without requiring a second capacity.

<a id="practice"></a>
## Practice after Stage Fabric setup

Leave `seedSampleData` enabled (default). Open **Fabric Observability Labs - SYNTHETIC** in the lab workspace or follow the **F1-F9 synthetic exercises** link in the setup summary. Select a page, answer its title question and inspect the tile query. Each page runs independently on inline KQL data, even if no live events have arrived. No copy/paste, extra workload, admin integration or alert delivery is required. Use an active capacity and an account with dashboard and database access.

| Page | Expected practice result | Compare with live evidence |
|---|---|---|
| F1 | Order A reached the destination but returned 503. C has a delivery gap, not proof of a failed order. | [Live Health dashboard](#stream) |
| F2 | The warehouse scan contributes 80 of 95 CU-seconds in the throttled interval. This is not a model of F2 smoothing. | [Capacity Metrics](#capacity) |
| F3 | Copy recovered; Pipeline is still failed. | [Latest job state](#workspace) |
| F4 | Spark waited 8.5 seconds; Warehouse spent 7 seconds executing. | [Native workload views](#workloads) |
| F5 | AppRequests took 3 seconds to reach the source but was first observed at 120 seconds. Exclude the negative Perf delay. | [Both mirror dashboards](#mirrors) |
| F6 | Spark has the largest gap (30); check the emitter and mapping first. | [Integration routes](#integrations) |
| F7 | Report B had an access change and no recorded views. | [Governance review](#governance) |
| F8 | Only Job B would notify now. No rule or message is sent. | [Alert rehearsal](#alerts) |
| F9 | Investigate 09:05 across signals. The 09:10 gap coincides with suspension. | [Accelerator selection](#accelerators) |

These are simulations, **not** proof of real monitoring, mirroring, licenses, tenant configuration or deployed accelerators. For live exercises, check each feature's own setup status and prerequisites.

<a id="native"></a>
## Native demonstrations

Open **Monitor** in Fabric and filter to your lab workspace. These are real executions with training inputs, not production incidents. They do not require Workspace Monitoring. With default sample seeding, look for:

| Item | Evidence |
|---|---|
| `LabDemoWait` | Completed pipeline. Inspect the five-second Wait activity and compare its duration with the full run. |
| `LabDemoFail` | Failed pipeline. Open the Fail activity and locate `LAB_DEMO_001`. Any other failure needs investigation. |
| `LabDemoSpark` | Completed notebook attached to `LabDemoLakehouse`. Inspect the Spark job and aggregation of 100 generated orders (10 flagged, 90 unflagged). No records are written to the Lakehouse. |

Open `LabDemoInvestigation` in the workspace for editable queries against the streaming database. Compare ingestion rate with recent diagnostics before switching to the separate synthetic correlation tab. The sample jobs do not feed the Azure diagnostics stream. Workspace Monitoring queries require separate collection and new activity after enablement.

## Live and guided exercises

| Question | Exercise | Required access | Real-Time Intelligence (RTI) |
|---|---|---|---|
| Did Azure events arrive? Which orders failed? | [F1 Stream and impact](#stream) | Existing Stage Fabric database and dashboard | Yes |
| Is compute the bottleneck? | [F2 Platform and capacity](#capacity) | Monitor Hub; capacity admin or shared Metrics app | Optional |
| Which jobs failed in my workspace? | [F3 Workspace Monitoring](#workspace) | Existing monitoring destination and source ID | Yes |
| Where do I investigate a particular workload? | [F4 Workload diagnostics](#workloads) | Existing item and appropriate viewer/operator permissions | Varies |
| Which Azure copy am I looking at? | [F5 Mirroring](#mirrors) | Existing mirrored catalog and KQL endpoint | Optional; checks use KQL |
| Which signals can cross the boundary? | [F6 Integration choices](#integrations) | Read access to configured source and destination | Varies |
| Who changed what? | [F7 Governance and audit](#governance) | Authorized administrator or sanitized export | Optional |
| How do I detect and investigate the next incident? | [F8 Events, alerts and agents](#alerts) | Real-Time hub and existing rules or agents | Yes, except basic email |
| Build or reuse? | [F9 Accelerator workshop](#accelerators) | Public samples; deployment not required | Varies |

This is a practical crosswalk to the **28 December 2026 Fabric Observability & Monitoring catalog**, parts I and II (platform p.12, workspace p.13, workloads p.14, governance and alerts p.15, integrations p.16, accelerators p.17, architecture p.18). Preview labels reflect the snapshot, not a guarantee of availability. Check current [Fabric documentation](https://learn.microsoft.com/fabric/) and [updates](https://community.fabric.microsoft.com/category/fabricupdatesblogs/blog/fbc_fabricupdatesblogs) for your tenant and region.

**Before starting:** use the [Stage Fabric checklist](STAGE-FABRIC.md#after-deployps1-checklist) and record the workspace, active capacity, database and UTC start time. Read-only queries still consume capacity. Do not resume shared capacity, enable collection, grant roles, install apps or start agents just to complete this guide. If a prerequisite is absent, record **not available** and the responsible owner. Never use a production tenant as a substitute. Keep names, identifiers, SQL, prompts and payloads out of shared evidence.

<a id="checks"></a>
## Run the checks

Use PowerShell 7 from the repository root with Azure CLI signed into the Fabric tenant and query permission on the chosen database. Copy the **Query URI** from that database's details, not the Fabric browser URL or ingestion URI. Each invocation runs one query; it never runs setup. Alternatively open the linked KQL in a Queryset. For custom table names adapt the query in your own tab.

```powershell
$db = @{
  QueryServiceUri = Read-Host 'Streaming database HTTPS query URI'
  DatabaseName = 'MonitoringTelemetry'
}
.\scripts\test-fabric-observability.ps1 @db -Check stream
# Only when the setup summary confirms synthetic seeding:
.\scripts\test-fabric-observability.ps1 @db -Check samples
```

| Check / query | Database | Evidence | Attention |
|---|---|---|---|
| [stream](../scripts/fabric-queries/stream.kql) | Streaming | Envelopes ingested in 15 minutes | 1 if the newest observed envelope is over five minutes old |
| [samples](../scripts/fabric-queries/samples.kql) | Streaming | Matching seeded pairs, independent of age | Missing or malformed pairs when at least one seeded correlation is present |
| [jobs](../scripts/fabric-queries/jobs.kql) | Monitoring destination | Distinct item/job instances seen in 24 hours | Latest observed state is failed |
| [central](../scripts/fabric-queries/central.kql) | Central mirror | HTTP log rows in one hour | HTTP 5xx rows |
| [requests](../scripts/fabric-queries/requests.kql) | App Insights mirror | Sampling-weighted requests in one hour | Sampling-weighted unsuccessful requests |

`Verified` means positive evidence with no flagged condition, **not** overall health. `Pending` means no qualifying rows. `ActionRequired` means inspect the flagged count; it is not permission to remediate. The five-minute threshold is a teaching aid, not an SLA. An idle lab or missing ingestion timestamps can explain silence. A missing table, wrong endpoint, denied access or partial query failure is an error, not zero. Check the database selector, schema, collection status and permissions before retrying.

<a id="stream"></a>
## F1. Trace one request to an outcome (15 minutes)

1. Note the time. In the Control Center use **Traffic & Faults** to run **Simulate Checkout** once with a successful outcome. Record the HTTP status. This is a demo call, not a real purchase. If traffic generation is not authorized, use recent existing activity instead.
2. Follow [74](DEMO-SCENARIOS.md#s74): inspect the Azure diagnostic setting, `diagnostics` Event Hub incoming messages and `AzureMonitorEvents` Live view. Compare input/output rates and node errors in the same window. Input with no output suggests a route, processing or delivery issue. Check the destination before changing the source.
3. Run `stream`, then run this in `MonitoringTelemetry`. It handles both batched and single records. Compare **envelopes** with [76's dashboard](DEMO-SCENARIOS.md#s76) ingestion rate and **expanded events** with its recent telemetry tile. Do not add counts across those two units.

```kusto
AzureDiagnosticsRaw
| where ingestion_time() > ago(15m)
| extend Arrived=ingestion_time(), Envelope=pack_all()
| extend Events=iff(gettype(Envelope.records) == 'array', Envelope.records, pack_array(Envelope))
| mv-expand E=Events
| extend Category=coalesce(tostring(E.category), tostring(E.metricName), 'Unclassified'),
         Status=toint(parse_json(tostring(E.properties)).ScStatus)
| summarize Events=count(), ServerErrors=countif(Status between (500 .. 599)) by Category, bin(Arrived, 5m)
| order by Arrived desc
```

4. If the stream has data but HTTP logs are absent, check the diagnostic category and [75's schema adapter](DEMO-SCENARIOS.md#s75). If KQL has data but every tile fails, verify the [dashboard database binding](STAGE-FABRIC.md#5-open-the-automatically-provisioned-dashboard). A metric record is not proof of a checkout.
5. Run `samples` and inspect [77's synthetic tile](DEMO-SCENARIOS.md#s77). Expect two pairs: `SYNTHETIC-001` Error/Failed (49) and `SYNTHETIC-002` Healthy/Completed (25). Use the join below to explain why timestamp proximity alone cannot identify an affected order. The checkout above does **not** update these fixtures.

```kusto
let S = LabSampleEvents | where IsSynthetic and SampleId startswith_cs 'amlab-synthetic-v1-';
S | where Kind == 'Operational' | project CorrelationId, Signal=Outcome
| join kind=inner (S | where Kind == 'Business' | project CorrelationId, Order=Outcome, Amount) on CorrelationId
| project CorrelationId, Signal, Order, Amount
```

**Pass:** identify the last stage with live evidence, the first stage without it and the separate synthetic result. A populated sample tile cannot clear a streaming incident.

<a id="capacity"></a>
## F2. Follow a capacity timepoint to an expensive query (10 minutes)

1. In **Monitor Hub**, filter to the lab workspace and a recent run. Record trigger, start, duration, status and retry history. Check application health, capacity, agents and alerts where exposed in the preview. Basic health does not imply logs or traces are enabled. If the workspace has no scheduled workloads, use F1 and the capacity view instead.
2. Open the [Capacity Metrics app](STAGE-FABRIC.md#capacity-metrics-credentials) for the exact F2. Compare a quiet interval with the investigation window. At a 30-second timepoint split interactive from background CU consumption, sort by item and check delays/rejections. Inspect storage and on-demand compute separately. The catalog's standard views cover 14 days of compute and 30 days of storage. Smoothing can carry earlier work forward; high utilization alone does not prove throttling.
3. If the [redesigned app](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/a-new-look-and-new-capabilities-in-the-capacity-metrics-app-preview/5374114) is enabled, use the cross-capacity heatmap to locate the interval. Compare throttle duration, CU-seconds and smoothed item details, then storage. Do not add smoothed consumption to raw usage.
4. **Optional Warehouse:** from a Warehouse operation use [expensive-query navigation](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/find-expensive-queries-from-capacity-metrics-generally-available/5393588) into Warehouse Monitor. Match the time and request, then compare CPU, scans, result-cache use, distributed steps and errors. Navigation and the preview query experience have separate availability. Without navigation use F4. Keep SQL text private.
5. For a blank interval check capacity state and [79's suspension schedule](DEMO-SCENARIOS.md#s79). Compare an existing suspend/resume event with the gap; don't induce overload or pause a shared demo. **Pass:** recommend query optimization, moving background work, or investigating ingestion, citing a specific observation that rules out one alternative.

<a id="workspace"></a>
## F3. Find a failed job across workspaces (10 minutes)

**Optional preview.** Use the [manual monitoring checklist](STAGE-FABRIC.md#manual-monitoring-and-operations-agent-setup). Distinguish legacy workspace logging from the Monitoring Item. Inspect which item collects for the source (only one at a time), its routes and destination region. Do not transfer ownership. Central destinations can receive several workspaces subject to regional rules. Check the actual retention setting (catalog default 30 days), access and CU cost. Only activity after enablement is collected.

Open the Monitoring Item's KQL database, not `MonitoringTelemetry` by assumption. Run `.show tables` separately, inspect the schema of [ItemJobEventLogs](https://learn.microsoft.com/fabric/fundamentals/item-job-event-logs) and locate a supported recent job in Monitor Hub. Use the **source** workspace ID from its URL.

```powershell
.\scripts\test-fabric-observability.ps1 -Check jobs `
  -QueryServiceUri (Read-Host 'Monitoring database query URI') `
  -DatabaseName (Read-Host 'Monitoring database name') `
  -WorkspaceId (Read-Host 'Source workspace GUID')
```

Replace the zero GUID below. Compare the latest status with Monitor Hub. To investigate failures, filter **after** selecting the latest event, not before. A job in progress is not a success.

```kusto
ItemJobEventLogs
| where Timestamp between (ago(24h) .. now())
| where WorkspaceId =~ '00000000-0000-0000-0000-000000000000' and isnotempty(JobInstanceId)
| summarize arg_max(Timestamp, JobStatus, JobType, DurationMs) by ItemId, JobInstanceId
| summarize Runs=count(), Failures=countif(JobStatus =~ 'Failed'),
    InProgress=countif(JobStatus =~ 'In progress'), P95ms=percentile(DurationMs, 95) by JobType
| order by Failures desc
```

**Extend the exercise:** use the Monitoring Item's schema explorer for one available row below. Select the table, run `TableName | getschema` with its actual name, then filter by source workspace, item and time using the discovered columns. Compare one known operation with the item's native history. Don't infer a missing workload from a missing table.

| Source in the catalog | Evidence to match |
|---|---|
| SQL Database; Deployment Plans; GraphQL API | CPU and used storage; deployment change time; API operations, errors and metrics |
| Copy Job, Dataflow Gen2, pipelines | Activity runs, refresh logs and execution status versus the parent job |
| Warehouse, SQL analytics endpoint, snapshots | Query execution and duration versus request history |
| Mirroring, semantic models, graph models | Replication progress, model operations and graph activity |
| Job events, Event Schema Sets, business events | Job transitions, schema operations and business-event errors |
| Activator, Eventhouse | Rule notifications; queries, commands, ingestion, data operations, metrics, throttling, sizing and scale-out |
| Eventstream, Maps, KQL Querysets, Real-Time Dashboards | Node health, errors and rates; map, query and dashboard operations |

**Pass:** explain one match or gap. Use a Queryset for investigation, a Real-Time Dashboard for an operational view and an approved Power BI report for trends. Compare a dashboard refresh with the same UTC slice in the Queryset; never publish raw monitoring logs to a wider audience.

<a id="workloads"></a>
## F4. Diagnose an existing workload (5-10 minutes per row)

Choose an item you can inspect. These are **guided** exercises, not additional deployments. Each starts with an observed symptom and ends with evidence to take to the owner. Native views do not require RTI unless noted.

| Workload | Investigation | Evidence or decision |
|---|---|---|
| Data Factory | In Monitor Hub open a pipeline run, compare parent duration with activity retries and queue time. Inspect Dataflow Gen2 refresh history and Copy Job progress, rows and errors separately. | Identify the slow activity or failed refresh, not just the parent failure. Compare with [workspace logs](https://learn.microsoft.com/fabric/data-factory/workspace-monitoring). |
| Apache Spark | Open a notebook or Spark Job Definition's recent run, follow application details into History Server and compare stages, task spread and executor metrics. Check Advisor and capacity wait. | A long-tail task suggests skew; delayed start before any task suggests admission pressure. Capture the stage and timing. |
| Warehouse | Compare Warehouse Monitor with Query Insights for the same request. With permission inspect current sessions, connections and requests via DMVs; compare with F2. | Separate an active blocker from a finished expensive scan. An empty DMV does not erase historical activity. |
| SQL Database in Fabric | Use Performance Dashboard to align CPU, storage and top queries. Compare a current DMV snapshot with Database Hub (preview) and authorized SQL audit events in OneLake. | Distinguish storage growth from a CPU-heavy request. An audit event is evidence of access, not performance. |
| Eventhouse (RTI) | Compare F1 query duration with ingestion failures, commands and resource use in the Eventhouse monitoring view. Check throttling, sizing and scale-out events. | Determine whether reads slowed despite continuing ingestion. |
| Eventstream (RTI) | In Live view compare source, processing node and destination rates. Inspect the first error and last delivery timestamp. | Distinguish no input from a delivery failure; verify independently with F1. |
| Mirroring | For database replication inspect per-table status, progress and logs. For Azure Monitor shortcuts use F5 instead of assuming a replication backlog. | Name the affected table and which freshness measure actually applies. |
| Power BI | Compare an existing report's usage metrics and viewer trends with semantic model refresh history, refresh summary and model operation logs. Check the redesigned usage view if available. | Separate low adoption from refresh failures; match an expensive refresh to F2. |
| Data Science and AI | Match an ML experiment run to its notebook. Compare model endpoint traffic, duration and failures. For a Data Agent or Operations Agent inspect health and invocation history where available. | Distinguish training failure, serving errors and an idle agent; use F6 for opt-in tracing. |

For an authorized Warehouse or SQL endpoint, run each statement separately where supported. The first is a live snapshot; the second is Warehouse history. Do not elevate permissions to complete a demo.

```sql
SELECT TOP (10) session_id, status, cpu_time, total_elapsed_time
FROM sys.dm_exec_requests
WHERE session_id <> @@SPID
ORDER BY total_elapsed_time DESC;
```

```sql
SELECT TOP (10) start_time, end_time, status, total_elapsed_time_ms, is_distributed
FROM queryinsights.exec_requests_history
WHERE start_time >= DATEADD(hour, -1, SYSUTCDATETIME())
ORDER BY start_time DESC;
```

<a id="mirrors"></a>
## F5. Compare the two mirrors with the stream (10 minutes)

**Public preview, if configured.** Follow [80](DEMO-SCENARIOS.md#s80) and the [mirror checklist](STAGE-FABRIC.md#azure-monitor-mirroring-preview). In the source Log Analytics workspace confirm new rows exist *after* onboarding. In Fabric inspect the selected tables on each mirrored item, then open its own KQL endpoint. Supply each endpoint separately:

```powershell
.\scripts\test-fabric-observability.ps1 -Check central `
  -QueryServiceUri (Read-Host 'Azure Monitor Demo Mirrored Logs query URI') `
  -DatabaseName (Read-Host 'Central mirror database')
.\scripts\test-fabric-observability.ps1 -Check requests `
  -QueryServiceUri (Read-Host 'Azure Monitor Demo Mirrored App Insights query URI') `
  -DatabaseName (Read-Host 'Application Insights mirror database')
```

1. Compare the **central** result with `AppServiceHTTPLogs` in Log Analytics and the generated central dashboard. Use the same UTC hour. On the **Application Insights** side compare weighted counts with the requests card. Restrict the comparison to common apps, routes and timestamps if the sources differ. HTTP server logs, sampled application requests and streaming envelopes are different populations.
2. Run the query below on the App Insights mirror. In Log Analytics replace the first line with `AppRequests`. For repeatable comparisons, substitute the same fixed `datetime(...)` boundaries in both queries. Check missing or negative receipt intervals before interpreting the percentile.

```kusto
external_table('AppRequests')
| where TimeGenerated between (ago(1h) .. now())
| extend DelayMs=datetime_diff('millisecond', _TimeReceived, TimeGenerated)
| summarize Latest=max(TimeGenerated), Missing=countif(isnull(DelayMs)),
    Negative=countif(DelayMs < 0), P95ReceiptMs=percentile(iff(DelayMs >= 0, DelayMs, long(null)), 95)
| extend EventAge=now()-Latest
```

3. Allow about 15 minutes for visibility and repeat. Receipt delay measures source intake, not mirror latency. To estimate visibility for a new event, record when each surface first shows it and the polling interval. Expect no historical backfill. If the mirror is running but empty, verify the source, allowlist, permissions and exact endpoint before investigating ingestion.
4. If available, open the same read-only OneLake shortcut in Spark or Power BI. Compare an hourly aggregate, not raw personal data. Azure retains control of Delta Parquet data and retention; queries consume Fabric CUs. Check Analytics, Basic and Auxiliary table eligibility and the approximate 500-table soft limit per item. Never expand the allowlist for this exercise. Azure access controls do not automatically carry over to Fabric.

**Pass:** choose streaming for live routing/transformation, or mirroring for querying selected existing logs without another ingestion pipeline. Name the latency measure and who governs access in each system.

<a id="integrations"></a>
## F6. Choose the direction of integration (10 minutes)

Do not assume a universal Fabric diagnostic setting exports everything to Azure Monitor. Use existing connections only. If none exists, sketch the source, destination, permission boundary and expected record instead of creating a connection.

| Route and RTI use | Guided task | Evidence and guardrail |
|---|---|---|
| Power BI to Log Analytics (no RTI) | In an eligible Premium workspace inspect the Azure connection and model settings. Compare a recent refresh with Analysis Services engine activity in the linked LAW. | Check timestamps and operation counts; confirm both workspace and Azure permissions. Do not assume the lab F2 has this configured. |
| Spark Diagnostic Emitter (optional RTI) | Inspect the environment's diagnostic destination. Match an application run to driver, executor, event and custom logs or metrics in Log Analytics, Event Hubs or Blob. | Identify which stream is missing. For Logs Ingestion API review the DCR mapping, DCE, custom table and service principal authorization with the owner; never paste credentials into notebooks. |
| Fabric Data Agents to Application Insights (preview, no RTI) | With an existing test agent, compare an approved synthetic question with an invocation trace. Match conversation ID, execution time, data-source use and available diagnostic events; include a Foundry caller if configured. | Check which tracing features are enabled. Leave prompt, response and query content capture off. Do not expose sensitive reasoning or conversation content. |
| Azure Monitor Logs to OneLake (optional RTI) | Compare the two endpoints in F5. | Query selected tables; don't treat a mirror as a new retention policy. |
| Azure diagnostics to Eventstream (RTI) | Compare an enabled resource log category and an exportable platform metric in F1. Inspect Azure diagnostic settings, Event Hubs and the Azure Diagnostics source in Real-Time hub. | Record which categories actually arrive. This lab persists them in Eventhouse; other designs can route elsewhere. |
| Azure Monitor Metrics mirroring (private preview in catalog) | **Design only** unless already enrolled. Identify an Azure resource metric, dimensions, aggregation and interval in Metrics Explorer. Compare with an existing preview view if available. | Not Fabric capacity export. Otherwise use supported diagnostic metric streaming or Metrics Explorer and document any dimension loss. |
| Direct DCR to Eventhouse (retired 1 September 2026 in catalog) | **Migration exercise only.** Trace Azure Monitor Agent through its Data Collection Rule (DCR). Replace a retired Fabric Eventhouse destination on a diagram with F1 for streams or F5 for existing logs. | Do not deploy the retired route. Neither the separate Spark-to-Log-Analytics DCR nor Azure Data Explorer is a Fabric Eventhouse destination. |

For a workspace with Power BI engine logging, run in **Log Analytics**, not the streaming database. Replace the zero GUID with the lab workspace ID to [scope the engine logs](https://learn.microsoft.com/azure/azure-monitor/reference/tables/powerbidatasetsworkspace). Compare the busiest five-minute bucket with refresh history; absent logging is not a successful refresh.

```kusto
PowerBIDatasetsWorkspace
| where TimeGenerated > ago(1h)
| where PowerBIWorkspaceId =~ '00000000-0000-0000-0000-000000000000'
| summarize Operations=count() by OperationName, bin(TimeGenerated, 5m)
| order by TimeGenerated desc
```

<a id="governance"></a>
## F7. Investigate an item change without tenant-wide exports (10 minutes)

**Admin-guided.** Use a sanitized extract if you lack access. Do not request tenant-wide privileges or create/delete an item to manufacture an event.

1. In the **Admin monitoring workspace** filter an existing adoption report to the lab's timeframe. Compare active users, feature usage and workspace activity with inventory. Identify one provisioned item with no recent use. Inventory is not evidence of activity.
2. In **OneLake catalog > Govern**, inspect the same item or domain's governance indicators. Note the owner responsible for an access review; do not share user details.
3. With the audit owner, locate a historical create, delete, access or administrative change in the activity log or Microsoft Purview audit. Match UTC, operation and item ID with a workspace event. Explain any retention or ingestion gap. For an existing Activity Events API export, check daily UTC boundaries, continuation handling, access and deletion policy before treating it as complete.

**Pass:** state separately what exists, what was used and what changed. Tenant inventory, execution diagnostics and the audit trail answer different questions.

<a id="alerts"></a>
## F8. Rehearse a proactive alert (15 minutes)

In **Real-Time hub**, inspect existing event sources or use their schema previews. Follow a timestamp and source identifier into an existing Eventstream and, if connected, Eventhouse. Use the following as dry runs; do not publish rules or trigger automation.

| Event family | Condition to rehearse | Check before notifying |
|---|---|---|
| Capacity Overview Events | Three consecutive high-utilization samples at the catalog's 30-second cadence | Match capacity ID and state-change events; gaps during suspension are not zero utilization. Compare F2 throttling. |
| Fabric Job Events | Created, running, then failed | Match the same job instance in F3. Suppress repeats and check for a later successful retry. |
| Workspace Item Events | Update or deletion preceding a failure | Match the item ID and audit record from F7 before attributing cause. |
| OneLake events | File or data change without downstream progress | Compare the affected path and time with the expected job schedule, not file contents. |
| Business Events | Reported process failure | Compare the event's correlation key with its operational counterpart. F1's seeded rows are **not** a live subscription. |

**Activator:** inspect a rule's object key, condition, evaluation window, cooldown, test recipient and action history. Replay a failure, duplicate and recovery on paper. Expect one incident, not two. For simple scheduled-job failure emails prefer native notifications without RTI. Review any Teams, flow or automated action with its owner; no remediation is needed here.

**Operations Agent:** follow the [existing agent checklist](STAGE-FABRIC.md#manual-monitoring-and-operations-agent-setup). For an approved read-only agent ask: *Which signal stopped first? Cite the UTC interval and counts. Distinguish suspension, an idle source and delivery failure. State what is unknown. Recommend checks only.* Compare its result with F1 and F2. For a failed pipeline use Monitor Hub and F3 only if the agent has access to those sources. Reject claims of customer harm from synthetic rows, unattributed anomalies or unsupported root causes.

**Pass:** record the first actionable event, false-positive guard, notification owner and evidence needed before a change.

<a id="accelerators"></a>
## F9. Evaluate accelerators against lab evidence (10 minutes per choice)

Open the [Fabric Jumpstart monitoring catalog](https://jumpstart.fabric.microsoft.com/catalog/?scenario=Monitoring) and [Microsoft Fabric Toolbox](https://github.com/microsoft/fabric-toolbox). Search for the names below. Review the architecture and prerequisites only; samples are not new managed services. For each candidate compare one output with your lab result, identify extra permissions, storage and refresh cost, then decide **reuse**, **adapt** or **skip**.

| Candidate | Comparison to perform | RTI |
|---|---|---|
| Capacity Events | Compare a real-time capacity chart with F2's timepoint and smoothing. | Yes |
| Activity Events | Compare a tenant event in Eventhouse with F7's audit record; check ingestion lag. | Yes |
| Fabric Inventory | Match one Admin API inventory entry to the workspace and item in F7. | Optional |
| Gateway Monitoring | For an existing on-premises gateway compare CPU, queue or availability with refresh delays; otherwise record the missing gateway prerequisite. | Yes |
| Workspace Item Events | Trace a lifecycle change from F8 to its dashboard entry. | Yes |
| Spark Monitoring and Optimization | Compare executor skew with F4's stage duration before recommending a tuning change. | Yes |
| Fabric Cost Analysis | Compare billed Azure Cost Management intervals with capacity uptime. Do not equate CU-seconds with invoice amounts. | Optional |
| Multivariate Anomaly Detection | Align ingestion rate, failures and capacity over the same bins. Check whether suspension creates false anomalies; four synthetic events are insufficient training data. | Yes |
| Getting Started with Data Agents | Compare an answer about synthetic order outcomes with F1's exact two pairs and F6 trace privacy settings. | Optional |
| Fabric Unified Admin Monitoring (FUAM) | Compare custom historical administration metrics with the built-in adoption report and document the additional tenant data stored. | Optional |
| Fabric Platform Monitoring | Map capacity, activity, inventory, gateway and item-event collectors to existing sources; flag duplicate ingestion. | Varies |
| Warehouse Query Capacity Correlation | Compare an overlapping SQL request and capacity timepoint with F2. Explain why concurrent work prevents attributing all consumption to one query. | Optional |

## Finish the lab

Give the next operator a short handoff: **UTC window, source, item alias, observed count, expected count, missing evidence, decision and owner**. For failures start with native history; for cross-item trends use workspace telemetry; for proactive response use RTI; for Azure correlation pick a route from F6. A disabled preview is a documented prerequisite, not a failed test.

Close live dashboards and query tabs. Remove only disposable artifacts you created, if any. Coordinate [suspension and cleanup](STAGE-FABRIC.md#suspend-and-resume) with the capacity owner. Closing a browser doesn't stop F2 billing; deleting Azure resources alone doesn't remove tenant artifacts.
