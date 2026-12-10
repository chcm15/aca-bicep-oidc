// Ponto de entrada: um Container App que lê um segredo do Key Vault
// usando uma identidade gerenciada atribuída pelo usuário, sem senha no código.
targetScope = 'resourceGroup'

@description('Região dos recursos. Por padrão, a do resource group.')
param location string = resourceGroup().location

@description('Prefixo curto usado nos nomes (3 a 10 letras minúsculas ou números).')
@minLength(3)
@maxLength(10)
param namePrefix string

@description('Ambiente lógico, entra nos nomes e nas tags.')
@allowed([
  'dev'
  'hml'
  'prd'
])
param environmentName string = 'dev'

@description('Imagem do container. Use tag imutável ou digest fora do estudo.')
param containerImage string

@description('Porta em que o container escuta.')
param targetPort int = 80

@description('Valor inicial do segredo de demonstração. Chega pelo pipeline, nunca pelo repositório.')
@secure()
param demoSecretValue string

@description('Tags aplicadas a todos os recursos.')
param tags object = {}

var suffix = uniqueString(resourceGroup().id, namePrefix, environmentName)
var baseName = '${namePrefix}-${environmentName}'
var allTags = union(tags, {
  ambiente: environmentName
  gerenciadoPor: 'bicep'
})

module identity 'modules/identity.bicep' = {
  name: 'identity'
  params: {
    name: 'id-${baseName}'
    location: location
    tags: allTags
  }
}

module logs 'modules/logs.bicep' = {
  name: 'logs'
  params: {
    name: 'log-${baseName}'
    location: location
    tags: allTags
  }
}

module vault 'modules/keyvault.bicep' = {
  name: 'vault'
  params: {
    // Nome global, até 24 caracteres.
    name: take('kv${namePrefix}${environmentName}${suffix}', 24)
    location: location
    tags: allTags
    readerPrincipalId: identity.outputs.principalId
    secretName: 'demo-greeting'
    secretValue: demoSecretValue
  }
}

module app 'modules/containerapp.bicep' = {
  name: 'app'
  params: {
    environmentName: 'cae-${baseName}'
    appName: 'ca-${baseName}'
    location: location
    tags: allTags
    image: containerImage
    targetPort: targetPort
    identityId: identity.outputs.id
    logAnalyticsWorkspaceName: logs.outputs.name
    // Depender da saída do módulo do vault faz o app esperar o módulo inteiro,
    // inclusive a atribuição de papel.
    secretUri: vault.outputs.secretUri
  }
}

output containerAppFqdn string = app.outputs.fqdn
output keyVaultName string = vault.outputs.name
output identityClientId string = identity.outputs.clientId
