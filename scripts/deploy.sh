#!/usr/bin/env bash
# Deploy manual, para quem já fez `az login` numa assinatura de estudo.
# Uso: RESOURCE_GROUP=rg-estudo-dev ./scripts/deploy.sh [what-if|create]
set -euo pipefail

mode="${1:-what-if}"
: "${RESOURCE_GROUP:?defina RESOURCE_GROUP}"

if [[ -z "${DEMO_SECRET_VALUE:-}" ]]; then
  # Valor descartável gerado na hora; nunca fica em arquivo.
  DEMO_SECRET_VALUE="$(openssl rand -hex 16)"
  export DEMO_SECRET_VALUE
fi

case "$mode" in
  what-if)
    az deployment group what-if \
      --resource-group "$RESOURCE_GROUP" \
      --parameters infra/main.bicepparam
    ;;
  create)
    az deployment group create \
      --resource-group "$RESOURCE_GROUP" \
      --parameters infra/main.bicepparam \
      --query properties.outputs
    ;;
  *)
    echo "modo desconhecido: $mode (use what-if ou create)" >&2
    exit 2
    ;;
esac
