// Valores fictícios para estudo. Nenhum ID de tenant, assinatura ou recurso real.
using './main.bicep'

param namePrefix = 'estudo'
param environmentName = 'dev'
param containerImage = 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'
param targetPort = 80

// O pipeline gera o valor a cada deploy e entrega por variável de ambiente.
// Fora do pipeline, scripts/deploy.sh gera um valor descartável.
param demoSecretValue = readEnvironmentVariable('DEMO_SECRET_VALUE', '')

param tags = {
  projeto: 'aca-bicep-oidc'
  finalidade: 'estudo'
}
