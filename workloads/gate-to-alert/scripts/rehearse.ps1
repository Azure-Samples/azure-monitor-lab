[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string] $SimulationImageTag,
    [Parameter(Mandatory)]
    [string] $SimulationGitSha,
    [Parameter(Mandatory)]
    [string] $BaselineImageTag,
    [Parameter(Mandatory)]
    [string] $BaselineGitSha,
    [string] $PullRequestUrl = $env:G2A_PR_URL,
    [string] $AgentThreadUrl,
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab'
)

. (Join-Path $PSScriptRoot 'g2a-common.ps1')
Assert-G2aExecutionContext -ResourceGroup $ResourceGroup

if ($PSCmdlet.ShouldProcess('G2A lab', 'Run the bounded scenario and restore baseline')) {
    Write-Output 'Verify the live Azure SRE Agent thread and record event timings while the scenario runs.'
    & (Join-Path $PSScriptRoot 'inject.ps1') `
        -ImageTag $SimulationImageTag -GitSha $SimulationGitSha `
        -PullRequestUrl $PullRequestUrl `
        -ResourceGroup $ResourceGroup `
        -WhatIf:$WhatIfPreference
    if ($AgentThreadUrl) {
        $threadUri = $null
        if (-not [Uri]::TryCreate($AgentThreadUrl, [UriKind]::Absolute, [ref]$threadUri) -or
            -not $AgentThreadUrl.StartsWith('https://', [StringComparison]::OrdinalIgnoreCase)) {
            throw 'AgentThreadUrl must be an HTTPS URL.'
        }
        Write-Output "Agent thread: $AgentThreadUrl"
    }
    else {
        Write-Warning 'Manual – verify in portal: copy the live Azure SRE Agent thread link before reset.'
    }
    for ($run = 1; $run -le 3; $run++) {
        Write-Output "Reset verification $run of 3."
        & (Join-Path $PSScriptRoot 'reset.ps1') `
            -BaselineImageTag $BaselineImageTag -BaselineGitSha $BaselineGitSha `
            -PullRequestUrl $PullRequestUrl `
            -ResourceGroup $ResourceGroup `
            -WhatIf:$WhatIfPreference
    }
}
