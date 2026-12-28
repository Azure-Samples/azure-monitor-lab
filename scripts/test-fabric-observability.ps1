<#
.SYNOPSIS
  Run one read-only evidence check against an existing Fabric KQL database.
.DESCRIPTION
  Select the database for the chosen source, not necessarily the streaming
  database. Pending means no qualifying evidence, not a service failure.
  Authentication, schema, query and invalid result errors terminate the check.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)] [string] $QueryServiceUri,
  [Parameter(Mandatory)] [string] $DatabaseName,
  [Parameter(Mandatory)]
  [ValidateSet('stream', 'samples', 'jobs', 'central', 'requests')] [string] $Check,
  [guid] $WorkspaceId
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'fabric-observability.ps1')

$name = $Check.ToLowerInvariant()
$query = Get-Content -Raw (Join-Path $PSScriptRoot "fabric-queries/$name.kql")
if ($name -eq 'jobs') {
  if ($WorkspaceId -eq [guid]::Empty -or -not $WorkspaceId) {
    throw 'Specify -WorkspaceId for the monitored source workspace, not the central destination.'
  }
  $query = $query.Replace('00000000-0000-0000-0000-000000000000', $WorkspaceId.ToString())
} elseif ($PSBoundParameters.ContainsKey('WorkspaceId')) {
  throw '-WorkspaceId only applies to the jobs check.'
}

$response = Invoke-FabricKql -QueryServiceUri $QueryServiceUri -DatabaseName $DatabaseName -Query $query
$evidence = Get-FabricKqlScalar -Response $response -ColumnName Evidence
$attention = Get-FabricKqlScalar -Response $response -ColumnName Attention
foreach ($count in @($evidence, $attention)) {
  if ([string]$count -notmatch '^[0-9]+$') { throw "Invalid count returned by the $name check." }
}
$status = if ([long]$attention -gt 0) { 'ActionRequired' }
          elseif ([long]$evidence -gt 0) { 'Verified' }
          else { 'Pending' }
[pscustomobject]@{
  Check = $name
  Database = $DatabaseName
  Status = $status
  Evidence = [long]$evidence
  Attention = [long]$attention
}
