function Initialize-FabricScenarioDashboard {
  param(
    [Parameter(Mandatory)] [string] $WorkspaceId,
    [Parameter(Mandatory)] [string] $QueryServiceUri,
    [Parameter(Mandatory)] [guid] $DatabaseId,
    [Parameter(Mandatory)] [string] $DatabaseName
  )

  $definition = New-FabricDashboardDefinition -WorkspaceId $WorkspaceId -QueryServiceUri $QueryServiceUri `
    -DatabaseId $DatabaseId -DatabaseName $DatabaseName -TableName Unused -IncludeSampleData:$false
  $definition.title = 'Fabric Observability Labs - SYNTHETIC'
  $definition.autoRefresh.enabled = $false
  $definition.pages = @()
  $definition.tiles = @()
  $source = $definition.dataSources[0]
  function Add-Exercise([string] $Name, [string] $Question, [string] $Query) {
    $pageId = [guid]::NewGuid().ToString()
    $definition.pages += @{ id = $pageId; name = $Name }
    $definition.tiles += @{
      id = [guid]::NewGuid().ToString(); pageId = $pageId; dataSourceId = $source.id
      title = "SYNTHETIC | $Question"; query = $Query
      layout = @{ x = 0; y = 0; width = 24; height = 12 }
      visualType = 'table'; visualOptions = @{}; usedParamVariables = @()
    }
  }

  Add-Exercise 'F1 - Stream and impact' 'Which checkout failed despite successful delivery?' @'
let deliveries = datatable(OrderKey:string, HubEvents:long, Delivered:long, HttpStatus:long)
    ['A', 1, 1, 503, 'B', 1, 1, 200, 'C', 1, 0, 200];
deliveries
| join kind=leftouter (datatable(OrderKey:string, Outcome:string, Amount:real)
    ['A', 'Failed', 49.0, 'B', 'Completed', 25.0]) on OrderKey
| project OrderKey, HubEvents, Delivered, HttpStatus, Outcome, Amount,
    Finding=case(Delivered < HubEvents, 'Delivery gap', HttpStatus >= 500, 'Application error', 'Delivered')
| order by OrderKey asc
'@
  Add-Exercise 'F2 - Capacity' 'Which operation dominates the throttled 30-second timepoint?' @'
datatable(Slot:string, Operation:string, Mode:string, CUSeconds:long, Throttled:bool)
    ['09:00:00', 'Dashboard', 'Interactive', 12, false,
     '09:00:30', 'Dashboard', 'Interactive', 15, true,
     '09:00:30', 'Warehouse scan', 'Background', 80, true]
| summarize Consumption=sum(CUSeconds), arg_max(CUSeconds, Operation, Mode) by Slot, Throttled
| project Slot, Throttled, Consumption, TopOperation=Operation, Mode, TopCUSeconds=CUSeconds
| order by Slot asc
'@
  Add-Exercise 'F3 - Workspace jobs' 'Which job is still failed after the retry?' @'
datatable(Job:string, Step:long, JobStatus:string, DurationMs:long)
    ['Copy', 1, 'Failed', 1200, 'Copy', 2, 'Completed', 1800,
     'Pipeline', 1, 'In progress', 0, 'Pipeline', 2, 'Failed', 9000]
| summarize Failures=countif(JobStatus == 'Failed'), arg_max(Step, JobStatus, DurationMs) by Job
| extend Investigate=JobStatus == 'Failed'
| order by Investigate desc
'@
  Add-Exercise 'F4 - Workloads' 'Which workload waited longest, and which spent time executing?' @'
datatable(Workload:string, QueueMs:long, RunMs:long, Inspect:string)
    ['Spark', 8500, 500, 'Admission and capacity', 'Warehouse', 100, 7000, 'Scans and query history',
     'SQL Database', 30, 900, 'Performance dashboard', 'Data Factory', 40, 1300, 'Activity retries',
     'Power BI', 70, 2000, 'Refresh history', 'Model endpoint', 20, 400, 'Inference logs']
| extend TotalMs=QueueMs + RunMs, QueuePct=round(100.0 * QueueMs / (QueueMs + RunMs), 1)
| order by TotalMs desc
'@
  Add-Exercise 'F5 - Mirror freshness' 'Does source receipt delay explain when a row became visible?' @'
datatable(SourceTable:string, GeneratedSec:long, ReceivedSec:long, FirstSeenSec:long)
    ['AppRequests', 0, 3, 120, 'AppServiceHTTPLogs', 10, 22, 130, 'Perf', 15, 12, 150]
| extend ReceiptSec=ReceivedSec - GeneratedSec, ObservedAgeSec=FirstSeenSec - GeneratedSec
| project SourceTable, ValidReceiptSec=iff(ReceiptSec >= 0, ReceiptSec, long(null)),
    ClockSkew=ReceiptSec < 0, ObservedAgeSec
'@
  Add-Exercise 'F6 - Integration routes' 'Which routes have missing records and where should you look?' @'
datatable(Source:string, Destination:string, Sent:long, Seen:long, Inspect:string)
    ['Spark', 'Log Analytics', 30, 0, 'Emitter and DCR mapping',
     'Power BI', 'Log Analytics', 10, 10, 'Workspace connection',
     'Data Agent', 'Application Insights', 5, 4, 'Tracing and sampling',
     'Azure diagnostics', 'Eventstream', 20, 20, 'Event Hubs delivery']
| extend Gap=Sent - Seen
| order by Gap desc
'@
  Add-Exercise 'F7 - Governance' 'Which inventory item changed permissions but had no recorded views?' @'
let inventory = datatable(Item:string, Views:long) ['Report A', 18, 'Report B', 0, 'Report C', 0];
inventory
| join kind=leftouter (datatable(Item:string, AuditEvent:string)
    ['Report A', 'Refresh', 'Report B', 'Access changed']) on Item
| project Item, Views, AuditEvent, Review=Views == 0 and AuditEvent == 'Access changed'
| order by Review desc
'@
  Add-Exercise 'F8 - Alert rehearsal' 'How many notifications remain after deduplication and recovery?' @'
datatable(Incident:string, Step:long, EventState:string)
    ['Job A', 1, 'Failed', 'Job A', 2, 'Failed', 'Job A', 3, 'Recovered',
     'Job B', 1, 'Failed', 'Job B', 2, 'Failed']
| summarize FailureEvents=countif(EventState == 'Failed'), arg_max(Step, EventState) by Incident
| project Incident, FailureEvents, Latest=EventState, WouldNotifyNow=iff(EventState == 'Failed', 1, 0)
'@
  Add-Exercise 'F9 - Accelerators' 'Which signal needs investigation rather than a suspension exception?' @'
datatable(Slot:string, CapacityState:string, Events:long, Errors:long, UtilizationPct:long)
    ['09:00', 'Active', 100, 1, 45, '09:05', 'Active', 20, 9, 98, '09:10', 'Suspended', 0, 0, 0]
| extend CompareWith=case(CapacityState == 'Suspended', 'Cost Analysis - check schedule',
    Events < 50 and Errors > 5 and UtilizationPct > 90, 'Multivariate Anomaly Detection - investigate',
    'Capacity Events - baseline')
| order by Slot asc
'@

  $path = "workspaces/$WorkspaceId/kqlDashboards"
  $dashboard = Ensure-FabricItem -CollectionPath $path -DisplayName $definition.title -CreateBody @{
    displayName = $definition.title
    description = 'F1-F9 practice only. Inline synthetic examples, not live service health. See docs/FABRIC-OBSERVABILITY.md.'
    definition = @{ parts = @(@{
      path = 'RealTimeDashboard.json'; payloadType = 'InlineBase64'
      payload = ConvertTo-InlineBase64 -Value ($definition | ConvertTo-Json -Depth 15)
    }) }
  }
  $saved = Get-FabricDefinitionContent -ItemPath "$path/$($dashboard.id)" -PartPath 'RealTimeDashboard.json'
  $repair = 'Existing edits were preserved. Rename the dashboard and rerun setup to create a fresh copy.'
  $binding = $saved.dataSources | Select-Object -First 1
  if (@($saved.dataSources).Count -ne 1 -or -not $binding.id -or $binding.database -ne $source.database -or
      $binding.workspace -ne $WorkspaceId -or $binding.clusterUri -ne $QueryServiceUri) {
    throw "Unexpected practice dashboard database binding. $repair"
  }
  foreach ($page in $definition.pages) {
    $match = @($saved.pages | Where-Object name -eq $page.name)
    $expected = $definition.tiles | Where-Object pageId -eq $page.id
    if ($match.Count -ne 1 -or -not $match[0].id) { throw "Missing or ambiguous page '$($page.name)'. $repair" }
    $tiles = @($saved.tiles | Where-Object { $_.pageId -eq $match[0].id -and $_.title -ceq $expected.title })
    if ($tiles.Count -ne 1 -or $tiles[0].dataSourceId -ne $binding.id -or
        $tiles[0].visualType -ne 'table' -or -not $tiles[0].query -or
        $tiles[0].query.Replace("`r`n", "`n").Trim() -cne $expected.query.Replace("`r`n", "`n").Trim()) {
      throw "Missing or changed exercise '$($page.name)'. $repair"
    }
    # Execute only repository queries, never arbitrary edits from a shared workspace.
    $result = Invoke-FabricKql -QueryServiceUri $QueryServiceUri -DatabaseName $DatabaseName -Query $expected.query
    $primary = @($result.Tables | Where-Object TableName -eq 'Table_0')
    if ($primary.Count -ne 1 -or $primary[0].Rows.Count -lt 1) { throw "No practice results for '$($page.name)'." }
  }
  return [pscustomobject]@{
    Feature = 'F1-F9 synthetic exercises'; Status = 'Verified'
    Detail = "https://app.fabric.microsoft.com/groups/$WorkspaceId/list > $($definition.title) - Nine synthetic queries returned rows. Not live workload verification."
  }
}
