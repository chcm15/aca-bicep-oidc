# Configurar o deploy por OIDC

Passo a passo para ligar o workflow `deploy` a uma assinatura de estudo. Os valores entre `<>` são seus; nenhum deles vai para o repositório como arquivo.

## 1. Resource group e identidade de deploy

```bash
az group create --name <resource-group> --location brazilsouth

az ad app create --display-name gh-aca-bicep-oidc
az ad sp create --id <app-id>
```

## 2. Credencial federada

O token que o GitHub emite para um job com `environment: dev` tem o sujeito `repo:<dono>/<repositorio>:environment:dev`. A credencial federada aceita só esse sujeito: um job de outro repositório, de outro ambiente ou de um fork não consegue trocar o token.

```bash
cat > federated.json <<'JSON'
{
  "name": "github-env-dev",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:<dono>/<repositorio>:environment:dev",
  "audiences": ["api://AzureADTokenExchange"]
}
JSON
az ad app federated-credential create --id <app-id> --parameters federated.json
```

## 3. Permissões, só no resource group

O template cria recursos e uma atribuição de papel (a identidade do app lendo o Key Vault). Por isso a identidade de deploy precisa de dois papéis:

```bash
scope=$(az group show --name <resource-group> --query id -o tsv)

az role assignment create --assignee <app-id> --role Contributor --scope "$scope"

# Atribuir papéis, mas só "Key Vault Secrets User".
az role assignment create --assignee <app-id> \
  --role "Role Based Access Control Administrator" --scope "$scope" \
  --condition-version 2.0 \
  --condition "((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})) OR (@Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {4633458b-17de-408a-b874-0445c86b69e6}))"
```

A condição impede que a identidade de deploy se dê `Owner` ou distribua papéis amplos, mesmo que o template seja alterado.

## 4. Ambiente no GitHub

Em Settings, Environments, crie `dev` (com revisor obrigatório, se quiser um portão manual) e as variáveis:

| Variável | Valor |
| --- | --- |
| `AZURE_CLIENT_ID` | app id da identidade de deploy |
| `AZURE_TENANT_ID` | id do tenant |
| `AZURE_SUBSCRIPTION_ID` | id da assinatura |
| `AZURE_RESOURCE_GROUP` | nome do resource group |

São variáveis, não segredos: identificam, mas não autenticam. Sem a credencial federada que confia neste repositório e neste ambiente, elas não abrem nada.

## 5. Rodar

Actions, `deploy`, Run workflow. Comece com `what-if` e depois `create`.
