// Identidade gerenciada atribuída pelo usuário: vive separada do app,
// então o acesso ao Key Vault pode existir antes do primeiro container subir.
param name string
param location string
param tags object

resource uami 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: name
  location: location
  tags: tags
}

output id string = uami.id
output principalId string = uami.properties.principalId
output clientId string = uami.properties.clientId
