[CmdletBinding()]
param(
  [Parameter(Mandatory)] [string] $AksName,
  [ValidateRange(1, 60)] [int] $MaxAttempts = 30
)

$ErrorActionPreference = 'Stop'
Write-Host "`n==> Waiting for AKS '$AksName' API readiness" -ForegroundColor Cyan
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
  $previousNativeErrorPreference = $PSNativeCommandUseErrorActionPreference
  try {
    $PSNativeCommandUseErrorActionPreference = $false
    $result = kubectl get --raw=/readyz --request-timeout=10s 2>&1 | Out-String
    $exitCode = $LASTEXITCODE
  } finally {
    $PSNativeCommandUseErrorActionPreference = $previousNativeErrorPreference
  }
  if ($exitCode -eq 0 -and $result.Trim() -eq 'ok') {
    Write-Host "    AKS API readiness verified." -ForegroundColor Green
    return
  }
  if ($exitCode -eq 0 -or $result -notmatch 'no such host|temporary failure in name resolution|connection refused|timed out|timeout|context deadline exceeded|ServiceUnavailable|Service Unavailable|InternalError|Internal Server Error|TooManyRequests|TLS handshake timeout|EOF') {
    throw "AKS '$AksName' API readiness failed. Check kubeconfig, access and networking before retrying. Details: $($result.Trim())"
  }
  if ($attempt -lt $MaxAttempts) {
    Write-Host "    API not ready (check $attempt/$MaxAttempts): $($result.Trim())" -ForegroundColor DarkGray
    Start-Sleep -Seconds 10
  }
}
throw "AKS '$AksName' API was not ready after $MaxAttempts checks. No Kubernetes workloads were applied. Check the cluster operation, API hostname DNS and Cloud Shell/private-network connectivity. Last error: $($result.Trim())"
