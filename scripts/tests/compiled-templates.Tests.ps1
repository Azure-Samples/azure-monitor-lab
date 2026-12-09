[CmdletBinding()]
param([string] $BicepExecutable)

$ErrorActionPreference = 'Stop'
$source = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
# Bicep preserves newlines in multiline literals and hashes their exact payload.
# Match .gitattributes before compiling, rather than hiding drift in the outputs.
$embeddedSources = @(
  Get-ChildItem -LiteralPath (Join-Path $source 'infra') -Recurse -File |
    Where-Object { $_.Extension -in @('.bicep', '.kql') -or $_.Name -like '*workbook.json' }
)
foreach ($file in $embeddedSources) {
  if ([IO.File]::ReadAllText($file.FullName).Contains("`r")) {
    throw "Infrastructure compile input '$($file.FullName)' must use LF line endings per .gitattributes. Normalize it and regenerate affected ARM templates; CRLF changes embedded strings and template hashes."
  }
}
Write-Output 'PASS: infrastructure compile inputs use canonical LF line endings.'
$appInsightsWorkbookFiles = @(
  Join-Path $source 'infra/modules/appinsights-investigation-workbook.json'
  Join-Path $source 'infra/modules/appinsights-usage-workbook.json'
)
$appInsightsQueryFiles = @(
  $appInsightsWorkbookFiles
  Get-ChildItem -LiteralPath (Join-Path $source 'infra/modules/appinsights-kql') -Filter '*.kql' | Select-Object -ExpandProperty FullName
)
foreach ($queryFile in $appInsightsQueryFiles) {
  $queryText = Get-Content -LiteralPath $queryFile -Raw
  if ($queryText -match 'duration\s*/\s*1ms' -or $queryText -match 'duration\s*=\s*0ms') {
    throw "Application Insights resource queries expose duration as numeric milliseconds; '$queryFile' must not mix it with timespan literals."
  }
}
Write-Output 'PASS: Application Insights queries keep duration arithmetic in numeric milliseconds.'
if (@(Get-ChildItem -LiteralPath (Join-Path $source 'infra/modules/appinsights-kql') -Filter '*.kql').Count -ne 10) {
  throw 'The Application Insights query pack must contain seven agent-investigation queries and three customer-usage queries.'
}
$appInsightsWorkbookFiles | ForEach-Object { $null = Get-Content -LiteralPath $_ -Raw | ConvertFrom-Json }
$mainTemplate = Get-Content -LiteralPath (Join-Path $source 'infra/main.json') -Raw | ConvertFrom-Json
$fabricStage = Get-Content -LiteralPath (Join-Path $source 'infra/stages/60-fabric.json') -Raw | ConvertFrom-Json
$advancedStage = Get-Content -LiteralPath (Join-Path $source 'infra/stages/40-optional-advanced.json') -Raw | ConvertFrom-Json
$sreStage = Get-Content -LiteralPath (Join-Path $source 'infra/stages/60-sre-agent.json') -Raw | ConvertFrom-Json
$foundationTemplate = Get-Content -LiteralPath (Join-Path $source 'infra/stages/00-foundation.json') -Raw | ConvertFrom-Json
foreach ($template in @($mainTemplate, $foundationTemplate)) {
  $workspaceTransforms = @($template.resources | Where-Object name -eq 'workspace-transforms')
  $dcr = @($workspaceTransforms.properties.template.resources | Where-Object type -eq 'Microsoft.Insights/dataCollectionRules')
  $flows = @($dcr.properties.dataFlows)
  if ($workspaceTransforms.Count -ne 1 -or $dcr.Count -ne 1 -or $dcr.kind -cne 'WorkspaceTransforms' -or
      $flows.Count -ne 1 -or @($flows[0].streams).Count -ne 1 -or
      $flows[0].streams[0] -cne 'Microsoft-Table-AppServicePlatformLogs' -or
      $flows[0].transformKql -cne "source`n| where Level !in~ (`"Informational`", `"Information`", `"Info`")") {
    throw 'One-shot and staged workspace DCRs must drop only informational App Service platform logs, case-insensitively, without changing retained columns or other tables.'
  }
  $binding = @($workspaceTransforms.properties.template.resources | Where-Object name -eq 'workspace-transform-binding')
  $initialWorkspace = @($template.resources | Where-Object name -eq 'law-central')
  $boundWorkspace = @($binding.properties.template.resources | Where-Object type -eq 'Microsoft.OperationalInsights/workspaces')
  $initialLaw = @($initialWorkspace.properties.template.resources | Where-Object type -eq 'Microsoft.OperationalInsights/workspaces')
  $dcrIdExpression = "[resourceId('Microsoft.Insights/dataCollectionRules', parameters('name'))]"
  if ($binding.Count -ne 1 -or $boundWorkspace.Count -ne 1 -or
      $binding.properties.parameters.defaultDataCollectionRuleResourceId.value -cne $dcrIdExpression -or
      $binding.dependsOn -cnotcontains $dcrIdExpression -or
      $workspaceTransforms.dependsOn -cnotcontains "[resourceId('Microsoft.Resources/deployments', 'law-central')]" -or
      $boundWorkspace.properties -cnotmatch "'defaultDataCollectionRuleResourceId', parameters\('defaultDataCollectionRuleResourceId'\)" -or
      $boundWorkspace.properties -cne $initialLaw.properties -or
      @($workspaceTransforms.properties.template.resources | Where-Object type -eq 'Microsoft.Insights/dataCollectionRuleAssociations').Count -ne 0) {
    throw 'Workspace transformations must set the workspace default DCR after workspace/DCR creation, not create an ineffective microsoft-default association or replace workspace settings.'
  }
  foreach ($setting in @('location', 'dailyQuotaGb', 'tags', 'enableReplication', 'replicationLocation')) {
    if ($workspaceTransforms.properties.parameters.$setting.value -cne $initialWorkspace.properties.parameters.$setting.value -or
        $binding.properties.parameters.$setting.value -cne "[parameters('$setting')]") {
      throw "Workspace transformation binding must preserve the initial workspace setting: $setting."
    }
  }
  if ($binding.properties.parameters.name.value -cne "[parameters('centralLawName')]" -or
      $workspaceTransforms.properties.parameters.centralLawName.value -cne "[reference(resourceId('Microsoft.Resources/deployments', 'law-central'), '2025-04-01').outputs.name.value]") {
    throw 'Workspace transformation binding must update the original central workspace, not a second workspace.'
  }
  $savedQueries = @($template.resources | Where-Object name -eq 'saved-queries')
  foreach ($queryName in @('cost-transformation-effect', 'cost-transformation-sample')) {
    $query = @($savedQueries.properties.template.variables.queries | Where-Object name -eq $queryName)
    if ($query.Count -ne 1 -or $query[0].query -cnotmatch '(?m)^AppServicePlatformLogs$' -or
        $query[0].query -match '(?m)^\| where Level' -or
        $query[0].query -match 'FilteredBy|FilteredAt|AzureActivity') {
      throw "Saved query $queryName must inspect platform logs without hiding informational rows or relying on nonexistent enrichment columns."
    }
    if ($queryName -eq 'cost-transformation-effect' -and
        ($query[0].query -notmatch 'Inconclusive: no platform logs' -or
         $query[0].query -notmatch 'compare with an unfiltered baseline')) {
      throw 'The platform-log check must not treat an empty table or absent informational rows as proof of filtering.'
    }
  }
}
Write-Output 'PASS: one-shot/staged workspace transforms bind the default DCR without changing workspace settings, filter only informational platform logs, and require source evidence.'
$sreRbacName = "[format('sre-agent-subscription-rbac-{0}', uniqueString(resourceGroup().id, resourceGroup().location))]"
foreach ($template in @($mainTemplate, $sreStage)) {
  $sreRbac = @($template.resources | Where-Object { $_.name -eq $sreRbacName })
  if ($sreRbac.Count -ne 1 -or
      $sreRbac[0].subscriptionId -ne '[subscription().subscriptionId]' -or
      $sreRbac[0].location -ne '[resourceGroup().location]') {
    throw 'One-shot and staged SRE subscription RBAC deployments must use the same resource-group- and location-specific name.'
  }
}
Write-Output 'PASS: SRE subscription RBAC deployment names are unique per lab group and location.'
if ($mainTemplate.variables.suffix -cne '[uniqueString(resourceGroup().id)]' -or
    $fabricStage.variables.suffix -cne $mainTemplate.variables.suffix -or
    $advancedStage.variables.suffix -cne $mainTemplate.variables.suffix -or
    $fabricStage.variables.fabricCapacityName -cne $mainTemplate.variables.fabricCapacityName -or
    $advancedStage.resources.Where({ $_.name -eq 'health-model' }).properties.parameters.fabricCapacityId -cne
      "[if(parameters('enableFabric'), createObject('value', resourceId('Microsoft.Fabric/capacities', toLower(format('fab{0}{1}', parameters('namePrefix'), take(variables('suffix'), 8))))), createObject('value', ''))]") {
  throw 'Fabric deployment and Stage E monitoring must use the same resource-group-only suffix and capacity name as the one-shot deployment.'
}
Write-Output 'PASS: standalone/staged Fabric capacity naming matches one-shot deployment and Stage E monitoring.'
& (Join-Path $source 'infra/tests/health-model-demo.Tests.ps1')
foreach ($moduleName in @('sre-agent', 'lab-console-platform')) {
  $module = @($mainTemplate.resources | Where-Object name -eq $moduleName)
  $slotAssignments = @($module.properties.template.resources | Where-Object {
    $_.type -eq 'Microsoft.Authorization/roleAssignments' -and $_.properties.roleDefinitionId -match 'slot-rollback|slot-scenario-role'
  })
  $expectedSlotScope = if ($moduleName -eq 'sre-agent') {
    "[resourceId('Microsoft.Web/sites', last(split(parameters('slotWebAppId'), '/')))]"
  } else {
    "[resourceId('Microsoft.Web/sites', parameters('customerWebAppName'))]"
  }
  if ($module.Count -ne 1 -or $slotAssignments.Count -ne 1 -or
      $slotAssignments[0].scope -cne $expectedSlotScope -or
      $slotAssignments[0].condition -notmatch 'enableSlotFailureScenario') {
    throw "The compiled $moduleName slot role assignment must be conditional and scoped to the customer Web App, never the resource group."
  }
}
Write-Output 'PASS: compiled customer slot role assignments retain their Web App scope.'
$platform = @($mainTemplate.resources | Where-Object name -eq 'lab-console-platform')[0].properties.template
$faultRoles = @($platform.resources | Where-Object { $_.type -eq 'Microsoft.Authorization/roleDefinitions' -and $_.properties.roleName -match 'Customer Fault Settings' })
$faultAssignments = @($platform.resources | Where-Object { $_.type -eq 'Microsoft.Authorization/roleAssignments' -and $_.properties.roleDefinitionId -match 'customer-fault-role' })
$expectedFaultScopes = @(
  "[resourceId('Microsoft.Web/sites', parameters('customerWebAppName'))]"
  "[resourceId('Microsoft.Web/sites', parameters('customerWorkerName'))]"
)
if ($faultRoles.Count -ne 1 -or $faultAssignments.Count -ne 2 -or
    (Compare-Object $expectedFaultScopes @($faultAssignments.scope)) -or
    @($faultAssignments | Where-Object { $_.condition -notmatch 'customerWorkerName' }).Count -ne 0 -or
    @($faultRoles[0].properties.permissions.actions | Where-Object { $_ -notmatch '^Microsoft.Web/sites/(slots/)?(config/(list/action|write)|restart/action)$' }).Count -ne 0) {
  throw 'Customer fault permissions must be conditional and scoped only to the exact customer app and worker, not the resource group or Control Center.'
}
Write-Output 'PASS: customer fault setting/restart permissions are restricted to two conditional component scopes.'
$consoleModule = @($mainTemplate.resources | Where-Object name -eq 'lab-console-platform')
$consoleSlotAssignment = @($consoleModule.properties.template.resources | Where-Object {
  $_.type -eq 'Microsoft.Authorization/roleAssignments' -and $_.properties.roleDefinitionId -match 'slot-scenario-role'
})[0]
if ($consoleSlotAssignment.name -notmatch 'customer-webapp-scope') {
  throw 'The customer slot assignment must use a new scope-migration seed instead of reusing the legacy resource-group assignment name.'
}
if ($mainTemplate.variables.appInsightsName -ne "[format('appi-{0}-{1}', parameters('namePrefix'), take(variables('suffix'), 5))]") {
  throw 'Application Insights must use the generated five-character deployment suffix.'
}
$appInsightsObservability = @($mainTemplate.resources | Where-Object name -eq 'appinsights-observability')
if ($appInsightsObservability.Count -ne 1) { throw 'The main template must deploy the Application Insights investigation query pack and workbook.' }
$appInsightsWorkbooks = @($appInsightsObservability[0].properties.template.resources | Where-Object type -eq 'Microsoft.Insights/workbooks')
if ($appInsightsWorkbooks.Count -ne 2) { throw 'The main template must deploy both the agent-investigation and customer-usage workbooks.' }
$agentTaskAvailability = @($mainTemplate.resources | Where-Object name -eq 'agent-task-availability-test')
if ($agentTaskAvailability.Count -ne 1 -or $agentTaskAvailability[0].properties.parameters.testUrl.value -notmatch '/api/agent-task-availability') {
  throw 'The main template must deploy the task-level agent availability test.'
}
$alertsModule = @($mainTemplate.resources | Where-Object name -eq 'alerts')
$agentAlerts = @($alertsModule[0].properties.template.resources | Where-Object name -in @('alert-agent-task-failures', 'alert-agent-efficiency-regression'))
if ($alertsModule.Count -ne 1 -or $agentAlerts.Count -ne 2) { throw 'The main template must contain task correctness and efficiency alerts.' }
Write-Output 'PASS: suffixed Application Insights, investigation and usage content, task availability, and agent alerts are compiled.'
$aksRestartAlert = @($alertsModule[0].properties.template.resources | Where-Object name -eq 'alert-aks-pod-restart-spike')
$restartQuery = $aksRestartAlert[0].properties.criteria.allOf[0].query
if ($aksRestartAlert.Count -ne 1 -or
    $restartQuery -notmatch 'Baseline = min\(toint\(ContainerRestartCount\)\), Latest = max\(toint\(ContainerRestartCount\)\)' -or
    $restartQuery -notmatch 'by _ResourceId, Namespace, PodUid, Name, ContainerName' -or
    $restartQuery -notmatch 'Latest - iff\(Created >= windowStart, 0, Baseline\)' -or
    $restartQuery -notmatch 'where Restarts > 5' -or
    $restartQuery -match 'sum\(toint\(ContainerRestartCount\)\)') {
  throw 'The AKS restart alert must count per-container increases, including new pods, instead of summing repeated cumulative inventory readings.'
}
Write-Output 'PASS: the AKS restart alert counts restart increases and isolates pod/container identities.'
$vmModules = @($mainTemplate.resources | Where-Object name -in @('vm-linux', 'vm-windows'))
if ($vmModules.Count -ne 2) { throw 'The main template must contain both demo VM modules.' }
foreach ($vmModule in $vmModules) {
  $shutdown = @($vmModule.properties.template.resources | Where-Object type -eq 'Microsoft.DevTestLab/schedules')
  if ($shutdown.Count -ne 1 -or $shutdown[0].properties.status -ne 'Enabled' -or $shutdown[0].properties.taskType -ne 'ComputeVmShutdownTask' -or
      $shutdown[0].properties.dailyRecurrence.time -ne '2300' -or $shutdown[0].properties.timeZoneId -ne 'Romance Standard Time' -or
      $shutdown[0].properties.notificationSettings.status -ne 'Disabled') {
    throw "The $($vmModule.name) module must automatically shut down its VM at 23:00 CET/CEST."
  }
}
Write-Output 'PASS: both demo VMs use DST-aware 23:00 automatic shutdown schedules.'
$alertProcessingModule = @($mainTemplate.resources | Where-Object name -eq 'alert-processing-rules')
$nightlyVmRule = @($alertProcessingModule[0].properties.template.resources | Where-Object {
  $_.type -eq 'Microsoft.AlertsManagement/actionRules' -and
  @($_.properties.conditions | Where-Object { $_.field -eq 'TargetResourceType' -and $_.values -contains 'Microsoft.Compute/virtualMachines' }).Count -eq 1
})
if ($alertProcessingModule.Count -ne 1 -or $nightlyVmRule.Count -ne 1) { throw 'The main template must contain one VM shutdown alert processing rule.' }
$nightlyVmProperties = $nightlyVmRule[0].properties
$vmTypeCondition = @($nightlyVmProperties.conditions | Where-Object { $_.field -eq 'TargetResourceType' -and $_.operator -eq 'Equals' -and $_.values -contains 'Microsoft.Compute/virtualMachines' })
$dailyWindow = @($nightlyVmProperties.schedule.recurrences | Where-Object { $_.recurrenceType -eq 'Daily' -and $_.startTime -eq '23:00:00' -and $_.endTime -eq '07:00:00' })
if ($nightlyVmProperties.schedule.timeZone -ne 'Romance Standard Time' -or $vmTypeCondition.Count -ne 1 -or $dailyWindow.Count -ne 1 -or
    @($nightlyVmProperties.actions | Where-Object actionType -eq 'RemoveAllActionGroups').Count -ne 1) {
  throw 'The nightly rule must suppress only VM alert actions from 23:00 through 07:00 CET/CEST.'
}
Write-Output 'PASS: VM alert actions are suppressed only during the DST-aware 23:00-07:00 shutdown window.'
$cpuModule = @($mainTemplate.resources | Where-Object name -eq 'vm-cpu-dynamic-alert')
$cpuAlerts = @($cpuModule.properties.template.resources | Where-Object name -eq 'alert-vm-cpu-dynamic')
if ($cpuAlerts.Count -ne 1 -or $cpuAlerts[0].type -ne 'Microsoft.Insights/metricAlerts') { throw 'The main template must contain exactly one dynamic VM CPU metric alert.' }
$cpuAlert = $cpuAlerts[0].properties
if ($cpuAlert.evaluationFrequency -ne 'PT5M' -or $cpuAlert.windowSize -ne 'PT15M') { throw 'The dynamic VM CPU alert must check every 5 minutes with a 15-minute lookback.' }
$cpuCriteria = @($cpuAlert.criteria.allOf)
if ($cpuCriteria.Count -ne 1) { throw 'The dynamic VM CPU alert must have exactly one metric condition.' }
$cpuCriterion = $cpuCriteria[0]
if ($cpuCriterion.criterionType -ne 'DynamicThresholdCriterion' -or $cpuCriterion.metricNamespace -ne 'Microsoft.Compute/virtualMachines' -or $cpuCriterion.metricName -ne 'Percentage CPU' -or
    $cpuCriterion.operator -ne 'GreaterThan' -or $cpuCriterion.timeAggregation -ne 'Average' -or $cpuCriterion.alertSensitivity -ne 'Medium') {
  throw 'The dynamic VM CPU alert must detect above-baseline average Percentage CPU with medium sensitivity.'
}
if ($cpuCriterion.failingPeriods.numberOfEvaluationPeriods -ne 1 -or $cpuCriterion.failingPeriods.minFailingPeriodsToAlert -ne 1) { throw 'The dynamic VM CPU alert must require one violation out of one aggregated point.' }
if ($cpuCriterion.PSObject.Properties.Name -contains 'ignoreDataBefore') { throw 'The dynamic VM CPU alert must not discard its metric history by default.' }
Write-Output 'PASS: dynamic VM CPU alert defaults use a 5-minute check, 15-minute lookback, and one upper-threshold violation.'
if (-not $BicepExecutable) {
  $binary = if ($IsWindows) { 'bicep.exe' } else { 'bicep' }
  $BicepExecutable = Join-Path $HOME ".azure/bin/$binary"
}
$version = & $BicepExecutable --version
if ($LASTEXITCODE -ne 0 -or $version -notmatch '^Bicep CLI version 0\.49\.2\b') { throw 'Compile templates with Bicep 0.49.2 to match the checked-in artifacts, including native resource retries.' }
$temporary = Join-Path $source ('.artifacts\amlab-template-check-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $temporary
try {
  foreach ($relative in @('infra/main', 'infra/customer-application', 'infra/stages/00-foundation', 'infra/stages/10-workloads', 'infra/stages/20-alerting', 'infra/stages/40-optional-advanced', 'infra/stages/41-sentinel-content', 'infra/stages/50-ai', 'infra/stages/60-sre-agent', 'infra/stages/60-fabric', 'infra/stages/70-observability-agent', 'infra/stages/80-health-model-demo', 'infra/modules/lab-console-platform', 'infra/modules/lab-console-job', 'infra/modules/lab-console-fabric-access', 'infra/modules/fabric-auto-suspend')) {
    $compiled = Join-Path $temporary ([IO.Path]::GetFileName($relative) + '.json')
    $messages = @(& $BicepExecutable build (Join-Path $source "$relative.bicep") --outfile $compiled 2>&1)
    if ($LASTEXITCODE -ne 0) { $messages; throw "Bicep compilation failed: $relative" }
    $actual = Get-Content -LiteralPath $compiled -Raw | ConvertFrom-Json -AsHashtable | ConvertTo-Json -Depth 100 -Compress
    $expected = Get-Content -LiteralPath (Join-Path $source "$relative.json") -Raw | ConvertFrom-Json -AsHashtable | ConvertTo-Json -Depth 100 -Compress
    if ($actual -cne $expected) { throw "$relative.json differs from its Bicep source. Regenerate it before publishing." }
    Write-Output "PASS: $relative.json matches its Bicep source."
  }
  foreach ($relative in @('infra/healthmodel-lab/main', 'infra/healthmodel-tutorial/workload', 'infra/healthmodel-tutorial/model')) {
    $compiled = Join-Path $temporary (($relative -replace '/', '-') + '.json')
    $messages = @(& $BicepExecutable build (Join-Path $source "$relative.bicep") --outfile $compiled 2>&1)
    if ($LASTEXITCODE -ne 0) { $messages; throw "Standalone health-model Bicep compilation failed: $relative" }
    $null = Get-Content -LiteralPath $compiled -Raw | ConvertFrom-Json
    Write-Output "PASS: $relative.bicep compiles with the pinned Bicep version."
  }
  foreach ($relative in @('infra/main.json', 'infra/stages/10-workloads.json')) {
    $template = Get-Content -LiteralPath (Join-Path $source $relative) -Raw | ConvertFrom-Json
    $aksModule = @($template.resources | Where-Object name -eq 'aks')
    $aks = @($aksModule.properties.template.resources | Where-Object type -eq 'Microsoft.ContainerService/managedClusters')
    if ($aks.Count -ne 1 -or $aks[0].apiVersion -cne '2024-05-01' -or
        $aks[0].properties.networkProfile.networkPlugin -cne 'azure' -or
        $aks[0].properties.networkProfile.networkPolicy -cne 'azure' -or
        $aks[0].properties.networkProfile.PSObject.Properties['networkPluginMode'] -or
        $aks[0].properties.networkProfile.PSObject.Properties['networkDataplane'] -or
        $aks[0].properties.PSObject.Properties['nodeProvisioningProfile']) {
      throw "$relative must preserve the existing AKS networking and stop-compatible node provisioning."
    }
  }
  Write-Output 'PASS: one-shot and staged AKS preserve the existing upgrade and shutdown behavior.'
} finally { Remove-Item -LiteralPath $temporary -Recurse -Force }
