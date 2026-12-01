[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string] $BaselineImageTag,
    [Parameter(Mandatory)]
    [string] $BaselineGitSha,
    [string] $PullRequestUrl = $env:G2A_PR_URL,
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab'
)

. (Join-Path $PSScriptRoot 'g2a-common.ps1')
Assert-G2aExecutionContext -ResourceGroup $ResourceGroup

if (-not $PSCmdlet.ShouldProcess('G2A lab', 'Restore baseline and verify five healthy minutes')) {
    return
}

& (Join-Path $PSScriptRoot 'rollback.ps1') `
    -ImageTag $BaselineImageTag -GitSha $BaselineGitSha `
    -PullRequestUrl $PullRequestUrl `
    -ResourceGroup $ResourceGroup `
    -WhatIf:$WhatIfPreference
$null = Set-G2aApp -Name 'gate-sim' `
    -EnvironmentVariables @('FW38_SHARE=0', 'LOW_BATTERY_SHARE=0.04', 'DEPARTURE_WAVE=1') `
    -ResourceGroup $ResourceGroup

$workspaceId = Invoke-G2aAz -Arguments @(
    'monitor', 'log-analytics', 'workspace', 'show',
    '--resource-group', $ResourceGroup,
    '--workspace-name', 'log-g2a',
    '--query', 'customerId',
    '--output', 'tsv')
Write-Output 'Waiting five minutes, then checking each one-minute SLI bin.'
Start-Sleep -Seconds 300

$query = @'
AppTraces
| where TimeGenerated > ago(5m)
| where AppRoleName == 'notifier' and Message has 'AlertDelivered'
| extend ms = todouble(Properties.GateToAlertMs)
| summarize p95 = percentile(ms, 95), alerts = count() by bin(TimeGenerated, 1m)
| summarize bins = count(), failingBins = countif(isnull(p95) or p95 >= 30000 or alerts == 0), maxP95 = max(p95)
'@
$resultJson = Invoke-G2aAz -Arguments @(
    'monitor', 'log-analytics', 'query',
    '--workspace', $workspaceId,
    '--analytics-query', $query,
    '--output', 'json')
$record = ConvertFrom-G2aLogAnalyticsResult -Json ($resultJson | Out-String)
if (-not $record -or [int]$record.bins -lt 5 -or [int]$record.failingBins -gt 0) {
    throw 'Reset did not produce five consecutive one-minute SLI bins below 30 seconds.'
}
Write-Output "Baseline restored: five healthy one-minute bins; maximum p95 $($record.maxP95) ms."
Write-Output 'READY'
