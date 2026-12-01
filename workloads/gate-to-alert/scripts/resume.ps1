[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab'
)

. (Join-Path $PSScriptRoot 'g2a-common.ps1')
Assert-G2aExecutionContext -ResourceGroup $ResourceGroup

if ($PSCmdlet.ShouldProcess('gate-sim in rg-g2a-lab', 'Restore one simulator replica and the nightly burst')) {
    $null = Set-G2aApp -Name 'gate-sim' `
        -EnvironmentVariables @('NIGHTLY_BURST=true') `
        -MinReplicas 1 -MaxReplicas 1 `
        -ResourceGroup $ResourceGroup
}
