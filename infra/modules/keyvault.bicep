// Key Vault com autorização por RBAC (sem access policies) e proteção contra exclusão.
param name string
param location string
param tags object

@description('Principal que recebe leitura de segredos (a identidade do app).')
param readerPrincipalId string

param secretName string

@secure()
param secretValue string

// Papel interno "Key Vault Secrets User": só lê o valor dos segredos.
// O ID é o mesmo em qualquer tenant do Azure, não identifica ninguém.
var secretsUserRoleId = subscriptionResourceId(
  'Microsoft.Authorization/roleDefinitions',
  '4633458b-17de-408a-b874-0445c86b69e6'
)

resource vault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: name
  location: location
  tags: tags
  properties: {
    tenantId: subscription().tenantId
    sku: {
      family: 'A'
      name: 'standard'
    }
    enableRbacAuthorization: true
    enableSoftDelete: true
    softDeleteRetentionInDays: 7
    enablePurgeProtection: true
    // Estudo: rede pública com negação explícita não caberia sem private endpoint.
    // Ver "Limitações" no README.
    publicNetworkAccess: 'Enabled'
    networkAcls: {
      defaultAction: 'Allow'
      bypass: 'AzureServices'
    }
  }
}

resource secret 'Microsoft.KeyVault/vaults/secrets@2023-07-01' = {
  parent: vault
  name: secretName
  properties: {
    value: secretValue
    contentType: 'text/plain'
  }
}

resource readerAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  // Nome determinístico: reaplicar o template não duplica a atribuição.
  name: guid(vault.id, readerPrincipalId, secretsUserRoleId)
  scope: vault
  properties: {
    roleDefinitionId: secretsUserRoleId
    principalId: readerPrincipalId
    principalType: 'ServicePrincipal'
  }
}

output name string = vault.name
// URI sem versão: o Container App sempre lê a versão atual do segredo.
output secretUri string = '${vault.properties.vaultUri}secrets/${secret.name}'
