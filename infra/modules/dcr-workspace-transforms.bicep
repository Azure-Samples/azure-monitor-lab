// AppServicePlatformLogs supports workspace transformations; AzureActivity does not.
// Filter informational severity aliases without changing the retained row schema.

@description('Workspace-transform DCR name.')
param name string

@description('Region.')
param location string

@description('Central LAW resource ID (data path target).')
param centralLawId string

@description('Central LAW name (needed to set its default transformation DCR).')
param centralLawName string

@description('Central LAW daily ingestion cap, matching its initial deployment.')
param dailyQuotaGb int

@description('Central LAW replication setting, matching its initial deployment.')
param enableReplication bool

@description('Central LAW replication region, matching its initial deployment.')
param replicationLocation string

@description('Resource tags.')
param tags object = {}

// ---------------------------------------------------------------------------------
// Workspace Transformation DCR
// ---------------------------------------------------------------------------------
resource dcr 'Microsoft.Insights/dataCollectionRules@2023-03-11' = {
  name: name
  location: location
  tags: tags
  kind: 'WorkspaceTransforms'
  properties: {
    destinations: {
      logAnalytics: [
        {
          workspaceResourceId: centralLawId
          name: 'centralLaw'
        }
      ]
    }
    dataFlows: [
      {
        streams: [ 'Microsoft-Table-AppServicePlatformLogs' ]
        destinations: [ 'centralLaw' ]
        transformKql: 'source\n| where Level !in~ ("Informational", "Information", "Info")'
      }
    ]
  }
}

// ---------------------------------------------------------------------------------
// The workspace must exist before its DCR, and the DCR before this link.
// Reuse the complete workspace configuration: ARM PUT is not a property-level PATCH.
// ---------------------------------------------------------------------------------
module workspaceBinding './law.bicep' = {
  name: 'workspace-transform-binding'
  params: {
    name: centralLawName
    location: location
    dailyQuotaGb: dailyQuotaGb
    tags: tags
    enableReplication: enableReplication
    replicationLocation: replicationLocation
    defaultDataCollectionRuleResourceId: dcr.id
  }
}

output dcrId string   = dcr.id
output dcrName string = dcr.name
