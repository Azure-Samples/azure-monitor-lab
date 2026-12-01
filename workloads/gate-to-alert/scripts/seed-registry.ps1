[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('rg-g2a-lab')]
    [string] $ResourceGroup = 'rg-g2a-lab',

    [string] $SubscriptionId,

    [ValidateRange(1, 1800)]
    [int] $TimeoutSeconds = 600
)

$ErrorActionPreference = 'Stop'

if ($ResourceGroup -cne 'rg-g2a-lab') {
    throw 'Registry seeding is restricted to rg-g2a-lab.'
}

$activeSubscription = az account show --query id --output tsv --only-show-errors
if ($LASTEXITCODE -ne 0) {
    throw 'Unable to read the active Azure subscription.'
}
if ($SubscriptionId -and $activeSubscription -cne $SubscriptionId) {
    throw 'The active Azure subscription does not match SubscriptionId.'
}

$job = az containerapp job show `
    --name registry-seed `
    --resource-group $ResourceGroup `
    --output json `
    --only-show-errors | ConvertFrom-Json
if ($LASTEXITCODE -ne 0 -or $job.name -cne 'registry-seed') {
    throw 'The expected registry-seed job was not found in rg-g2a-lab.'
}

if (-not $PSCmdlet.ShouldProcess('registry-seed in rg-g2a-lab', 'Start manual database seed job')) {
    return
}

$start = az containerapp job start `
    --name registry-seed `
    --resource-group $ResourceGroup `
    --output json `
    --only-show-errors | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) {
    throw 'Azure Container Apps did not start the registry seed job.'
}

$executionName = $start.name
if (-not $executionName) {
    throw 'The job start response did not contain an execution name.'
}

$deadline = [DateTimeOffset]::UtcNow.AddSeconds($TimeoutSeconds)
while ([DateTimeOffset]::UtcNow -lt $deadline) {
    $executions = az containerapp job execution list `
        --name registry-seed `
        --resource-group $ResourceGroup `
        --output json `
        --only-show-errors | ConvertFrom-Json
    if ($LASTEXITCODE -ne 0) {
        throw 'Unable to read registry seed job executions.'
    }

    $execution = @($executions) |
        Where-Object { $_.name -ceq $executionName -or $_.name.EndsWith("/$executionName", [StringComparison]::Ordinal) } |
        Select-Object -First 1
    if ($execution) {
        $status = $execution.properties.status
        if ($status -ceq 'Succeeded') {
            Write-Output 'Registry seed job succeeded.'
            return
        }
        if ($status -in @('Failed', 'Stopped', 'Degraded')) {
            throw "Registry seed job finished with status '$status'."
        }
    }
    Start-Sleep -Seconds 10
}

throw "Registry seed job '$executionName' did not complete within $TimeoutSeconds seconds."
