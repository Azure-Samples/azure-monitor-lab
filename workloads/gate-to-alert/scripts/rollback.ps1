[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string] $ImageTag,
    [Parameter(Mandatory)]
    [string] $GitSha,
    [string] $PullRequestUrl = $env:G2A_PR_URL,
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab'
)

. (Join-Path $PSScriptRoot 'g2a-common.ps1')
Assert-G2aExecutionContext -ResourceGroup $ResourceGroup

if ($PSCmdlet.ShouldProcess('alert-engine in rg-g2a-lab', 'Roll back to verified release 1.14.2')) {
    & (Join-Path $PSScriptRoot 'release.ps1') `
        -Version '1.14.2' -ImageTag $ImageTag -GitSha $GitSha `
        -PullRequestUrl $PullRequestUrl `
        -ResourceGroup $ResourceGroup `
        -WhatIf:$WhatIfPreference
    & (Join-Path $PSScriptRoot 'firmware.ps1') `
        -Share 0 -LowBattery 0.04 `
        -ResourceGroup $ResourceGroup `
        -WhatIf:$WhatIfPreference
}
