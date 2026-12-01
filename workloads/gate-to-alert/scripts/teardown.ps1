[CmdletBinding()]
param(
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab'
)

. (Join-Path $PSScriptRoot 'g2a-common.ps1')
Assert-G2aExecutionContext -ResourceGroup $ResourceGroup

$resourcesJson = Invoke-G2aAz -Arguments @(
    'resource', 'list', '--resource-group', $ResourceGroup, '--output', 'json')
$resources = @($resourcesJson | Out-String | ConvertFrom-Json)
Write-Output "Non-destructive teardown inventory: $($resources.Count) resources in $ResourceGroup."
Write-Output 'No Azure resources were deleted. Review and manually disable only through an approved process.'
