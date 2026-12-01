[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab'
)

. (Join-Path $PSScriptRoot 'g2a-common.ps1')
Assert-G2aExecutionContext -ResourceGroup $ResourceGroup

if ($PSCmdlet.ShouldProcess('gate-sim in rg-g2a-lab', 'Scale the simulator to zero and disable the nightly burst')) {
    $null = Set-G2aApp -Name 'gate-sim' `
        -EnvironmentVariables @('NIGHTLY_BURST=false') `
        -MinReplicas 0 -MaxReplicas 1 `
        -ResourceGroup $ResourceGroup
    Write-Warning 'Pausing interrupts telemetry and any learned 24-hour anomaly baseline.'
}
