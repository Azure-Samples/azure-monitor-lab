[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateRange(1, 3)]
    [int] $Multiplier = 3,
    [ValidateRange(1, 25)]
    [int] $Minutes = 25,
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab'
)

. (Join-Path $PSScriptRoot 'g2a-common.ps1')
Assert-G2aExecutionContext -ResourceGroup $ResourceGroup

if ($PSCmdlet.ShouldProcess('gate-sim in rg-g2a-lab', "Run departure wave $Multiplier for $Minutes minutes")) {
    $null = Set-G2aApp -Name 'gate-sim' `
        -EnvironmentVariables @("DEPARTURE_WAVE=$Multiplier") `
        -ResourceGroup $ResourceGroup
    try {
        Start-Sleep -Seconds ($Minutes * 60)
    }
    finally {
        $null = Set-G2aApp -Name 'gate-sim' `
            -EnvironmentVariables @('DEPARTURE_WAVE=1') `
            -ResourceGroup $ResourceGroup
    }
}
