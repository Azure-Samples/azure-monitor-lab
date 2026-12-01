$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$scriptRoot = Join-Path (Join-Path $PSScriptRoot '..') 'scripts'
$scriptRoot = (Resolve-Path -LiteralPath $scriptRoot).Path
$commonPath = Join-Path $scriptRoot 'g2a-common.ps1'
. $commonPath
$repoRoot = Split-Path (Split-Path (Split-Path $scriptRoot -Parent) -Parent) -Parent
if (-not (Test-Path -LiteralPath (Join-Path (Join-Path $repoRoot 'scripts') 'send-release-annotation.ps1'))) {
    throw 'The release script cannot resolve the shared annotation helper from the repository root.'
}

$scripts = Get-ChildItem -LiteralPath $scriptRoot -Filter '*.ps1' -File |
    Where-Object { $_.Name -ne 'g2a-common.ps1' }
foreach ($script in $scripts) {
    $tokens = $null
    $errors = $null
    [System.Management.Automation.Language.Parser]::ParseFile(
        $script.FullName,
        [ref]$tokens,
        [ref]$errors) | Out-Null
    if ($errors.Count -gt 0) {
        throw "PowerShell parse errors in $($script.Name): $($errors[0].Message)"
    }
    if (Select-String -LiteralPath $script.FullName -Pattern '\b(resource|group)\s+delete\b|Remove-AzResource|Remove-AzResourceGroup|Remove-AzContainerApp' -Quiet) {
        throw "Destructive Azure resource deletion found in $($script.Name)."
    }
}

$sampleQueryResult = '{"tables":[{"name":"PrimaryResult","columns":[{"name":"bins","type":"long"},{"name":"failingBins","type":"long"},{"name":"maxP95","type":"real"}],"rows":[[5,0,249.7]]}]}'
$parsedResult = ConvertFrom-G2aLogAnalyticsResult -Json $sampleQueryResult
if ($parsedResult.bins -ne 5 -or $parsedResult.failingBins -ne 0 -or $parsedResult.maxP95 -ne 249.7) {
    throw 'Log Analytics result parsing did not preserve the returned columns.'
}
$parsedArrayResult = ConvertFrom-G2aLogAnalyticsResult -Json '[{"bins":5,"failingBins":0,"maxP95":249.7}]'
if ($parsedArrayResult.bins -ne 5 -or $parsedArrayResult.failingBins -ne 0 -or $parsedArrayResult.maxP95 -ne 249.7) {
    throw 'Log Analytics result parsing did not preserve array-shaped output.'
}

$env:GITHUB_ACTIONS = 'false'
$env:GITHUB_REF = 'refs/heads/master'
try {
    Assert-G2aExecutionContext -ResourceGroup 'rg-g2a-lab' -SubscriptionId 'not-read'
    throw 'Expected a direct local invocation to be rejected.'
}
catch {
    if ($_.Exception.Message -notlike '*protected GitHub Actions workflow*') {
        throw
    }
}

Write-Output "Validated syntax and non-destructive scope guards for $($scripts.Count) G2A scripts."
