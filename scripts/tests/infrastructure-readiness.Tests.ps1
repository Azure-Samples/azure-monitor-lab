$ErrorActionPreference = 'Stop'
$root = Join-Path ([IO.Path]::GetTempPath()) ('infra-ready-test-' + [guid]::NewGuid().ToString('N'))
$scripts = Join-Path $root 'scripts'
$null = New-Item -ItemType Directory -Path $scripts -Force
foreach ($name in @('start-the-lab.ps1', 'wait-aks-api.ps1')) {
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot "..\$name") -Destination $scripts
}
$fixture = @{
  Subscription = [guid]::NewGuid(); Tenant = [guid]::NewGuid()
  Mode = 'running'; Writes = [Collections.Generic.List[string]]::new()
  AccountSelections = [Collections.Generic.List[string]]::new()
  Polls = 0; Sleeps = 0; Clock = 0; ApiAttempts = 0; ApiMode = 'ready'
}
@{ expectedSubscriptionId = [guid]::NewGuid(); expectedTenantId = [guid]::NewGuid() } |
  ConvertTo-Json | Set-Content (Join-Path $root '.azure-target.json')
$parameters = @{ SubscriptionId = $fixture.Subscription; TenantId = $fixture.Tenant; ResourceGroup = 'test-rg'; Wait = $true; TimeoutMinutes = 1 }
$previousNativePreference = $PSNativeCommandUseErrorActionPreference

function Get-Date { [datetime]'2026-01-01Z' + [timespan]::FromSeconds(20 * $fixture.Clock++) }
function Start-Sleep { $fixture.Sleeps++ }
function az {
  $global:LASTEXITCODE = 0
  $command = $args[0..1] -join ' '
  if ($command -ne 'account show') {
    $index = [Array]::IndexOf($args, '--subscription')
    if ($index -lt 0 -or $args[$index + 1] -ne $fixture.Subscription.ToString()) { throw "Unpinned startup command: $command" }
  }
  switch ($command) {
    'account set' { $fixture.AccountSelections.Add($args[[Array]::IndexOf($args, '--subscription') + 1]); return }
    'account show' {
      return @{ id = $fixture.Subscription; tenantId = $(if ($fixture.Mode -eq 'wrong-tenant') { [guid]::NewGuid() } else { $fixture.Tenant }) } | ConvertTo-Json
    }
    'group exists' { return 'true' }
    'vm list' {
      if ($fixture.Mode -eq 'inventory-failure') { $global:LASTEXITCODE = 3; return '' }
      if ($fixture.Mode -eq 'empty') { return '[]' }
      return @(@{ name = 'vm-test'; power = $(if ($fixture.Mode -in @('stopped', 'start-failure')) { 'VM deallocated' } else { 'VM running' }) }) | ConvertTo-Json -AsArray
    }
    'vm get-instance-view' { return 'VM running' }
    'vmss list' { if ($fixture.Mode -eq 'empty') { return }; return 'vmss-test' }
    'vmss list-instances' {
      if (($args -join ' ') -match 'length') { return '0' }
      return @(@{ power = $(if ($fixture.Mode -eq 'stopped') { 'PowerState/deallocated' } else { 'PowerState/running' }) }) | ConvertTo-Json -AsArray
    }
    'aks list' {
      if ($fixture.Mode -eq 'empty') { return '[]' }
      return @(@{
        name = 'aks-test'; power = $(if ($fixture.Mode -in @('stopped', 'starting')) { 'Stopped' } else { 'Running' })
        prov = $(if ($fixture.Mode -eq 'failed') { 'Failed' } elseif ($fixture.Mode -eq 'starting') { 'Starting' } elseif ($fixture.Mode -in @('transition', 'timeout')) { 'Updating' } else { 'Succeeded' })
      }) | ConvertTo-Json -AsArray
    }
    'aks show' {
      if ($args -contains 'powerState.code') { return 'Running' }
      $fixture.Polls++
      if ($fixture.Mode -eq 'timeout' -or ($fixture.Mode -eq 'transition' -and $fixture.Polls -eq 1)) { return 'Updating' }
      return 'Succeeded'
    }
    'webapp list' {
      if ($fixture.Mode -eq 'empty') { return '[]' }
      return @(@{ name = 'app-test'; state = $(if ($fixture.Mode -eq 'stopped') { 'Stopped' } elseif ($fixture.Mode -eq 'quota') { 'QuotaExceeded' } else { 'Running' }) }) | ConvertTo-Json -AsArray
    }
    'webapp show' { return 'Running' }
    'resource list' {
      if ($fixture.Mode -eq 'empty') { return '[]' }
      return @(@{ name = 'fabtest'; id = "/subscriptions/$($fixture.Subscription)/resourceGroups/test-rg/providers/Microsoft.Fabric/capacities/fabtest"; sku = 'F2' }) | ConvertTo-Json -AsArray
    }
    'resource show' { if ($fixture.Mode -eq 'stopped' -and $fixture.Writes -notcontains 'rest --method') { return 'Paused' }; return 'Active' }
    { $_ -in @('vm start', 'vmss start', 'aks start', 'webapp start', 'rest --method') } {
      $fixture.Writes.Add($command)
      if ($fixture.Mode -eq 'start-failure') { $global:LASTEXITCODE = 7 }
      return
    }
    default { throw "Unexpected Azure command: $command" }
  }
}
function kubectl {
  if (($args -join ' ') -ne 'get --raw=/readyz --request-timeout=10s') { throw 'Readiness must perform only a bounded API read.' }
  $fixture.ApiAttempts++
  $global:LASTEXITCODE = 0
  if ($fixture.ApiMode -eq 'ready' -or ($fixture.ApiMode -eq 'transient' -and $fixture.ApiAttempts -eq 2)) { return 'ok' }
  $message = if ($fixture.ApiMode -eq 'denied') { 'Forbidden: access denied' } else { 'dial tcp: lookup aks-test.hcp.example: no such host' }
  & (Join-Path $PSHOME 'pwsh') -NoProfile -NonInteractive -Command "[Console]::Error.WriteLine('$message'); exit 1"
  $global:LASTEXITCODE = $LASTEXITCODE
}

try {
  foreach ($mode in @('running', 'stopped', 'transition', 'starting', 'empty', 'failed', 'quota', 'inventory-failure', 'start-failure', 'timeout', 'wrong-tenant')) {
    $fixture.Mode = $mode
    $fixture.Writes.Clear(); $fixture.Clock = 0; $fixture.Polls = 0; $fixture.Sleeps = 0
    $failure = ''
    try { & (Join-Path $scripts 'start-the-lab.ps1') @parameters | Out-Null } catch { $failure = $_.Exception.Message }
    $expectedFailure = switch ($mode) {
      failed { '*AKS*Failed*' }; quota { '*Web App*QuotaExceeded*' }; inventory-failure { '*Azure command*failed*' }
      start-failure { '*Azure command*failed*' }; timeout { '*Timeout*aks/aks-test=Running/Updating*' }; wrong-tenant { 'BLOCKED:*' }; default { '' }
    }
    if (($expectedFailure -and $failure -notlike $expectedFailure) -or (-not $expectedFailure -and $failure)) { throw "Unexpected $mode result: $failure" }
    $expectedWrites = if ($mode -eq 'stopped') { 'vm start,vmss start,aks start,webapp start,rest --method' } elseif ($mode -eq 'start-failure') { 'vm start' } else { '' }
    if (($fixture.Writes -join ',') -ne $expectedWrites) { throw "Unexpected startup writes for $mode." }
    if ($mode -eq 'transition' -and ($fixture.Polls -ne 2 -or $fixture.Sleeps -ne 1)) { throw 'Already-running but updating AKS must wait for successful provisioning without another start.' }
  }
  $fixture.Mode = 'running'
  $standaloneParameters = @{ ResourceGroup = 'test-rg'; Wait = $true; TimeoutMinutes = 1 }
  foreach ($useTargetFile in @($true, $false)) {
    if ($useTargetFile) {
      @{ expectedSubscriptionId = $fixture.Subscription; expectedTenantId = $fixture.Tenant } |
        ConvertTo-Json | Set-Content (Join-Path $root '.azure-target.json')
    } else {
      Remove-Item -LiteralPath (Join-Path $root '.azure-target.json') -Force
    }
    $fixture.Clock = 0; $fixture.Writes.Clear(); $fixture.AccountSelections.Clear()
    & (Join-Path $scripts 'start-the-lab.ps1') @standaloneParameters | Out-Null
    $expectedSelections = if ($useTargetFile) { 1 } else { 0 }
    if ($fixture.AccountSelections.Count -ne $expectedSelections -or $fixture.Writes.Count) { throw 'Standalone startup did not preserve target-file/current-account fallback without resource writes.' }
  }
  foreach ($id in @('SubscriptionId', 'TenantId')) {
    $incompleteParameters = $standaloneParameters.Clone()
    $incompleteParameters[$id] = $parameters[$id]
    $failure = ''
    try { & (Join-Path $scripts 'start-the-lab.ps1') @incompleteParameters | Out-Null } catch { $failure = $_.Exception.Message }
    if ($failure -ne 'Explicit lab startup requires both subscription and tenant IDs.') { throw "Standalone startup did not reject an unpaired $id`: $failure" }
  }
  Write-Output 'PASS: standalone startup preserves target-file/current-account fallback and rejects unpaired explicit IDs.'

  $fixture.Mode = 'stopped'
  $fixture.Clock = 0; $fixture.Writes.Clear()
  & (Join-Path $scripts 'start-the-lab.ps1') @parameters -SkipFabric | Out-Null
  if ($fixture.Writes -contains 'rest --method') { throw 'Explicit Fabric opt-out was ignored.' }
  $fixture.Clock = 0; $fixture.Writes.Clear()
  & (Join-Path $scripts 'start-the-lab.ps1') @parameters -WhatIf | Out-Null
  if ($fixture.Writes.Count) { throw 'WhatIf started resources.' }

  foreach ($nativePreference in @($false, $true)) {
    $PSNativeCommandUseErrorActionPreference = $nativePreference
    foreach ($apiMode in @('ready', 'transient', 'dns-failure', 'denied')) {
      $fixture.ApiMode = $apiMode; $fixture.ApiAttempts = 0; $fixture.Sleeps = 0
      $failure = ''
      try { & (Join-Path $scripts 'wait-aks-api.ps1') -AksName aks-test -MaxAttempts 3 | Out-Null } catch { $failure = $_.Exception.Message }
      $attempts = switch ($apiMode) { transient { 2 }; dns-failure { 3 }; default { 1 } }
      if ($fixture.ApiAttempts -ne $attempts -or $fixture.Sleeps -ne $attempts - 1) { throw "Incorrect API readiness retry bound for $apiMode." }
      if ($apiMode -eq 'dns-failure' -and ($failure -notlike '*No Kubernetes workloads were applied*' -or $failure -notlike '*no such host*')) { throw 'Persistent DNS failure lost its actionable diagnostic.' }
      if ($apiMode -eq 'denied' -and $failure -notlike '*Forbidden*') { throw 'Permanent API authorization failure was not surfaced immediately.' }
      if ($apiMode -in @('ready', 'transient') -and $failure) { throw "Ready API was rejected: $failure" }
      if ($PSNativeCommandUseErrorActionPreference -ne $nativePreference) { throw 'API readiness changed the caller native-command preference.' }
    }
  }
  Write-Output 'PASS: scoped startup, idempotency, transitions, failure/timeout gates, optional Fabric, WhatIf, and bounded AKS API readiness. No Azure calls.'
} finally {
  $PSNativeCommandUseErrorActionPreference = $previousNativePreference
  Remove-Item -LiteralPath $root -Recurse -Force
}
