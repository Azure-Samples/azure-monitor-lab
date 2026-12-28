function Initialize-FabricInvestigation {
  param([string] $WorkspaceId, [hashtable] $Dashboard)

  $source = $Dashboard.dataSources[0]
  $tabs = @(foreach ($tile in $Dashboard.tiles) {
    @{ id=$tile.id; title=$tile.title; content=$tile.query; dataSourceId=$source.id }
  })
  $queryset = @{
    version='1.0.0'; tabs=$tabs
    dataSources=@(@{ id=$source.id; clusterUri=$source.clusterUri; databaseName=$source.name; type='AzureDataExplorer' })
  }
  $name = 'LabDemoInvestigation'
  $path = "workspaces/$WorkspaceId/kqlQuerysets"
  $item = Ensure-FabricItem -CollectionPath $path -DisplayName $name -CreateBody @{
    displayName=$name
    definition=@{ parts=@(@{
      path='RealTimeQueryset.json'; payloadType='InlineBase64'
      payload=ConvertTo-InlineBase64 -Value (@{queryset=$queryset} | ConvertTo-Json -Depth 10)
    }) }
  }
  $saved = (Get-FabricDefinitionContent -ItemPath "$path/$($item.id)" -PartPath 'RealTimeQueryset.json').queryset
  $binding = $saved.dataSources | Where-Object { $_.databaseName -eq $source.name -and $_.clusterUri -eq $source.clusterUri }
  foreach ($tab in $tabs) {
    if (-not $binding.id -or -not ($saved.tabs | Where-Object {
      $_.title -eq $tab.title -and $_.dataSourceId -eq $binding.id -and
      ($_.content -replace "`r",'') -ceq ($tab.content -replace "`r",'')
    })) {
      return [pscustomobject]@{ Feature=$name; Status='ActionRequired'; Detail="Missing or changed '$($tab.title)' tab. Existing edits preserved." }
    }
  }
  [pscustomobject]@{ Feature=$name; Status='Configured'; Detail="$($tabs.Count) investigation tabs bound to $($source.name)." }
}

function Start-FabricLabJob {
  param([string] $WorkspaceId, [guid] $ItemId, [string] $JobType)

  $path = "$fabricApi/workspaces/$WorkspaceId/items/$ItemId/jobs/instances"
  $null = Invoke-RestMethod -Method Post -Uri "${path}?jobType=$JobType" -Headers $script:fabricHeaders `
    -ContentType 'application/json' -Body '{}' -ResponseHeadersVariable jobHeaders -StatusCodeVariable jobStatus
  $location = [uri]($jobHeaders.Location | Select-Object -First 1)
  if ($jobStatus -ne 202 -or -not $location -or $location.AbsolutePath -notmatch '/jobs/instances/([a-f0-9-]{36})$') {
    throw "Cannot identify submitted $JobType job. Check Monitor before retrying."
  }
  $jobId = [guid]$Matches[1]
  for ($i = 0; $i -lt 18; $i++) {
    Start-Sleep -Seconds 5
    $job = Invoke-RestMethod -Method Get -Uri "$path/$jobId" -Headers $script:fabricHeaders
    if ($job.status -notin 'NotStarted','InProgress','Queued') { break }
  }
  return $job
}

function Initialize-FabricNativeLabs {
  param([Parameter(Mandatory)] [string] $WorkspaceId)

  $root = "workspaces/$WorkspaceId"
  foreach ($demo in 'Wait','Fail','Spark') {
    $name = "LabDemo$demo"
    try {
      $collection = "$root/dataPipelines"
      $jobType = 'Pipeline'
      if ($demo -eq 'Spark') {
        $lake = Ensure-FabricItem -CollectionPath "$root/lakehouses" -DisplayName 'LabDemoLakehouse' `
          -CreateBody @{ displayName = 'LabDemoLakehouse' }
        $collection = "$root/notebooks"
        $jobType = 'RunNotebook'
      }
      if (Get-CollectionItem -Path $collection -DisplayName $name) {
        [pscustomobject]@{ Feature=$name; Status='Skipped'; Detail='Existing item preserved. Check run history in Monitor; no job resubmitted.' }
        continue
      }
      if ($demo -eq 'Spark') {
        $content = @{
          nbformat=4; nbformat_minor=5
          metadata=@{
            language_info=@{ name='python' }
            kernelspec=@{ name='synapse_pyspark'; display_name='Synapse PySpark'; language='Python' }
            dependencies=@{ lakehouse=@{ default_lakehouse=$lake.id; default_lakehouse_name=$lake.displayName; default_lakehouse_workspace_id=$WorkspaceId } }
          }
          cells=@(@{
            id='lab-counts'; cell_type='code'; metadata=@{}; execution_count=$null; outputs=@()
            source=@("from pyspark.sql import functions as F`n",
              "orders = spark.range(100).withColumn('failed', F.col('id') % 10 == 0)`n",
              "orders.groupBy('failed').count().show()`n")
          })
        }
        $part = 'notebook-content.ipynb'
      } else {
        $properties = if ($demo -eq 'Wait') { @{ waitTimeInSeconds=5 } } else {
          @{ errorCode='LAB_DEMO_001'; message='LAB_DEMO_001: intentional training failure; no data modified.' }
        }
        $content = @{ properties=@{ activities=@(@{ name=$name; type=$demo; typeProperties=$properties }) } }
        $part = 'pipeline-content.json'
      }
      $definition = @{ parts=@(@{
        path=$part; payloadType='InlineBase64'
        payload=ConvertTo-InlineBase64 -Value ($content | ConvertTo-Json -Depth 15 -Compress)
      }) }
      if ($demo -eq 'Spark') { $definition.format='ipynb' }
      # Only execute a freshly created item, never a possibly edited workspace item.
      $item = New-FabricItem -Path $collection -Body @{ displayName=$name; definition=$definition }
      if (-not $item.id) { throw 'Creation returned no item ID. Check the workspace before running manually.' }
      $job = Start-FabricLabJob -WorkspaceId $WorkspaceId -ItemId $item.id -JobType $jobType
      $status = 'Verified'
      if ($job.status -in 'NotStarted','InProgress','Queued') { $status = 'Pending' }
      elseif ($demo -eq 'Fail') {
        if ($job.status -ne 'Failed' -or ($job.failureReason | ConvertTo-Json -Depth 8) -notmatch 'LAB_DEMO_001') {
          throw "Expected LAB_DEMO_001, received $($job.status): $($job.failureReason.message)"
        }
      } elseif ($job.status -ne 'Completed') {
        throw "Unexpected job state $($job.status): $($job.failureReason.message)"
      }
      [pscustomobject]@{ Feature=$name; Status=$status; Detail="Monitor > $name, run $($job.id): $($job.status). Only LabDemoFail should fail (LAB_DEMO_001)." }
    } catch {
      [pscustomobject]@{ Feature=$name; Status='Failed'; Detail=(Get-FabricErrorDetail -ErrorRecord $_) }
    }
  }
}
