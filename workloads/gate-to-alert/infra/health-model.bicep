targetScope = 'resourceGroup'

// The existing root and its alerts are intentionally not managed by this template.
@description('Supported health model region; the workload remains in southcentralus.')
param location string = 'centralus'

var suffix = uniqueString(subscription().id, resourceGroup().id)
var readerRole = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'acdd72a7-3385-48ef-bd42-f606fba81ae7')
var monitoringReaderRole = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '43d0d8ad-25c7-4714-9337-8ba259a9fe05')

resource workspace 'Microsoft.OperationalInsights/workspaces@2025-02-01' existing = {
  name: 'log-g2a'
}
resource eventHub 'Microsoft.EventHub/namespaces@2024-01-01' existing = {
  name: 'evhns-g2a-${suffix}'
}
resource engine 'Microsoft.App/containerApps@2024-03-01' existing = {
  name: 'alert-engine'
}
resource notifier 'Microsoft.App/containerApps@2024-03-01' existing = {
  name: 'notifier'
}
resource postgres 'Microsoft.DBforPostgreSQL/flexibleServers@2024-08-01' existing = {
  name: 'psql-g2a-${suffix}'
}
resource model 'Microsoft.CloudHealth/healthmodels@2026-11-01' = {
  name: 'hm-g2a-gate-to-alert'
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  tags: {
    workload: 'gate-to-alert'
    managedBy: 'bicep'
  }
  properties: {}
}

resource workspaceReader 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: workspace
  name: guid(workspace.id, model.id, monitoringReaderRole)
  properties: {
    principalId: model.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: monitoringReaderRole
  }
}
resource eventHubReader 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: eventHub
  name: guid(eventHub.id, model.id, readerRole)
  properties: {
    principalId: model.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: readerRole
  }
}
resource engineReader 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: engine
  name: guid(engine.id, model.id, readerRole)
  properties: {
    principalId: model.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: readerRole
  }
}
resource notifierReader 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: notifier
  name: guid(notifier.id, model.id, readerRole)
  properties: {
    principalId: model.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: readerRole
  }
}
resource postgresReader 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: postgres
  name: guid(postgres.id, model.id, readerRole)
  properties: {
    principalId: model.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: readerRole
  }
}

resource auth 'Microsoft.CloudHealth/healthmodels/authenticationsettings@2026-11-01' = {
  parent: model
  name: 'monitoring-identity'
  properties: {
    authenticationKind: 'ManagedIdentity'
    displayName: 'Monitoring identity'
    managedIdentityName: 'SystemAssigned'
  }
}

resource path 'Microsoft.CloudHealth/healthmodels/entities@2026-11-01' = {
  parent: model
  name: 'gate-to-alert-path'
  properties: {
    displayName: 'Gate-to-alert path'
    signalGroups: {
      dependencies: {
        aggregationType: 'WorstOf'
        ignoreUnknown: false
      }
      azureLogAnalytics: {
        authenticationSetting: auth.name
        logAnalyticsWorkspaceResourceId: workspace.id
        signals: [
          {
            name: 'gate-to-alert-p95'
            displayName: 'Gate-to-alert p95'
            signalKind: 'LogAnalyticsQuery'
            dataUnit: 'MilliSeconds'
            refreshInterval: 'PT5M'
            timeGrain: 'PT10M'
            valueColumnName: 'p95'
            queryText: '''
AppTraces
| where TimeGenerated > ago(10m)
| where AppRoleName == 'notifier' and Message has 'AlertDelivered'
| summarize p95 = percentile(todouble(Properties.GateToAlertMs), 95)
| where isnotnull(p95)
'''
            evaluationRules: {
              degradedRule: {
                operator: 'GreaterThan'
                threshold: 90000
              }
              unhealthyRule: {
                operator: 'GreaterThan'
                threshold: 120000
              }
            }
          }
        ]
      }
    }
  }
  dependsOn: [workspaceReader]
}

resource eventHubEntity 'Microsoft.CloudHealth/healthmodels/entities@2026-11-01' = {
  parent: model
  name: 'event-hubs'
  properties: {
    displayName: 'Event Hubs'
    signalGroups: {
      azureResource: {
        authenticationSetting: auth.name
        azureResourceId: eventHub.id
        resourceHealth: {
          enabled: 'Enabled'
        }
      }
    }
  }
  dependsOn: [eventHubReader]
}

resource engineEntity 'Microsoft.CloudHealth/healthmodels/entities@2026-11-01' = {
  parent: model
  name: 'alert-engine'
  properties: {
    displayName: 'Alert engine'
    signalGroups: {
      dependencies: {
        aggregationType: 'WorstOf'
        ignoreUnknown: false
      }
      azureResource: {
        authenticationSetting: auth.name
        azureResourceId: engine.id
        resourceHealth: {
          enabled: 'Disabled'
        }
      }
    }
  }
  dependsOn: [engineReader]
}

resource poolEntity 'Microsoft.CloudHealth/healthmodels/entities@2026-11-01' = {
  parent: model
  name: 'connection-pool'
  properties: {
    displayName: 'Connection pool anomaly'
    impact: 'Limited'
    signalGroups: {
      azureLogAnalytics: {
        authenticationSetting: auth.name
        logAnalyticsWorkspaceResourceId: workspace.id
        signals: [
          {
            name: 'pool-anomaly'
            displayName: 'Instances with connection anomalies'
            signalKind: 'LogAnalyticsQuery'
            dataUnit: 'Count'
            refreshInterval: 'PT5M'
            timeGrain: 'P1D'
            valueColumnName: 'instances'
            queryText: '''
let pool = materialize(AppMetrics
| where TimeGenerated > ago(24h)
| where AppRoleName == 'alert-engine' and Name == 'db.client.connection.count'
| where tostring(Properties['db.client.connection.pool.name']) == 'alert-engine'
| where tostring(Properties['db.client.connection.state']) == 'used');
let fresh = toscalar(pool | where TimeGenerated > ago(6m) | count);
pool
| make-series used = max(Max) default = 0 on TimeGenerated from ago(24h) to now() step 1m by AppRoleInstance
| extend (flag, score, baseline) = series_decompose_anomalies(used, 3.0, -1, 'linefit')
| mv-expand TimeGenerated to typeof(datetime), used to typeof(double), flag to typeof(int), baseline to typeof(double)
| where TimeGenerated > ago(6m) and flag == 1 and used > 2 * baseline
| summarize hits = count() by AppRoleInstance
| where hits >= 2
| summarize instances = count()
| where fresh > 0
'''
            evaluationRules: {
              unhealthyRule: {
                operator: 'GreaterThan'
                threshold: 0
              }
            }
          }
        ]
      }
    }
  }
  dependsOn: [workspaceReader]
}

resource postgresEntity 'Microsoft.CloudHealth/healthmodels/entities@2026-11-01' = {
  parent: model
  name: 'postgresql'
  properties: {
    displayName: 'PostgreSQL'
    signalGroups: {
      azureResource: {
        authenticationSetting: auth.name
        azureResourceId: postgres.id
        resourceHealth: {
          enabled: 'Disabled'
        }
      }
    }
  }
  dependsOn: [postgresReader]
}

resource notifierEntity 'Microsoft.CloudHealth/healthmodels/entities@2026-11-01' = {
  parent: model
  name: 'notifier'
  properties: {
    displayName: 'Notifier'
    signalGroups: {
      azureResource: {
        authenticationSetting: auth.name
        azureResourceId: notifier.id
        resourceHealth: {
          enabled: 'Disabled'
        }
      }
    }
  }
  dependsOn: [notifierReader]
}

var edges = [
  { name: 'root-to-path', parent: model.name, child: path.name }
  { name: 'path-to-event-hubs', parent: path.name, child: eventHubEntity.name }
  { name: 'path-to-engine', parent: path.name, child: engineEntity.name }
  { name: 'path-to-postgresql', parent: path.name, child: postgresEntity.name }
  { name: 'path-to-notifier', parent: path.name, child: notifierEntity.name }
  { name: 'engine-to-pool', parent: engineEntity.name, child: poolEntity.name }
]

resource relationships 'Microsoft.CloudHealth/healthmodels/relationships@2026-11-01' = [for edge in edges: {
  parent: model
  name: edge.name
  properties: {
    parentEntityName: edge.parent
    childEntityName: edge.child
  }
}]

output healthModelId string = model.id
