$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Assert-G2aExecutionContext {
    param(
        [ValidateSet('rg-g2a-lab')]
        [string] $ResourceGroup = 'rg-g2a-lab',
        [string] $SubscriptionId = $env:AZURE_SUBSCRIPTION_ID
    )

    if ($ResourceGroup -cne 'rg-g2a-lab') {
        throw 'G2A operations are restricted to rg-g2a-lab.'
    }
    if ($env:GITHUB_ACTIONS -cne 'true') {
        throw 'G2A write operations must run through the protected GitHub Actions workflow.'
    }
    if ($env:GITHUB_REF -cne 'refs/heads/master') {
        throw 'G2A Azure operations are permitted only from master.'
    }
    if (-not $SubscriptionId) {
        throw 'AZURE_SUBSCRIPTION_ID must be configured for G2A Azure operations.'
    }

    $activeSubscription = Invoke-G2aAz -Arguments @(
        'account', 'show', '--query', 'id', '--output', 'tsv')
    if ($SubscriptionId -and $activeSubscription -cne $SubscriptionId) {
        throw 'The active Azure subscription does not match AZURE_SUBSCRIPTION_ID.'
    }
}

function Invoke-G2aAz {
    param([Parameter(Mandatory)][string[]] $Arguments)

    $result = & az @Arguments --only-show-errors
    if ($LASTEXITCODE -ne 0) {
        throw "Azure CLI command failed: az $($Arguments -join ' ')"
    }
    return $result
}

function Get-G2aApp {
    param(
        [Parameter(Mandatory)]
        [ValidateSet('alert-engine', 'gate-sim', 'fleet-portal')]
        [string] $Name,
        [ValidateSet('rg-g2a-lab')]
        [string] $ResourceGroup = 'rg-g2a-lab'
    )

    if ($ResourceGroup -cne 'rg-g2a-lab') {
        throw 'Container App reads are restricted to rg-g2a-lab.'
    }

    $json = Invoke-G2aAz -Arguments @(
        'containerapp', 'show',
        '--name', $Name,
        '--resource-group', $ResourceGroup,
        '--output', 'json')
    $app = ($json | Out-String) | ConvertFrom-Json
    if ($app.name -cne $Name -or
        $app.properties.managedEnvironmentId -notmatch '/managedEnvironments/cae-g2a$') {
        throw "The requested app '$Name' is not the expected G2A app."
    }
    return $app
}

function Set-G2aApp {
    param(
        [Parameter(Mandatory)]
        [ValidateSet('alert-engine', 'gate-sim')]
        [string] $Name,
        [string[]] $EnvironmentVariables = @(),
        [string] $Image,
        [Nullable[int]] $MinReplicas,
        [Nullable[int]] $MaxReplicas,
        [ValidateSet('rg-g2a-lab')]
        [string] $ResourceGroup = 'rg-g2a-lab'
    )

    $app = Get-G2aApp -Name $Name -ResourceGroup $ResourceGroup
    $container = @($app.properties.template.containers) |
        Where-Object { $_.name -ceq $Name } |
        Select-Object -First 1
    if (-not $container) {
        throw "The expected container '$Name' was not found in the G2A app."
    }

    $arguments = @(
        'containerapp', 'update',
        '--name', $Name,
        '--resource-group', $ResourceGroup
    )
    if ($Image) {
        $arguments += @('--image', $Image)
    }
    if ($EnvironmentVariables.Count -gt 0) {
        $arguments += '--set-env-vars'
        $arguments += $EnvironmentVariables
    }
    if ($null -ne $MinReplicas) {
        $arguments += @('--min-replicas', $MinReplicas.ToString())
    }
    if ($null -ne $MaxReplicas) {
        $arguments += @('--max-replicas', $MaxReplicas.ToString())
    }

    $null = Invoke-G2aAz -Arguments $arguments
    return Get-G2aApp -Name $Name -ResourceGroup $ResourceGroup
}

function ConvertTo-G2aInvariantNumber {
    param([Parameter(Mandatory)][double] $Value)
    return $Value.ToString([Globalization.CultureInfo]::InvariantCulture)
}

function ConvertFrom-G2aLogAnalyticsResult {
    param([Parameter(Mandatory)][string] $Json)

    $result = ConvertFrom-Json -InputObject $Json -NoEnumerate
    if ($result -is [array] -and $result.Count -eq 1 -and $result[0].PSObject.Properties.Name -contains 'bins') {
        return $result[0]
    }

    $table = @($result.tables) |
        Where-Object { $_.name -ceq 'PrimaryResult' } |
        Select-Object -First 1
    if (-not $table) {
        throw 'Log Analytics returned no PrimaryResult table.'
    }

    $columns = @($table.columns | ForEach-Object { $_.name })
    $rows = @($table.rows)
    if ($rows.Count -ne 1 -or $columns.Count -ne @($rows[0]).Count) {
        throw 'Log Analytics returned an unexpected result shape.'
    }

    $record = [ordered]@{}
    for ($index = 0; $index -lt $columns.Count; $index++) {
        $record[$columns[$index]] = $rows[0][$index]
    }
    return [pscustomobject]$record
}

function Assert-G2aCommitSha {
    param([Parameter(Mandatory)][string] $Value)
    if ($Value -cnotmatch '^[0-9a-f]{40}$') {
        throw 'Image tags and Git SHAs must be a full lowercase 40-character commit SHA.'
    }
}
