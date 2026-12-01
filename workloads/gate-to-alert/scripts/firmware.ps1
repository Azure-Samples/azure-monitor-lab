[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateRange(0.0, 1.0)]
    [double] $Share = 0,
    [ValidateRange(0.0, 1.0)]
    [double] $LowBattery = 0.04,
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab'
)

. (Join-Path $PSScriptRoot 'g2a-common.ps1')
Assert-G2aExecutionContext -ResourceGroup $ResourceGroup

$firmwareShare = ConvertTo-G2aInvariantNumber -Value $Share
$lowBatteryShare = ConvertTo-G2aInvariantNumber -Value $LowBattery
if ($PSCmdlet.ShouldProcess('gate-sim in rg-g2a-lab', "Set firmware 3.8 share to $firmwareShare")) {
    $null = Set-G2aApp -Name 'gate-sim' `
        -EnvironmentVariables @(
            "FW38_SHARE=$firmwareShare",
            "LOW_BATTERY_SHARE=$lowBatteryShare",
            'DEPARTURE_WAVE=1'
        ) `
        -ResourceGroup $ResourceGroup
}
