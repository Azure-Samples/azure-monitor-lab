$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$path = Join-Path $PSScriptRoot '..\infra\estate\expected.json'
$estate = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json
$rules = @($estate.rules)

if ($rules.Count -ne $estate.expectedCounts.total) {
    throw "Expected $($estate.expectedCounts.total) estate rules, found $($rules.Count)."
}

$names = @($rules | ForEach-Object { $_.name })
if (@($names | Select-Object -Unique).Count -ne $rules.Count) {
    throw 'Estate rule names must be unique.'
}

$reserved = @($rules | Where-Object { $_.name -match '^(slo-|anomaly-|health-)' })
if ($reserved.Count -gt 0) {
    throw "Estate rule names use reserved prefixes: $($reserved.name -join ', ')."
}

foreach ($outcome in $estate.expectedCounts.outcomes.PSObject.Properties) {
    $actual = @($rules | Where-Object { $_.outcome -ceq $outcome.Name }).Count
    if ($actual -ne $outcome.Value) {
        throw "Expected $($outcome.Value) '$($outcome.Name)' outcomes, found $actual."
    }
}

foreach ($category in $estate.expectedCounts.categories.PSObject.Properties) {
    $actual = @($rules | Where-Object { $_.category -ceq $category.Name }).Count
    if ($actual -ne $category.Value) {
        throw "Expected $($category.Value) '$($category.Name)' rules, found $actual."
    }
}

$allowedTypes = @('metric', 'log', 'activity')
if (@($rules | Where-Object { $_.type -notin $allowedTypes }).Count -gt 0) {
    throw 'Every estate rule must use a supported rule type.'
}

$allowedTargets = @('alert-engine', 'gate-sim', 'notifier', 'fleet-portal', 'postgres', 'storage')
if (@($rules | Where-Object { $_.type -ceq 'metric' -and $_.target -notin $allowedTargets }).Count -gt 0) {
    throw 'Metric rules must target an allowlisted G2A resource.'
}

$allowedMetrics = @(
    'UsageNanoCores', 'WorkingSetBytes', 'Requests', 'RestartCount',
    'active_connections', 'cpu_percent', 'storage_percent', 'memory_percent',
    'UsedCapacity', 'Transactions', 'Ingress', 'Egress', 'Availability'
)
if (@($rules | Where-Object { $_.type -ceq 'metric' -and $_.metricName -notin $allowedMetrics }).Count -gt 0) {
    throw 'Metric rules must use an explicitly verified, non-preview metric.'
}

Write-Output "Validated $($rules.Count) G2A estate rules."
