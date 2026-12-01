targetScope = 'resourceGroup'

@description('Azure region for the gate-to-alert workload.')
param location string = 'southcentralus'

@description('Azure region for PostgreSQL, separate from the workload because of subscription regional eligibility.')
param postgresLocation string = 'centralus'

@description('Unique image tag already pushed to the G2A container registry.')
param imageTag string = 'bootstrap'

@description('Application version reported in telemetry.')
param appVersion string = '0.1.0'

@description('Source commit reported in telemetry.')
param gitSha string = 'not-set'

@description('Deploy app revisions and the manual seed job after images have been pushed.')
param deployApps bool = false

@description('Object ID of the federated deployment principal; used only for AcrPush on this registry.')
param deployerObjectId string = ''

@description('Object ID of id-g2a-bootstrap, read after the base identity deployment.')
param bootstrapAdminObjectId string = ''

var suffix = uniqueString(subscription().id, resourceGroup().id)
var eventHubNamespaceName = 'evhns-g2a-${suffix}'
var storageAccountName = 'stg2a${suffix}'
var registryName = 'acrg2a${suffix}'
var postgresName = 'psql-g2a-${suffix}'
var tags = {
  workload: 'gate-to-alert'
  managedBy: 'bicep'
}
var acrPullRoleId = '7f951dda-4ed3-4680-a7ca-43fe172d538d'
var acrPushRoleId = '8311e382-0749-4cb8-b61a-304f252e45ec'
var eventHubSenderRoleId = '2b629674-e913-4c01-ae53-ef4638d8f975'
var eventHubReceiverRoleId = 'a638d3c7-ab3a-418d-83e6-5f17a39d4fde'
var blobContributorRoleId = 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'

resource workspace 'Microsoft.OperationalInsights/workspaces@2025-02-01' = {
  name: 'log-g2a'
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
    workspaceCapping: {
      dailyQuotaGb: 10
    }
    features: {
      enableLogAccessUsingOnlyResourcePermissions: true
    }
  }
}

resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: 'appi-g2a'
  location: location
  kind: 'web'
  tags: tags
  properties: {
    Application_Type: 'web'
    Flow_Type: 'Bluefield'
    Request_Source: 'rest'
    WorkspaceResourceId: workspace.id
    IngestionMode: 'LogAnalytics'
    publicNetworkAccessForIngestion: 'Enabled'
    publicNetworkAccessForQuery: 'Enabled'
  }
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vnet-g2a'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        '10.42.0.0/16'
      ]
    }
    subnets: [
      {
        name: 'snet-g2a-containerapps'
        properties: {
          addressPrefix: '10.42.0.0/23'
          delegations: [
            {
              name: 'container-apps'
              properties: {
                serviceName: 'Microsoft.App/environments'
              }
            }
          ]
        }
      }
      {
        name: 'snet-g2a-postgres'
        properties: {
          addressPrefix: '10.42.2.0/28'
          delegations: [
            {
              name: 'postgres-flexible-server'
              properties: {
                serviceName: 'Microsoft.DBforPostgreSQL/flexibleServers'
              }
            }
          ]
        }
      }
      {
        name: 'snet-g2a-private-endpoints'
        properties: {
          addressPrefix: '10.42.2.32/27'
        }
      }
    ]
  }
}

resource postgresVnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vnet-g2a-postgres'
  location: postgresLocation
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        '10.43.0.0/16'
      ]
    }
    subnets: [
      {
        name: 'snet-g2a-postgres'
        properties: {
          addressPrefix: '10.43.0.0/28'
          delegations: [
            {
              name: 'postgres-flexible-server'
              properties: {
                serviceName: 'Microsoft.DBforPostgreSQL/flexibleServers'
              }
            }
          ]
        }
      }
    ]
  }
}

resource appSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' existing = {
  parent: vnet
  name: 'snet-g2a-containerapps'
}

resource postgresSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' existing = {
  parent: postgresVnet
  name: 'snet-g2a-postgres'
}

resource privateEndpointSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' existing = {
  parent: vnet
  name: 'snet-g2a-private-endpoints'
}

resource postgresDns 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: 'g2a.postgres.database.azure.com'
  location: 'global'
  tags: tags
}

resource postgresDnsLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: postgresDns
  name: 'vnet-g2a'
  location: 'global'
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: vnet.id
    }
  }
}

resource postgresDnsLinkForPostgresVnet 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: postgresDns
  name: 'vnet-g2a-postgres'
  location: 'global'
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: postgresVnet.id
    }
  }
}

resource storageBlobDnsZone 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: 'privatelink.blob.${environment().suffixes.storage}'
  location: 'global'
  tags: tags
}

resource storageBlobDnsLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: storageBlobDnsZone
  name: 'vnet-g2a'
  location: 'global'
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: vnet.id
    }
  }
}

resource appToPostgresPeering 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: vnet
  name: 'g2a-app-to-postgres'
  properties: {
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: false
    allowGatewayTransit: false
    useRemoteGateways: false
    remoteVirtualNetwork: {
      id: postgresVnet.id
    }
  }
}

resource postgresToAppPeering 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: postgresVnet
  name: 'g2a-postgres-to-app'
  properties: {
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: false
    allowGatewayTransit: false
    useRemoteGateways: false
    remoteVirtualNetwork: {
      id: vnet.id
    }
  }
}

resource eventHubNamespace 'Microsoft.EventHub/namespaces@2024-01-01' = {
  name: eventHubNamespaceName
  location: location
  tags: tags
  sku: {
    name: 'Standard'
    tier: 'Standard'
    capacity: 1
  }
  properties: {
    isAutoInflateEnabled: false
    disableLocalAuth: true
    publicNetworkAccess: 'Enabled'
    minimumTlsVersion: '1.2'
  }
}

resource eventHub 'Microsoft.EventHub/namespaces/eventhubs@2024-01-01' = {
  parent: eventHubNamespace
  name: 'gate-readings'
  properties: {
    messageRetentionInDays: 1
    partitionCount: 4
  }
}

resource eventHubConsumerGroup 'Microsoft.EventHub/namespaces/eventhubs/consumergroups@2024-01-01' = {
  parent: eventHub
  name: 'alert-engine'
  properties: {}
}

resource storageAccount 'Microsoft.Storage/storageAccounts@2024-01-01' = {
  name: storageAccountName
  location: location
  tags: tags
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    accessTier: 'Hot'
    allowBlobPublicAccess: false
    allowSharedKeyAccess: false
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    publicNetworkAccess: 'Disabled'
  }
}

resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2024-01-01' = {
  parent: storageAccount
  name: 'default'
}

resource checkpointContainer 'Microsoft.Storage/storageAccounts/blobServices/containers@2024-01-01' = {
  parent: blobService
  name: 'checkpoints'
  properties: {
    publicAccess: 'None'
  }
}

resource storageBlobPrivateEndpoint 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: 'pe-g2a-checkpoints'
  location: location
  tags: tags
  properties: {
    subnet: {
      id: privateEndpointSubnet.id
    }
    privateLinkServiceConnections: [
      {
        name: 'storageBlob'
        properties: {
          privateLinkServiceId: storageAccount.id
          groupIds: [
            'blob'
          ]
        }
      }
    ]
  }
}

resource storageBlobPrivateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: storageBlobPrivateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'blob'
        properties: {
          privateDnsZoneId: storageBlobDnsZone.id
        }
      }
    ]
  }
  dependsOn: [
    storageBlobDnsLink
  ]
}

resource registry 'Microsoft.ContainerRegistry/registries@2023-07-01' = {
  name: registryName
  location: location
  tags: tags
  sku: {
    name: 'Basic'
  }
  properties: {
    adminUserEnabled: false
    publicNetworkAccess: 'Enabled'
  }
}

resource gateSimIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-g2a-gatesim'
  location: location
  tags: tags
}

resource engineIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-g2a-engine'
  location: location
  tags: tags
}

resource notifierIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-g2a-notifier'
  location: location
  tags: tags
}

resource portalIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-g2a-portal'
  location: location
  tags: tags
}

resource bootstrapIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-g2a-bootstrap'
  location: location
  tags: tags
}

resource postgres 'Microsoft.DBforPostgreSQL/flexibleServers@2024-08-01' = {
  name: postgresName
  location: postgresLocation
  tags: tags
  sku: {
    name: 'Standard_B2s'
    tier: 'Burstable'
  }
  properties: {
    version: '16'
    authConfig: {
      activeDirectoryAuth: 'Enabled'
      passwordAuth: 'Disabled'
      tenantId: tenant().tenantId
    }
    availabilityZone: '1'
    backup: {
      backupRetentionDays: 7
      geoRedundantBackup: 'Disabled'
    }
    highAvailability: {
      mode: 'Disabled'
    }
    network: {
      delegatedSubnetResourceId: postgresSubnet.id
      privateDnsZoneArmResourceId: postgresDns.id
      publicNetworkAccess: 'Disabled'
    }
    storage: {
      storageSizeGB: 32
      autoGrow: 'Disabled'
    }
  }
  dependsOn: [
    postgresDnsLinkForPostgresVnet
    appToPostgresPeering
    postgresToAppPeering
  ]
}

resource postgresAdministrator 'Microsoft.DBforPostgreSQL/flexibleServers/administrators@2024-08-01' = if (deployApps) {
  parent: postgres
  name: bootstrapAdminObjectId
  properties: {
    principalName: bootstrapIdentity.name
    principalType: 'ServicePrincipal'
    tenantId: tenant().tenantId
  }
}

resource appEnvironment 'Microsoft.App/managedEnvironments@2024-03-01' = {
  name: 'cae-g2a'
  location: location
  tags: tags
  properties: {
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: workspace.properties.customerId
        sharedKey: workspace.listKeys().primarySharedKey
      }
    }
    vnetConfiguration: {
      infrastructureSubnetId: appSubnet.id
      internal: false
    }
  }
}

resource acrPushRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(deployerObjectId)) {
  name: guid(registry.id, deployerObjectId, acrPushRoleId)
  scope: registry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', acrPushRoleId)
    principalId: deployerObjectId
    principalType: 'ServicePrincipal'
  }
}

resource gateSimAcrPullRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, gateSimIdentity.id, acrPullRoleId)
  scope: registry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', acrPullRoleId)
    principalId: gateSimIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource engineAcrPullRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, engineIdentity.id, acrPullRoleId)
  scope: registry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', acrPullRoleId)
    principalId: engineIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource notifierAcrPullRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, notifierIdentity.id, acrPullRoleId)
  scope: registry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', acrPullRoleId)
    principalId: notifierIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource portalAcrPullRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, portalIdentity.id, acrPullRoleId)
  scope: registry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', acrPullRoleId)
    principalId: portalIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource gateSimSendRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(eventHub.id, gateSimIdentity.id, eventHubSenderRoleId)
  scope: eventHub
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', eventHubSenderRoleId)
    principalId: gateSimIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource engineReceiveRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(eventHub.id, engineIdentity.id, eventHubReceiverRoleId)
  scope: eventHub
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', eventHubReceiverRoleId)
    principalId: engineIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource checkpointBlobRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(checkpointContainer.id, engineIdentity.id, blobContributorRoleId)
  scope: checkpointContainer
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', blobContributorRoleId)
    principalId: engineIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource gateSimApp 'Microsoft.App/containerApps@2024-03-01' = if (deployApps) {
  name: 'gate-sim'
  location: location
  tags: tags
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${gateSimIdentity.id}': {}
    }
  }
  properties: {
    managedEnvironmentId: appEnvironment.id
    configuration: {
      activeRevisionsMode: 'Single'
      registries: [
        {
          server: registry.properties.loginServer
          identity: gateSimIdentity.id
        }
      ]
    }
    template: {
      containers: [
        {
          name: 'gate-sim'
          image: '${registry.properties.loginServer}/gate-sim:${imageTag}'
          resources: {
            cpu: json('0.25')
            memory: '0.5Gi'
          }
          env: [
            { name: 'APP_VERSION', value: appVersion }
            { name: 'GIT_SHA', value: gitSha }
            { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appInsights.properties.ConnectionString }
            { name: 'EVENTHUB_NAMESPACE', value: '${eventHubNamespace.name}.servicebus.windows.net' }
            { name: 'EVENTHUB_NAME', value: eventHub.name }
            { name: 'POSTGRES_HOST', value: postgres.properties.fullyQualifiedDomainName }
            { name: 'POSTGRES_DATABASE', value: 'fleetregistry' }
            { name: 'POSTGRES_USER', value: 'id-g2a-gatesim' }
            { name: 'POSTGRES_MAX_POOL_SIZE', value: '10' }
            { name: 'AZURE_CLIENT_ID', value: gateSimIdentity.properties.clientId }
            { name: 'GATE_READS_PER_SEC', value: '6' }
            { name: 'DEPARTURE_WAVE', value: '1' }
            { name: 'UNDERINFLATION_RATE', value: '0.03' }
            { name: 'NIGHTLY_BURST', value: 'true' }
            { name: 'NIGHTLY_BURST_MULTIPLIER', value: '3' }
            { name: 'FW38_SHARE', value: '0' }
            { name: 'LOW_BATTERY_SHARE', value: '0.04' }
          ]
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 1
      }
    }
  }
  dependsOn: [
    postgresAdministrator
    gateSimSendRole
    gateSimAcrPullRole
  ]
}

resource engineApp 'Microsoft.App/containerApps@2024-03-01' = if (deployApps) {
  name: 'alert-engine'
  location: location
  tags: tags
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${engineIdentity.id}': {}
    }
  }
  properties: {
    managedEnvironmentId: appEnvironment.id
    configuration: {
      activeRevisionsMode: 'Single'
      registries: [
        {
          server: registry.properties.loginServer
          identity: engineIdentity.id
        }
      ]
    }
    template: {
      containers: [
        {
          name: 'alert-engine'
          image: '${registry.properties.loginServer}/alert-engine:${imageTag}'
          resources: {
            cpu: json('0.5')
            memory: '1Gi'
          }
          env: [
            { name: 'APP_VERSION', value: appVersion }
            { name: 'GIT_SHA', value: gitSha }
            { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appInsights.properties.ConnectionString }
            { name: 'EVENTHUB_NAMESPACE', value: '${eventHubNamespace.name}.servicebus.windows.net' }
            { name: 'EVENTHUB_NAME', value: eventHub.name }
            { name: 'EVENTHUB_CONSUMER_GROUP', value: eventHubConsumerGroup.name }
            { name: 'CHECKPOINT_STORAGE', value: storageAccount.name }
            { name: 'POSTGRES_HOST', value: postgres.properties.fullyQualifiedDomainName }
            { name: 'POSTGRES_DATABASE', value: 'fleetregistry' }
            { name: 'POSTGRES_USER', value: 'id-g2a-engine' }
            { name: 'POSTGRES_MAX_POOL_SIZE', value: '50' }
            { name: 'AZURE_CLIENT_ID', value: engineIdentity.properties.clientId }
            { name: 'NOTIFIER_URL', value: 'http://notifier' }
            { name: 'Features__ReadingFastPath', value: 'false' }
          ]
        }
      ]
      scale: {
        minReplicas: 2
        maxReplicas: 2
      }
    }
  }
  dependsOn: [
    postgresAdministrator
    engineReceiveRole
    checkpointBlobRole
    engineAcrPullRole
  ]
}

resource notifierApp 'Microsoft.App/containerApps@2024-03-01' = if (deployApps) {
  name: 'notifier'
  location: location
  tags: tags
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${notifierIdentity.id}': {}
    }
  }
  properties: {
    managedEnvironmentId: appEnvironment.id
    configuration: {
      activeRevisionsMode: 'Single'
      registries: [
        {
          server: registry.properties.loginServer
          identity: notifierIdentity.id
        }
      ]
      ingress: {
        external: false
        targetPort: 8080
        transport: 'auto'
      }
    }
    template: {
      containers: [
        {
          name: 'notifier'
          image: '${registry.properties.loginServer}/notifier:${imageTag}'
          resources: {
            cpu: json('0.25')
            memory: '0.5Gi'
          }
          env: [
            { name: 'ASPNETCORE_URLS', value: 'http://+:8080' }
            { name: 'APP_VERSION', value: appVersion }
            { name: 'GIT_SHA', value: gitSha }
            { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appInsights.properties.ConnectionString }
            { name: 'POSTGRES_HOST', value: postgres.properties.fullyQualifiedDomainName }
            { name: 'POSTGRES_DATABASE', value: 'fleetregistry' }
            { name: 'POSTGRES_USER', value: 'id-g2a-notifier' }
            { name: 'POSTGRES_MAX_POOL_SIZE', value: '10' }
            { name: 'AZURE_CLIENT_ID', value: notifierIdentity.properties.clientId }
          ]
          probes: [
            {
              type: 'Liveness'
              httpGet: {
                path: '/healthz'
                port: 8080
                scheme: 'HTTP'
              }
              initialDelaySeconds: 10
              periodSeconds: 30
            }
          ]
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 2
      }
    }
  }
  dependsOn: [
    postgresAdministrator
    notifierAcrPullRole
  ]
}

resource portalApp 'Microsoft.App/containerApps@2024-03-01' = if (deployApps) {
  name: 'fleet-portal'
  location: location
  tags: tags
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${portalIdentity.id}': {}
    }
  }
  properties: {
    managedEnvironmentId: appEnvironment.id
    configuration: {
      activeRevisionsMode: 'Single'
      registries: [
        {
          server: registry.properties.loginServer
          identity: portalIdentity.id
        }
      ]
      ingress: {
        external: true
        targetPort: 8080
        transport: 'auto'
      }
    }
    template: {
      containers: [
        {
          name: 'fleet-portal'
          image: '${registry.properties.loginServer}/fleet-portal:${imageTag}'
          resources: {
            cpu: json('0.25')
            memory: '0.5Gi'
          }
          env: [
            { name: 'ASPNETCORE_URLS', value: 'http://+:8080' }
            { name: 'APP_VERSION', value: appVersion }
            { name: 'GIT_SHA', value: gitSha }
            { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appInsights.properties.ConnectionString }
            { name: 'POSTGRES_HOST', value: postgres.properties.fullyQualifiedDomainName }
            { name: 'POSTGRES_DATABASE', value: 'fleetregistry' }
            { name: 'POSTGRES_USER', value: 'id-g2a-portal' }
            { name: 'POSTGRES_MAX_POOL_SIZE', value: '10' }
            { name: 'AZURE_CLIENT_ID', value: portalIdentity.properties.clientId }
          ]
          probes: [
            {
              type: 'Liveness'
              httpGet: {
                path: '/healthz'
                port: 8080
                scheme: 'HTTP'
              }
              initialDelaySeconds: 10
              periodSeconds: 30
            }
          ]
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 1
      }
    }
  }
  dependsOn: [
    postgresAdministrator
    portalAcrPullRole
  ]
}

resource registrySeedJob 'Microsoft.App/jobs@2024-03-01' = if (deployApps) {
  name: 'registry-seed'
  location: location
  tags: tags
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${bootstrapIdentity.id}': {}
      '${gateSimIdentity.id}': {}
    }
  }
  properties: {
    environmentId: appEnvironment.id
    configuration: {
      triggerType: 'Manual'
      manualTriggerConfig: {
        parallelism: 1
        replicaCompletionCount: 1
      }
      replicaRetryLimit: 0
      replicaTimeout: 1800
      registries: [
        {
          server: registry.properties.loginServer
          identity: gateSimIdentity.id
        }
      ]
    }
    template: {
      containers: [
        {
          name: 'registry-seed'
          image: '${registry.properties.loginServer}/registry-seed:${imageTag}'
          command: [
            'dotnet'
            'G2a.RegistrySeed.dll'
          ]
          resources: {
            cpu: json('0.5')
            memory: '1Gi'
          }
          env: [
            { name: 'POSTGRES_HOST', value: postgres.properties.fullyQualifiedDomainName }
            { name: 'POSTGRES_DATABASE', value: 'postgres' }
            { name: 'POSTGRES_USER', value: 'id-g2a-bootstrap' }
            { name: 'AZURE_CLIENT_ID', value: bootstrapIdentity.properties.clientId }
          ]
        }
      ]
    }
  }
  dependsOn: [
    postgresAdministrator
    gateSimAcrPullRole
  ]
}

output workspaceId string = workspace.id
output appInsightsId string = appInsights.id
output eventHubNamespaceName string = eventHubNamespace.name
output eventHubName string = eventHub.name
output storageAccountName string = storageAccount.name
output registryName string = registry.name
output postgresName string = postgres.name
output postgresHost string = postgres.properties.fullyQualifiedDomainName
