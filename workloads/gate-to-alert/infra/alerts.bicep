targetScope = 'resourceGroup'

@description('Workload region containing the Log Analytics workspace.')
param location string = 'southcentralus'

var tags = {
  workload: 'gate-to-alert'
  managedBy: 'bicep'
}

var sloQuery = '''
AppTraces
| where TimeGenerated > ago(10m)
| where AppRoleName == 'notifier' and Message has 'AlertDelivered'
| summarize p95 = percentile(todouble(Properties.GateToAlertMs), 95)
| where p95 > 120000
'''

var anomalyQuery = '''
AppMetrics
| where TimeGenerated > ago(24h)
| where AppRoleName == 'alert-engine'
| where Name == 'db.client.connection.count'
| where tostring(Properties['db.client.connection.pool.name']) == 'alert-engine'
| where tostring(Properties['db.client.connection.state']) == 'used'
| make-series used = max(Max) default = 0 on TimeGenerated from ago(24h) to now() step 1m by AppRoleInstance
| extend (flag, score, baseline) = series_decompose_anomalies(used, 3.0, -1, 'linefit')
| mv-expand TimeGenerated to typeof(datetime), used to typeof(double), flag to typeof(int), baseline to typeof(double)
| where TimeGenerated > ago(6m) and flag == 1 and used > 2 * baseline
| summarize hits = count() by AppRoleInstance
| where hits >= 2
'''

resource workspace 'Microsoft.OperationalInsights/workspaces@2025-02-01' existing = {
  name: 'log-g2a'
}

resource onCallActionGroup 'Microsoft.Insights/actionGroups@2024-10-01-preview' = {
  name: 'ag-g2a-oncall'
  location: 'global'
  tags: tags
  properties: {
    groupShortName: 'g2a-oncall'
    enabled: true
    emailReceivers: []
  }
}

resource estateNoopActionGroup 'Microsoft.Insights/actionGroups@2024-10-01-preview' = {
  name: 'ag-g2a-estate-noop'
  location: 'global'
  tags: tags
  properties: {
    groupShortName: 'g2a-noop'
    enabled: true
    emailReceivers: []
  }
}

resource sloRule 'Microsoft.Insights/scheduledQueryRules@2022-06-15' = {
  name: 'slo-gate-to-alert-p95'
  location: location
  kind: 'LogAlert'
  tags: tags
  properties: {
    displayName: 'slo-gate-to-alert-p95'
    description: 'P95 gate-to-alert delivery exceeds the 120-second target.'
    severity: 1
    enabled: true
    evaluationFrequency: 'PT5M'
    windowSize: 'PT10M'
    scopes: [
      workspace.id
    ]
    autoMitigate: true
    criteria: {
      allOf: [
        {
          query: sloQuery
          timeAggregation: 'Count'
          operator: 'GreaterThan'
          threshold: 0
          failingPeriods: {
            numberOfEvaluationPeriods: 1
            minFailingPeriodsToAlert: 1
          }
        }
      ]
    }
    actions: {
      actionGroups: [
        onCallActionGroup.id
      ]
    }
  }
}

resource anomalyRule 'Microsoft.Insights/scheduledQueryRules@2022-06-15' = {
  name: 'anomaly-registry-connections'
  location: location
  kind: 'LogAlert'
  tags: tags
  properties: {
    displayName: 'anomaly-registry-connections'
    description: 'Used alert-engine PostgreSQL connections show a significant 24-hour-band anomaly.'
    severity: 2
    enabled: true
    evaluationFrequency: 'PT5M'
    windowSize: 'P1D'
    scopes: [
      workspace.id
    ]
    autoMitigate: true
    criteria: {
      allOf: [
        {
          query: anomalyQuery
          timeAggregation: 'Count'
          operator: 'GreaterThan'
          threshold: 0
          failingPeriods: {
            numberOfEvaluationPeriods: 1
            minFailingPeriodsToAlert: 1
          }
        }
      ]
    }
    actions: {
      actionGroups: [
        onCallActionGroup.id
      ]
    }
  }
}

output onCallActionGroupId string = onCallActionGroup.id
output estateNoopActionGroupId string = estateNoopActionGroup.id
output sloRuleId string = sloRule.id
output anomalyRuleId string = anomalyRule.id
