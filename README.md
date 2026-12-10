# aca-bicep-oidc

Container App que lê segredo do Key Vault com identidade gerenciada, descrito em Bicep e implantado pelo GitHub Actions via OIDC, sem nenhuma senha guardada.

Projeto de estudo pessoal, com dados sintéticos.

## Problema

Pipelines de deploy costumam guardar um segredo de service principal no repositório, e apps costumam receber senhas por variável de ambiente. Os dois segredos vazam, vencem e precisam de rotação. Aqui não existe segredo de longa duração: o pipeline autentica com um token OIDC emitido por job, e o app lê o Key Vault com uma identidade gerenciada que só tem permissão de leitura de segredos.

## Arquitetura

```mermaid
flowchart LR
    subgraph gh["GitHub Actions"]
        job["job deploy (environment dev)"]
    end
    entra["Entra ID: credencial federada"]
    subgraph rg["Resource group"]
        id["Identidade gerenciada (user-assigned)"]
        kv["Key Vault (RBAC, purge protection)"]
        env["Ambiente de Container Apps"]
        app["Container App"]
        log["Log Analytics"]
    end

    job -->|"token OIDC, sujeito repo:...:environment:dev"| entra
    entra -->|"token de acesso curto"| job
    job -->|"az deployment group create"| rg
    app -->|"usa"| id
    id -->|"Key Vault Secrets User"| kv
    app -->|"secretRef via keyVaultUrl"| kv
    env --> log
    app --> env
```

- [infra/main.bicep](infra/main.bicep) compõe quatro módulos em [infra/modules](infra/modules): identidade, logs, Key Vault (com o segredo e a atribuição de papel) e Container App.
- [infra/main.bicepparam](infra/main.bicepparam) tem só valores fictícios. O segredo de demonstração entra por variável de ambiente, gerado na hora.
- [.github/workflows/ci.yml](.github/workflows/ci.yml) valida tudo sem assinatura Azure. [.github/workflows/deploy.yml](.github/workflows/deploy.yml) faz o deploy, só quando disparado à mão.

## Como rodar

Validação, igual ao CI. Requisitos: Azure CLI e Python 3.12. Nenhum login é necessário.

```bash
az bicep install
az bicep build --file infra/main.bicep --outfile build/main.json
az bicep build-params --file infra/main.bicepparam --outfile build/main.parameters.json
for f in infra/*.bicep infra/modules/*.bicep infra/*.bicepparam; do az bicep lint --file "$f"; done
python -m unittest discover -s tests -v
python scripts/check_no_real_ids.py
```

Deploy numa assinatura de estudo, depois de `az login`:

```bash
RESOURCE_GROUP=<resource-group> ./scripts/deploy.sh what-if
RESOURCE_GROUP=<resource-group> ./scripts/deploy.sh create
```

Deploy pelo GitHub: siga [docs/oidc.md](docs/oidc.md) e dispare o workflow `deploy`.

## Decisões

- **OIDC em vez de segredo de cliente.** O token do GitHub vale minutos e só para este repositório e o ambiente `dev`. Não há nada para rotacionar nem para vazar num log.
- **Identidade gerenciada atribuída pelo usuário.** Ela existe antes do app, então a permissão no Key Vault é criada antes do primeiro container subir. Com identidade de sistema, o app nasceria sem acesso e falharia na primeira revisão.
- **Key Vault com RBAC, não access policies.** As permissões ficam no mesmo modelo do resto do Azure, auditáveis e com escopo no vault. O app recebe só `Key Vault Secrets User`.
- **Segredo referenciado, não copiado.** O Container App guarda o `keyVaultUrl` sem versão; o valor não aparece no template do app nem no histórico de deploy, e rotação no vault chega à próxima revisão.
- **Deploy com escopo no resource group e condição na atribuição de papel.** A identidade de deploy só consegue conceder `Key Vault Secrets User`, mesmo que alguém altere o template.
- **Linter com regras como erro.** O [bicepconfig.json](bicepconfig.json) transforma avisos em falha de CI; aviso ignorado vira dívida.
- **Testes sobre o ARM gerado.** O linter não conhece as regras do projeto. [tests/test_template.py](tests/test_template.py) confere no JSON compilado: RBAC e purge protection no vault, só identidade atribuída pelo usuário, segredos só por `keyVaultUrl`, ingress sem HTTP puro e nenhum papel amplo.
- **Variáveis do GitHub, não segredos, para IDs.** Client id, tenant id e assinatura identificam, mas não autenticam. Deixá-los visíveis facilita a depuração.

## Testes e validações

O CI roda sem credencial Azure:

- `az bicep build` do template e `az bicep build-params` dos parâmetros.
- `az bicep lint` em cada arquivo, com as regras do `bicepconfig.json` como erro.
- 8 testes em Python (só biblioteca padrão) sobre o ARM gerado.
- Varredura de GUIDs e IPs: só papéis internos do Azure, GUID zero e faixas de documentação passam.
- `actionlint` nos dois workflows, inclusive o de deploy, que não roda no CI.
- `gitleaks` em todo o histórico.

## Limitações e próximos passos

- O Key Vault aceita rede pública. Próximo passo: ambiente de Container Apps com VNet e private endpoint no vault, com `defaultAction: Deny`.
- A atribuição de papel pode levar alguns minutos para propagar; num primeiro deploy a revisão pode falhar e precisar de nova tentativa.
- O segredo de demonstração muda a cada deploy. Num sistema real o valor seria gravado fora do template e o Bicep só criaria a referência.
- Imagem com tag `latest`, por ser exemplo público. Em uso real, digest fixo e registro privado lido pela mesma identidade (`AcrPull`).
- O deploy não foi executado neste repositório; a validação cobre compilação, lint e regras do template, não o comportamento no Azure.

## Licença

[MIT](LICENSE)
