[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('1.14.2', '1.15.0')]
    [string] $Version = '1.15.0',
    [string] $ImageTag = $env:GITHUB_SHA,
    [string] $GitSha = $env:GITHUB_SHA,
    [string] $PullRequestUrl = $env:G2A_PR_URL,
    [switch] $FastPath,
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab'
)

. (Join-Path $PSScriptRoot 'g2a-common.ps1')
Assert-G2aExecutionContext -ResourceGroup $ResourceGroup
Assert-G2aCommitSha -Value $ImageTag
Assert-G2aCommitSha -Value $GitSha
if ($ImageTag -cne $GitSha) {
    throw 'The image tag must match the source Git SHA.'
}
if ($Version -ceq '1.14.2' -and $FastPath) {
    throw 'The bounded simulation can only be enabled for release 1.15.0.'
}
if (-not $env:GITHUB_REPOSITORY -or -not $env:GITHUB_SERVER_URL -or -not $PullRequestUrl) {
    throw 'The GitHub repository context is required for a release annotation.'
}
$expectedPullRequestPrefix = "$($env:GITHUB_SERVER_URL.TrimEnd('/'))/$env:GITHUB_REPOSITORY/pull/"
if (-not $PullRequestUrl.StartsWith($expectedPullRequestPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'PullRequestUrl must reference a pull request in this repository.'
}

$fastPathValue = if ($FastPath) { 'true' } else { 'false' }
$app = Get-G2aApp -Name 'alert-engine' -ResourceGroup $ResourceGroup
$registryHost = ([string]$app.properties.template.containers[0].image).Split('/')[0]
if (-not $registryHost.EndsWith('.azurecr.io', [StringComparison]::OrdinalIgnoreCase)) {
    throw 'The current alert-engine image is not hosted in the expected G2A registry.'
}
$registryName = $registryHost.Split('.')[0]
$null = Invoke-G2aAz -Arguments @(
    'acr', 'show',
    '--name', $registryName,
    '--resource-group', $ResourceGroup,
    '--query', 'id',
    '--output', 'tsv')
$tagJson = Invoke-G2aAz -Arguments @(
    'acr', 'repository', 'show-tags',
    '--name', $registryName,
    '--repository', 'alert-engine',
    '--output', 'json')
$availableTags = @((($tagJson | Out-String) | ConvertFrom-Json))
if ($ImageTag -cnotin $availableTags) {
    throw 'The requested alert-engine image tag is not present in the G2A registry.'
}
$image = "$registryHost/alert-engine:$ImageTag"
$description = "Deploy alert-engine $Version from $GitSha"

if ($PSCmdlet.ShouldProcess('alert-engine in rg-g2a-lab', $description)) {
    $null = Set-G2aApp -Name 'alert-engine' `
        -Image $image `
        -EnvironmentVariables @(
            "APP_VERSION=$Version",
            "GIT_SHA=$GitSha",
            "Features__ReadingFastPath=$fastPathValue"
        ) `
        -ResourceGroup $ResourceGroup

    $repoRoot = Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
    $annotationScript = Join-Path (Join-Path $repoRoot 'scripts') 'send-release-annotation.ps1'
    & $annotationScript `
        -ResourceGroup $ResourceGroup `
        -AppInsightsName 'appi-g2a' `
        -WebAppName '' `
        -Name "alert-engine $Version $GitSha $PullRequestUrl" `
        -Category 'Deployment'
}
