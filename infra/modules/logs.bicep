// Workspace de logs do ambiente de Container Apps.
param name string
param location string
param tags object

@description('Dias de retenção. 30 é o mínimo cobrado à parte.')
param retentionInDays int = 30

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: name
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: retentionInDays
  }
}

output name string = workspace.name
