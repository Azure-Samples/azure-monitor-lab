function Resolve-LabAppInsightsName {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)] [string] $ResourceGroup,
    [string] $WebAppName = $env:LAB_WEB_APP_NAME,
    [string] $AppInsightsName,
    [AllowEmptyCollection()] [object[]] $Components
  )

  if ($WebAppName) {
    if ($WebAppName -cnotmatch '^app-[a-zA-Z0-9-]+$') { throw 'The Control Center Web App must use the lab app- naming convention.' }
    $expectedName = 'appi-' + $WebAppName.Substring(4)
    if ($AppInsightsName -and $AppInsightsName -cne $expectedName) { throw 'Application Insights does not match the configured Control Center Web App.' }
    $AppInsightsName = $expectedName
  }
  if (-not $PSBoundParameters.ContainsKey('Components')) {
    $json = az resource list --resource-group $ResourceGroup --resource-type Microsoft.Insights/components `
      --query '[].{name:name,tags:tags}' --output json
    if ($LASTEXITCODE -ne 0) { throw 'Could not discover the lab Application Insights target.' }
    $Components = @($json | ConvertFrom-Json)
  }
  $components = @($Components | Where-Object {
    $componentName = [string]$_.name
    $tags = $null
    if ($_ -is [System.Collections.IDictionary]) {
      if ($_.Contains('tags')) { $tags = $_['tags'] }
    } else {
      $tagsProperty = $_.PSObject.Properties['tags']
      if ($tagsProperty) { $tags = $tagsProperty.Value }
    }

    $componentTag = $null
    if ($tags -is [System.Collections.IDictionary]) {
      if ($tags.Contains('amlab-component')) { $componentTag = $tags['amlab-component'] }
    } elseif ($null -ne $tags) {
      $componentTagProperty = $tags.PSObject.Properties['amlab-component']
      if ($componentTagProperty) { $componentTag = $componentTagProperty.Value }
    }

    $componentTag -cne 'customer-web-app' -and $componentName -notlike '*-customer' -and
    $componentName -notmatch '^appi-cafe-[a-z0-9]{13}$'
  })
  if ($AppInsightsName) { $components = @($components | Where-Object name -CEQ $AppInsightsName) }
  if ($components.Count -ne 1) {
    throw "The Control Center Application Insights target was not uniquely resolved in '$ResourceGroup'. Specify -WebAppName or -AppInsightsName; customer telemetry is not an annotation target."
  }
  return [string]$components[0].name
}
