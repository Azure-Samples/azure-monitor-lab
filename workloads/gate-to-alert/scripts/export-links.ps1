[CmdletBinding()]
param(
    [string] $OutputPath = 'lab-links.json',
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab'
)

. (Join-Path $PSScriptRoot 'g2a-common.ps1')
Assert-G2aExecutionContext -ResourceGroup $ResourceGroup

$accountJson = Invoke-G2aAz -Arguments @('account', 'show', '--output', 'json')
$account = ($accountJson | Out-String) | ConvertFrom-Json
$groupJson = Invoke-G2aAz -Arguments @(
    'group', 'show', '--name', $ResourceGroup, '--output', 'json')
$group = ($groupJson | Out-String) | ConvertFrom-Json
$portalGroupUrl = "https://portal.azure.com/#@/$($group.id)/overview"
$fleetPortal = Get-G2aApp -Name 'fleet-portal' -ResourceGroup $ResourceGroup
$alertEngine = Get-G2aApp -Name 'alert-engine' -ResourceGroup $ResourceGroup
$workspaceId = Invoke-G2aAz -Arguments @(
    'monitor', 'log-analytics', 'workspace', 'show',
    '--resource-group', $ResourceGroup,
    '--workspace-name', 'log-g2a',
    '--query', 'id',
    '--output', 'tsv')
$appInsightsId = Invoke-G2aAz -Arguments @(
    'resource', 'show',
    '--resource-group', $ResourceGroup,
    '--name', 'appi-g2a',
    '--resource-type', 'Microsoft.Insights/components',
    '--query', 'id',
    '--output', 'tsv')
$fleetFqdn = $fleetPortal.properties.configuration.ingress.fqdn
if (-not $fleetFqdn) {
    throw 'Fleet Portal has no external ingress hostname.'
}
if (-not $env:GITHUB_REPOSITORY -or -not $env:GITHUB_SERVER_URL) {
    throw 'The GitHub repository context is required to populate repoUrl.'
}
$repoUrl = "$($env:GITHUB_SERVER_URL.TrimEnd('/'))/$env:GITHUB_REPOSITORY"
$agentPortal = 'https://sre.azure.com/'
$links = [ordered]@{
    tenantId = $account.tenantId
    subscriptionId = $account.id
    resourceGroup = 'rg-g2a-lab'
    region = 'southcentralus'
    alertEngineApp = 'alert-engine'
    appInsights = 'appi-g2a'
    workspace = 'log-g2a'
    anomalyAlert = 'anomaly-registry-connections'
    sloAlert = 'slo-gate-to-alert-p95'
    fleetPortalUrl = "https://$fleetFqdn"
    healthModelUrl = $portalGroupUrl
    alertsUrl = $portalGroupUrl
    appInsightsUrl = "https://portal.azure.com/#@/$appInsightsId/overview"
    alertEngineUrl = "https://portal.azure.com/#@/$($alertEngine.id)/overview"
    sreAgentUrl = $agentPortal
    agentConsumptionUrl = $agentPortal
    estateTaskUrl = $agentPortal
    teamsChannelUrl = 'https://teams.microsoft.com/'
    repoUrl = $repoUrl
}

foreach ($key in $links.Keys) {
    if ([string]::IsNullOrWhiteSpace([string]$links[$key])) {
        throw "The link field '$key' could not be populated."
    }
}

$resolvedOutputPath = if ([IO.Path]::IsPathRooted($OutputPath)) {
    $OutputPath
} else {
    Join-Path (Get-Location) $OutputPath
}
$links | ConvertTo-Json -Depth 4 | Set-Content -Path $resolvedOutputPath -Encoding utf8
Write-Output "Wrote all $($links.Count) link fields to $resolvedOutputPath."
Write-Output (($links | ConvertTo-Json -Depth 4))
