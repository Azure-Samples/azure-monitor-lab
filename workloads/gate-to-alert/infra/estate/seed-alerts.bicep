targetScope = 'resourceGroup'

@description('Workload region for Container Apps and Storage metrics.')
param location string = 'southcentralus'

@description('Region hosting the PostgreSQL Flexible Server.')
param postgresLocation string = 'centralus'

var suffix = uniqueString(subscription().id, resourceGroup().id)
var estate = loadJsonContent('./expected.json')
var metricRules = filter(estate.rules, rule => rule.type == 'metric')
var logRules = filter(estate.rules, rule => rule.type == 'log')
var activityRules = filter(estate.rules, rule => rule.type == 'activity')
var logQueries = {
  engineFailures: '''
AppDependencies
| where TimeGenerated > ago(15m)
| where AppRoleName == 'alert-engine' and Success == false
| summarize failures = count()
'''
  notifierFailures: '''
AppTraces
| where TimeGenerated > ago(15m)
| where AppRoleName == 'notifier' and SeverityLevel >= 3
| summarize failures = count()
'''
}
var targets = {
  'alert-engine': {
    id: resourceId('Microsoft.App/containerApps', 'alert-engine')
    type: 'Microsoft.App/containerApps'
    metricNamespace: 'Microsoft.App/containerApps'
    region: location
  }
  'gate-sim': {
    id: resourceId('Microsoft.App/containerApps', 'gate-sim')
    type: 'Microsoft.App/containerApps'
    metricNamespace: 'Microsoft.App/containerApps'
    region: location
  }
  notifier: {
    id: resourceId('Microsoft.App/containerApps', 'notifier')
    type: 'Microsoft.App/containerApps'
    metricNamespace: 'Microsoft.App/containerApps'
    region: location
  }
  'fleet-portal': {
    id: resourceId('Microsoft.App/containerApps', 'fleet-portal')
    type: 'Microsoft.App/containerApps'
    metricNamespace: 'Microsoft.App/containerApps'
    region: location
  }
  postgres: {
    id: resourceId('Microsoft.DBforPostgreSQL/flexibleServers', 'psql-g2a-${suffix}')
    type: 'Microsoft.DBforPostgreSQL/flexibleServers'
    metricNamespace: 'Microsoft.DBforPostgreSQL/flexibleServers'
    region: postgresLocation
  }
  storage: {
    id: resourceId('Microsoft.Storage/storageAccounts', 'stg2a${suffix}')
    type: 'Microsoft.Storage/storageAccounts'
    metricNamespace: 'Microsoft.Storage/storageAccounts'
    region: location
  }
}
var commonTags = {
  workload: 'gate-to-alert'
  managedBy: 'bicep'
  estate: 'seed'
}

resource workspace 'Microsoft.OperationalInsights/workspaces@2025-02-01' existing = {
  name: 'log-g2a'
}

resource noopActionGroup 'Microsoft.Insights/actionGroups@2024-10-01-preview' existing = {
  name: 'ag-g2a-estate-noop'
}

resource metricSeedRules 'Microsoft.Insights/metricAlerts@2018-03-01' = [for rule in metricRules: {
  name: rule.name
  location: 'global'
  tags: union(commonTags, {
    category: rule.category
  })
  properties: {
    description: 'Simulated data: seeded ${rule.category} rule; expected review outcome ${rule.outcome}.'
    severity: 3
    enabled: true
    scopes: [
      targets[rule.target].id
    ]
    targetResourceType: targets[rule.target].type
    targetResourceRegion: targets[rule.target].region
    evaluationFrequency: 'PT15M'
    windowSize: rule.metricName == 'UsedCapacity' ? 'PT1H' : 'PT15M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: rule.name
          metricNamespace: targets[rule.target].metricNamespace
          metricName: rule.metricName
          operator: rule.operator
          threshold: rule.threshold
          timeAggregation: rule.aggregation
          criterionType: 'StaticThresholdCriterion'
        }
      ]
    }
    actions: [
      {
        actionGroupId: noopActionGroup.id
      }
    ]
  }
}]

resource logSeedRules 'Microsoft.Insights/scheduledQueryRules@2022-06-15' = [for rule in logRules: {
  name: rule.name
  location: location
  kind: 'LogAlert'
  tags: union(commonTags, {
    category: rule.category
  })
  properties: {
    displayName: rule.name
    description: 'Simulated data: seeded ${rule.category} rule; expected review outcome ${rule.outcome}.'
    severity: 3
    enabled: true
    evaluationFrequency: 'PT15M'
    windowSize: 'PT15M'
    scopes: [
      workspace.id
    ]
    autoMitigate: true
    criteria: {
      allOf: [
        {
          query: logQueries[rule.queryKey]
          metricMeasureColumn: 'failures'
          timeAggregation: 'Total'
          operator: 'GreaterThan'
          threshold: rule.threshold
          failingPeriods: {
            numberOfEvaluationPeriods: 1
            minFailingPeriodsToAlert: 1
          }
        }
      ]
    }
    actions: {
      actionGroups: [
        noopActionGroup.id
      ]
    }
  }
}]

resource activitySeedRules 'Microsoft.Insights/activityLogAlerts@2020-10-01' = [for rule in activityRules: {
  name: rule.name
  location: 'global'
  tags: union(commonTags, {
    category: rule.category
  })
  properties: {
    enabled: true
    scopes: [
      resourceGroup().id
    ]
    condition: {
      allOf: [
        {
          field: 'category'
          equals: 'Administrative'
        }
      ]
    }
    actions: {
      actionGroups: [
        {
          actionGroupId: noopActionGroup.id
        }
      ]
    }
  }
}]

output expectedRuleCount int = length(estate.rules)
output metricRuleCount int = length(metricRules)
output logRuleCount int = length(logRules)
output activityRuleCount int = length(activityRules)
