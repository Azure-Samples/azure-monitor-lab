[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('1.15.0')]
    [string] $Release = '1.15.0',
    [ValidateRange(0.0, 1.0)]
    [double] $FirmwareShare = 0.35,
    [ValidateRange(0.0, 1.0)]
    [double] $LowBatteryShare = 0.04,
    [ValidateRange(1, 3)]
    [int] $Wave = 3,
    [ValidateRange(1, 25)]
    [int] $WaveMinutes = 25,
    [string] $ImageTag = $env:GITHUB_SHA,
    [string] $GitSha = $env:GITHUB_SHA,
    [string] $PullRequestUrl = $env:G2A_PR_URL,
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab'
)

. (Join-Path $PSScriptRoot 'g2a-common.ps1')
Assert-G2aExecutionContext -ResourceGroup $ResourceGroup

$start = [DateTimeOffset]::UtcNow
if ($PSCmdlet.ShouldProcess('G2A lab', 'Enable bounded 1.15.0 simulation and start firmware 3.8 departure wave')) {
    $centralTime = [TimeZoneInfo]::ConvertTimeBySystemTimeZoneId($start, 'America/Chicago')
    Write-Output "T+0 UTC: $($start.ToString('o')); depot time: $($centralTime.ToString('yyyy-MM-dd HH:mm:ss zzz'))."
    Write-Output 'Expected: anomaly alert T+3-6m; agent thread T+4-7m; SLO alert T+8-13m; rollback approval and recovery per live portal state.'
    & (Join-Path $PSScriptRoot 'release.ps1') `
        -Version $Release -ImageTag $ImageTag -GitSha $GitSha `
        -PullRequestUrl $PullRequestUrl -FastPath `
        -ResourceGroup $ResourceGroup `
        -WhatIf:$WhatIfPreference
    & (Join-Path $PSScriptRoot 'firmware.ps1') `
        -Share $FirmwareShare -LowBattery $LowBatteryShare `
        -ResourceGroup $ResourceGroup `
        -WhatIf:$WhatIfPreference
    & (Join-Path $PSScriptRoot 'wave.ps1') `
        -Multiplier $Wave -Minutes $WaveMinutes `
        -ResourceGroup $ResourceGroup `
        -WhatIf:$WhatIfPreference
}
