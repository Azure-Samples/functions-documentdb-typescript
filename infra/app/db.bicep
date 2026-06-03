// Azure Cosmos DB for MongoDB vCore cluster (a.k.a. "Azure DocumentDB,
// MongoDB-compatible"). Free tier — perfect for samples.

@description('Resource token used for naming.')
param resourceToken string

@description('Location for the vCore cluster.')
param location string = resourceGroup().location

@description('Tags applied to all resources.')
param tags object = {}

@description('Administrator username for the vCore cluster.')
param administratorLogin string = 'mongoadmin'

@description('Administrator password for the vCore cluster.')
@secure()
param administratorLoginPassword string

@description('Cluster SKU. Use "Free" for the free tier.')
param sku string = 'Free'

@description('Storage size in GB. Free tier is fixed at 32 GB.')
param diskSizeGB int = 32

@description('MongoDB server version.')
param serverVersion string = '7.0'

var abbrs = loadJsonContent('../abbreviations.json')
var clusterName = '${abbrs.documentDBDatabaseAccounts}vcore-${resourceToken}'

resource mongoCluster 'Microsoft.DocumentDB/mongoClusters@2024-07-01' = {
  name: clusterName
  location: location
  tags: tags
  properties: {
    administrator: {
      userName: administratorLogin
      password: administratorLoginPassword
    }
    serverVersion: serverVersion
    storage: {
      sizeGb: diskSizeGB
    }
    compute: {
      tier: sku
    }
    sharding: {
      shardCount: 1
    }
    highAvailability: {
      targetMode: 'Disabled'
    }
    publicNetworkAccess: 'Enabled'
  }
}

resource fwAllowAzure 'Microsoft.DocumentDB/mongoClusters/firewallRules@2024-07-01' = {
  parent: mongoCluster
  name: 'AllowAllAzureServices'
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '0.0.0.0'
  }
}

resource fwAllowAll 'Microsoft.DocumentDB/mongoClusters/firewallRules@2024-07-01' = {
  parent: mongoCluster
  name: 'AllowAll'
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '255.255.255.255'
  }
}

// listConnectionStrings() returns the connection string with `<user>` and
// `<password>` placeholders. Substitute them before exposing.
var raw = mongoCluster.listConnectionStrings().connectionStrings[0].connectionString
var withUser = replace(raw, '<user>', administratorLogin)
var fullConnString = replace(withUser, '<password>', uriComponent(administratorLoginPassword))

@description('Cluster name')
output mongoClusterName string = mongoCluster.name

@description('Full connection string (user + password substituted).')
output connectionString string = fullConnString

