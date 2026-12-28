<#
.SYNOPSIS
  Run Microsoft Fabric setup from Azure Cloud Shell.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)] [string] $SubscriptionId,
  [Parameter(Mandatory)] [string] $ResourceGroup,
  [string] $NamePrefix = 'amlab',
  [string] $WorkspaceName,
  [bool] $EnableWorkspaceMonitoring = $true,
  [switch] $CollectWorkspaceDiagnostics,
  [bool] $EnableOperationsAgent = $true,
  [bool] $SeedSampleData = $true,
  [bool] $EnableMirroring = $true,
  [string] $MirrorConnectionId = '',
  [string[]] $MirrorScope = @(),
  [string[]] $MirrorTables = @('AzureActivity', 'ContainerLogV2', 'AppServiceHTTPLogs', 'Perf'),
  [string] $AppInsightsMirrorConnectionId = '',
  [string[]] $AppInsightsMirrorTables = @('AppRequests', 'AppDependencies', 'AppExceptions', 'AppTraces'),
  [ValidateRange(1, 900)] [int] $VerificationTimeoutSeconds = 180,
  [bool] $EnableAutoSuspend = $true,
  [ValidateRange(0, 23)] [int] $AutoSuspendHourUtc = 20,
  [ValidateRange(0, 59)] [int] $AutoSuspendMinuteUtc = 0,
  [ValidateRange(5, 120)] [int] $MaxOperationMinutes = 30,
  [switch] $SkipEventstreamConnection
)

$ErrorActionPreference = 'Stop'
$setupParameters = @{
  SubscriptionId = $SubscriptionId
  ResourceGroup = $ResourceGroup
  MaxOperationMinutes = $MaxOperationMinutes
}
if ($CollectWorkspaceDiagnostics) { $setupParameters.CollectWorkspaceDiagnostics = $true }
if ($SkipEventstreamConnection) {
  $setupParameters.SkipEventstreamConnection = $true
}
foreach ($parameter in @('NamePrefix', 'WorkspaceName', 'EnableWorkspaceMonitoring', 'EnableOperationsAgent', 'SeedSampleData', 'EnableMirroring', 'MirrorConnectionId', 'MirrorScope',
    'MirrorTables', 'AppInsightsMirrorConnectionId', 'AppInsightsMirrorTables', 'VerificationTimeoutSeconds', 'EnableAutoSuspend', 'AutoSuspendHourUtc', 'AutoSuspendMinuteUtc')) {
  if ($PSBoundParameters.ContainsKey($parameter)) { $setupParameters[$parameter] = $PSBoundParameters[$parameter] }
}

& (Join-Path $PSScriptRoot 'setup-fabric.ps1') @setupParameters