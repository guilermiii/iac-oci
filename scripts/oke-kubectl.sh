#!/usr/bin/env bash
# ==============================================================================
# Wrapper kubectl para OKE Private API Endpoint via OCI Bastion (Zero-Trust)
# Sobe automaticamente o túnel em background caso não esteja ativo e executa
# o comando kubectl mantendo stdout limpo para pipelines (ex: | jq / yq).
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_OKE_PORT="${OCI_OKE_LOCAL_PORT:-6443}"

if ! command -v kubectl >/dev/null 2>&1; then
    echo "❌ Erro: 'kubectl' não encontrado no PATH." >&2
    exit 1
fi

# Garante que o túnel em background esteja ativo (logs enviados para stderr para manter stdout limpo)
if ! (echo >/dev/tcp/127.0.0.1/"${LOCAL_OKE_PORT}") 2>/dev/null; then
    "${SCRIPT_DIR}/ssh-connect.sh" oke-api start >&2
fi

exec kubectl --server="https://127.0.0.1:${LOCAL_OKE_PORT}" --insecure-skip-tls-verify "$@"
