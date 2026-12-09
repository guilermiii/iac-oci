#!/usr/bin/env bash
# ==============================================================================
# Utilitário de Conexão SSH e Túnel OKE API via OCI Bastion Service
# Conecta com segurança às instâncias e ao endpoint privado do OKE sem expor
# IPs públicos de gerenciamento, utilizando OpenSSH ProxyCommand / ControlMaster.
# ==============================================================================

set -euo pipefail

export OCI_CLI_SUPPRESS_FILE_PERMISSIONS_WARNING=True

# Configuração da chave SSH padrão e socket ControlMaster do túnel OKE
SSH_KEY="${OCI_SSH_KEY:-${HOME}/.ssh/id_rsa}"
CONTROL_SOCKET="${OCI_OKE_CONTROL_SOCKET:-${HOME}/.ssh/oci-oke-api.sock}"
LOCAL_OKE_PORT="${OCI_OKE_LOCAL_PORT:-6443}"

# Processar argumentos da linha de comando
while [[ $# -gt 0 ]]; do
    case "$1" in
        -i|--identity)
            if [[ -n "${2:-}" ]]; then
                SSH_KEY="$2"
                shift 2
            else
                echo "❌ Erro: Flag '$1' requer o caminho do arquivo de chave privada."
                exit 1
            fi
            ;;
        -h|--help)
            echo "Uso: $0 [-i caminho_chave] <alvo> [subcomando|comando_opcional...]"
            echo ""
            echo "Alvos disponíveis:"
            echo "  oke-api start        : Sobe túnel 127.0.0.1:${LOCAL_OKE_PORT} -> OKE Private API em background (ControlMaster)"
            echo "  oke-api status       : Verifica se o túnel OKE em background está ativo"
            echo "  oke-api stop         : Encerra o túnel OKE em background"
            echo "  oke-api (ou kubeapi) : Abre túnel em primeiro plano (Ctrl+C para encerrar)"
            echo "  worker               : Nó Worker ARM do OKE (Oracle Linux - usuário opc)"
            echo "  vpn                  : Instância x86 VPN Management / NFS (Ubuntu - usuário ubuntu)"
            echo ""
            echo "Opções:"
            echo "  -i, --identity <path> : Especifica caminho da chave privada SSH (padrão: ~/.ssh/id_rsa ou \$OCI_SSH_KEY)"
            echo "  -h, --help            : Exibe esta ajuda"
            echo ""
            echo "Exemplos:"
            echo "  $0 oke-api start              # Sobe túnel em background e devolve o terminal"
            echo "  $0 oke-api status             # Verifica estado do túnel"
            echo "  $0 oke-api stop               # Encerra túnel em background"
            echo "  $0 worker                     # Conexão SSH interativa ao Worker OKE"
            echo "  $0 vpn                        # Conexão SSH interativa à instância VPN/NFS"
            exit 0
            ;;
        *)
            break
            ;;
    esac
done

TARGET="${1:-}"

if [[ -z "${TARGET}" ]]; then
    echo "❌ Erro: Nenhum alvo especificado."
    echo "Execute '$0 --help' para ver os comandos e opções disponíveis."
    exit 1
fi

shift || true

# Helpers rápidos de ControlMaster para o túnel OKE
is_tunnel_active() {
    [[ -S "${CONTROL_SOCKET}" ]] \
        && ssh -S "${CONTROL_SOCKET}" -O check dummy >/dev/null 2>&1 \
        && (echo >/dev/tcp/127.0.0.1/"${LOCAL_OKE_PORT}") 2>/dev/null
}

# Atalho instantâneo para oke-api status / stop / start (quando já ativo)
TUNNEL_ACTION="fg"
if [[ "${TARGET}" == "oke-api" || "${TARGET}" == "kubeapi" ]]; then
    if [[ $# -gt 0 ]]; then
        case "$1" in
            start|stop|status|fg)
                TUNNEL_ACTION="$1"
                shift
                ;;
            *)
                echo "❌ Subcomando inválido para '${TARGET}': $1. Use: start, stop, status ou fg."
                exit 1
                ;;
        esac
    fi

    if [[ "${TUNNEL_ACTION}" == "status" ]]; then
        if is_tunnel_active; then
            echo "🟢 Túnel OKE ativo em 127.0.0.1:${LOCAL_OKE_PORT} (socket: ${CONTROL_SOCKET})."
            exit 0
        else
            echo "🔴 Túnel OKE inativo."
            exit 1
        fi
    fi

    if [[ "${TUNNEL_ACTION}" == "stop" ]]; then
        if [[ -S "${CONTROL_SOCKET}" ]]; then
            ssh -S "${CONTROL_SOCKET}" -O exit dummy >/dev/null 2>&1 || true
            rm -f "${CONTROL_SOCKET}"
            echo "⏹️  Túnel OKE encerrado com sucesso."
        else
            echo "ℹ️  Nenhum túnel OKE ativo encontrado."
        fi
        exit 0
    fi

    if [[ "${TUNNEL_ACTION}" == "start" ]]; then
        if is_tunnel_active; then
            echo "⚡ Túnel OKE já está ativo em 127.0.0.1:${LOCAL_OKE_PORT} (socket: ${CONTROL_SOCKET})."
            exit 0
        fi
        # Limpar socket obsoleto caso a sessão anterior tenha expirado
        if [[ -S "${CONTROL_SOCKET}" ]]; then
            ssh -S "${CONTROL_SOCKET}" -O exit dummy >/dev/null 2>&1 || true
            rm -f "${CONTROL_SOCKET}"
        fi
    fi
fi

SSH_PUB_KEY="${SSH_KEY}.pub"

if [[ ! -f "${SSH_KEY}" ]]; then
    echo "❌ Erro: Chave privada SSH não encontrada em ${SSH_KEY}"
    exit 1
fi

if [[ ! -f "${SSH_PUB_KEY}" ]]; then
    echo "❌ Erro: Chave pública SSH não encontrada em ${SSH_PUB_KEY}"
    exit 1
fi

# Ajustar permissões da chave privada para 600 de forma defensiva
chmod 600 "${SSH_KEY}" 2>/dev/null || true

# Validar ferramentas essenciais no PATH
for cmd in terraform oci jq ssh; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        echo "❌ Erro: Comando '${cmd}' não está instalado ou não está no PATH."
        exit 1
    fi
done

# Diretório raiz do projeto Terraform
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "🔍 Consultando outputs do Terraform em ${ROOT_DIR}..."
BASTION_ID=$(terraform -chdir="${ROOT_DIR}" output -raw bastion_id 2>/dev/null || true)
if [[ -z "${BASTION_ID}" ]]; then
    echo "❌ Erro: Não foi possível obter o 'bastion_id' do Terraform. Verifique se executou 'terraform apply'."
    exit 1
fi

TARGET_IP=""
TARGET_PORT=22
SSH_USER="ubuntu"
MODE="ssh"

case "${TARGET}" in
    oke-api|kubeapi)
        RAW_ENDPOINT=$(terraform -chdir="${ROOT_DIR}" output -raw oke_private_endpoint 2>/dev/null || true)
        TARGET_IP="${RAW_ENDPOINT%%:*}"
        TARGET_PORT="${RAW_ENDPOINT##*:}"
        if [[ -z "${TARGET_PORT}" || "${TARGET_PORT}" == "${TARGET_IP}" ]]; then
            TARGET_PORT=6443
        fi
        MODE="tunnel"
        ;;
    worker)
        TARGET_IP=$(terraform -chdir="${ROOT_DIR}" output -json oke_worker_private_ips 2>/dev/null | jq -r '.[0] // empty' || true)
        SSH_USER="opc"
        ;;
    vpn)
        TARGET_IP=$(terraform -chdir="${ROOT_DIR}" output -raw vpn_private_ip 2>/dev/null || true)
        SSH_USER="ubuntu"
        ;;
    *)
        echo "❌ Alvo inválido: ${TARGET}. Alvos suportados: oke-api, worker, vpn."
        exit 1
        ;;
esac

if [[ -z "${TARGET_IP}" ]]; then
    echo "❌ Erro: Não foi possível obter o IP privado do alvo '${TARGET}'."
    exit 1
fi

echo "🎯 Alvo: ${TARGET} (${TARGET_IP}:${TARGET_PORT})"

# Obter token normalizado da chave pública local (tipo e base64) para comparação
LOCAL_PUB_TOKEN=$(awk '{print $1, $2}' "${SSH_PUB_KEY}")

# Função para criar uma nova sessão no Bastion
create_bastion_session() {
    local target_ip="$1"
    local target_port="$2"
    local session_name="pf-${TARGET}-${target_port}-$(date +%s)"
    echo "🚀 Criando nova sessão Port-Forwarding no Bastion (${target_ip}:${target_port})..." >&2
    local session_json
    session_json=$(oci bastion session create-port-forwarding \
        --bastion-id "${BASTION_ID}" \
        --display-name "${session_name}" \
        --ssh-public-key-file "${SSH_PUB_KEY}" \
        --target-private-ip "${target_ip}" \
        --target-port "${target_port}" \
        --session-ttl 10800)

    local new_id
    new_id=$(echo "${session_json}" | jq -r '.data.id')
    echo "✅ Sessão criada: ${new_id}" >&2

    echo "⏳ Aguardando a sessão do Bastion ficar ativa..." >&2
    while true; do
        local state
        state=$(oci bastion session get --session-id "${new_id}" --query 'data."lifecycle-state"' --raw-output 2>/dev/null || true)
        if [[ "${state}" == "ACTIVE" ]]; then
            echo "✨ Sessão ativa!" >&2
            break
        elif [[ "${state}" == "FAILED" || "${state}" == "DELETED" ]]; then
            echo "❌ Erro: A sessão do Bastion terminou com o estado: ${state}" >&2
            exit 1
        fi
        sleep 2
    done

    echo "⏳ Aguardando sincronização da chave SSH no cluster do Bastion (5s)..." >&2
    sleep 5

    echo "${new_id}"
}

# 1. Verificar se já existe uma sessão ACTIVE compatível para este IP e porta no Bastion
echo "🔍 Verificando sessões ativas no Bastion..."
ACTIVE_SESSIONS=$(oci bastion session list --bastion-id "${BASTION_ID}" --session-lifecycle-state ACTIVE 2>/dev/null || echo '{"data":[]}')
MATCHING_SESSION_IDS=$(echo "${ACTIVE_SESSIONS}" | jq -r \
    --arg ip "${TARGET_IP}" \
    --argjson port "${TARGET_PORT}" \
    '.data[]? | select(."target-resource-details"."target-resource-private-ip-address" == $ip and ."target-resource-details"."target-resource-port" == $port) | .id')

SESSION_ID=""
IS_REUSED_SESSION=0

for cand_id in ${MATCHING_SESSION_IDS}; do
    SESSION_PUB=$(oci bastion session get --session-id "${cand_id}" --query 'data."key-details"."public-key-content"' --raw-output 2>/dev/null || true)
    SESSION_PUB_TOKEN=$(echo "${SESSION_PUB}" | awk '{print $1, $2}')
    if [[ -n "${SESSION_PUB_TOKEN}" && "${SESSION_PUB_TOKEN}" == "${LOCAL_PUB_TOKEN}" ]]; then
        SESSION_ID="${cand_id}"
        IS_REUSED_SESSION=1
        echo "⚡ Sessão ativa compatível encontrada no Bastion: ${SESSION_ID} (Reaproveitando!)"
        break
    fi
done

if [[ -z "${SESSION_ID}" ]]; then
    SESSION_ID=$(create_bastion_session "${TARGET_IP}" "${TARGET_PORT}")
    IS_REUSED_SESSION=0
fi

# Função para resolver o host do Bastion
get_bastion_host() {
    local sess_id="$1"
    local raw_cmd
    raw_cmd=$(oci bastion session get --session-id "${sess_id}" --query 'data."ssh-metadata".command' --raw-output 2>/dev/null || true)
    if [[ -z "${raw_cmd}" || "${raw_cmd}" == "null" ]]; then
        echo ""
        return
    fi
    echo "${raw_cmd}" | awk '{print $NF}'
}

BASTION_USER_HOST=$(get_bastion_host "${SESSION_ID}")
if [[ -z "${BASTION_USER_HOST}" || "${BASTION_USER_HOST}" != *"@"* ]]; then
    echo "❌ Erro: Formato inesperado de host retornado pelo Bastion."
    exit 1
fi

# Modo Túnel para OKE Private API Endpoint (porta 6443)
warn_if_kubeconfig_uses_private_ip() {
    command -v kubectl >/dev/null 2>&1 || return 0
    local current_server current_cluster
    current_server=$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}' 2>/dev/null || true)
    if [[ "${current_server}" == "https://${TARGET_IP}:${TARGET_PORT}" ]]; then
        current_cluster=$(kubectl config view --minify -o jsonpath='{.clusters[0].name}' 2>/dev/null || true)
        if [[ -n "${current_cluster}" ]]; then
            echo "⚠️  Seu ~/.kube/config ainda aponta para ${current_server}."
            echo "💡 Para usar 'kubectl', 'helm' e 'k9s' diretamente pelo túnel, execute uma vez:"
            echo "   kubectl config set-cluster ${current_cluster} --server=https://127.0.0.1:${LOCAL_OKE_PORT}"
        fi
    fi
}

if [[ "${MODE}" == "tunnel" ]]; then
    if [[ "${TUNNEL_ACTION}" == "start" ]]; then
        echo "🟢 Iniciando túnel em background 127.0.0.1:${LOCAL_OKE_PORT} -> ${TARGET_IP}:${TARGET_PORT} (ControlMaster)..."
        MAX_TUNNEL_RETRIES=5
        STARTED=0

        for ((attempt=1; attempt<=MAX_TUNNEL_RETRIES; attempt++)); do
            rm -f "${CONTROL_SOCKET}"
            if ssh -f -N -M -S "${CONTROL_SOCKET}" \
                -i "${SSH_KEY}" \
                -o "IdentitiesOnly=yes" \
                -o "StrictHostKeyChecking=accept-new" \
                -o "UserKnownHostsFile=/dev/null" \
                -o "ConnectTimeout=10" \
                -o "ServerAliveInterval=30" \
                -o "ServerAliveCountMax=3" \
                -o "ExitOnForwardFailure=yes" \
                -o "BatchMode=yes" \
                -L "127.0.0.1:${LOCAL_OKE_PORT}:${TARGET_IP}:${TARGET_PORT}" \
                -p 22 "${BASTION_USER_HOST}" 2>/dev/null; then
                STARTED=1
                break
            fi
            if [[ "${attempt}" -lt "${MAX_TUNNEL_RETRIES}" ]]; then
                echo "⏳ Aguardando propagação da chave no Bastion... Tentativa ${attempt}/${MAX_TUNNEL_RETRIES}. Tentando novamente em 3s..."
                sleep 3
            fi
        done

        if [[ "${STARTED}" -ne 1 ]]; then
            echo "❌ Erro: Não foi possível iniciar o túnel em background após ${MAX_TUNNEL_RETRIES} tentativas."
            exit 1
        fi

        # Validar que a porta local está respondendo
        for _ in $(seq 1 10); do
            if is_tunnel_active; then
                echo "✅ Túnel OKE ativo em background (127.0.0.1:${LOCAL_OKE_PORT}, TTL até 3h)."
                warn_if_kubeconfig_uses_private_ip
                echo "💡 Use 'kubectl get nodes' (ou './scripts/oke-kubectl.sh get nodes') e './scripts/ssh-connect.sh oke-api stop' para encerrar."
                exit 0
            fi
            sleep 1
        done

        echo "❌ Erro: O túnel SSH subiu mas a porta 127.0.0.1:${LOCAL_OKE_PORT} não respondeu."
        exit 1
    fi

    # Modo foreground (padrão sem subcomando)
    echo "🟢 Abrindo túnel seguro 127.0.0.1:${LOCAL_OKE_PORT} -> ${TARGET_IP}:${TARGET_PORT} via Bastion..."
    warn_if_kubeconfig_uses_private_ip
    echo "💡 Em outro terminal, execute: kubectl get nodes (ou ./scripts/oke-kubectl.sh get nodes)"
    echo "⏹️  Pressione Ctrl+C para encerrar o túnel."

    MAX_TUNNEL_RETRIES=5
    for ((attempt=1; attempt<=MAX_TUNNEL_RETRIES; attempt++)); do
        set +e
        ssh -i "${SSH_KEY}" \
            -o "IdentitiesOnly=yes" \
            -o "StrictHostKeyChecking=accept-new" \
            -o "UserKnownHostsFile=/dev/null" \
            -o "ConnectTimeout=10" \
            -o "ServerAliveInterval=30" \
            -o "ServerAliveCountMax=3" \
            -o "ExitOnForwardFailure=yes" \
            -N -L "127.0.0.1:${LOCAL_OKE_PORT}:${TARGET_IP}:${TARGET_PORT}" \
            -p 22 "${BASTION_USER_HOST}"
        SSH_EXIT=$?
        set -e

        if [[ "${SSH_EXIT}" -eq 0 || "${SSH_EXIT}" -eq 130 ]]; then
            exit 0
        fi
        if [[ "${attempt}" -lt "${MAX_TUNNEL_RETRIES}" ]]; then
            echo "⏳ Aguardando propagação da chave no Bastion... Tentativa ${attempt}/${MAX_TUNNEL_RETRIES}. Tentando novamente em 3s..."
            sleep 3
        else
            echo "❌ Erro: Não foi possível estabelecer o túnel após ${MAX_TUNNEL_RETRIES} tentativas (exit=${SSH_EXIT})."
            exit "${SSH_EXIT}"
        fi
    done
fi

echo "🟢 Configurando túnel SSH seguro com ProxyCommand (usuário: ${SSH_USER})..."

PROXY_CMD="ssh -i ${SSH_KEY} -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -o LogLevel=ERROR -W %h:%p -p 22 ${BASTION_USER_HOST}"

SSH_BASE_ARGS=(
    -i "${SSH_KEY}"
    -o "IdentitiesOnly=yes"
    -o "StrictHostKeyChecking=accept-new"
    -o "UserKnownHostsFile=/dev/null"
    -o "ConnectTimeout=10"
    -o "ServerAliveInterval=30"
    -o "ServerAliveCountMax=3"
    -o "LogLevel=ERROR"
    -o "ProxyCommand=${PROXY_CMD}"
)

# 2. Testar conectividade com retry loop para absorver eventuais atrasos de propagação da chave
echo "🔍 Validando autenticação e conectividade com ${TARGET}..."
MAX_PROBE_RETRIES=5
PROBE_DELAY=3
CONNECTED=0

for ((attempt=1; attempt<=MAX_PROBE_RETRIES; attempt++)); do
    if ssh "${SSH_BASE_ARGS[@]}" -o BatchMode=yes "${SSH_USER}@${TARGET_IP}" "true" 2>/dev/null; then
        CONNECTED=1
        break
    fi
    echo "⏳ Chave em processo de autorização pelo Bastion... Tentativa ${attempt}/${MAX_PROBE_RETRIES}. Aguardando ${PROBE_DELAY}s..."
    sleep "${PROBE_DELAY}"
done

# Se a sessão reaproveitada falhou após os retries, invalida e recria uma sessão limpa
if [[ "${CONNECTED}" -ne 1 && "${IS_REUSED_SESSION}" -eq 1 ]]; then
    echo "⚠️ A sessão reaproveitada não respondeu à autenticação da chave. Criando uma sessão nova e limpa..."
    SESSION_ID=$(create_bastion_session "${TARGET_IP}" "${TARGET_PORT}")
    BASTION_USER_HOST=$(get_bastion_host "${SESSION_ID}")
    PROXY_CMD="ssh -i ${SSH_KEY} -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -o LogLevel=ERROR -W %h:%p -p 22 ${BASTION_USER_HOST}"
    SSH_BASE_ARGS=(
        -i "${SSH_KEY}"
        -o "IdentitiesOnly=yes"
        -o "StrictHostKeyChecking=accept-new"
        -o "UserKnownHostsFile=/dev/null"
        -o "ConnectTimeout=10"
        -o "ServerAliveInterval=30"
        -o "ServerAliveCountMax=3"
        -o "LogLevel=ERROR"
        -o "ProxyCommand=${PROXY_CMD}"
    )

    for ((attempt=1; attempt<=MAX_PROBE_RETRIES; attempt++)); do
        if ssh "${SSH_BASE_ARGS[@]}" -o BatchMode=yes "${SSH_USER}@${TARGET_IP}" "true" 2>/dev/null; then
            CONNECTED=1
            break
        fi
        echo "⏳ Aguardando autorização da chave na nova sessão... Tentativa ${attempt}/${MAX_PROBE_RETRIES}. Aguardando ${PROBE_DELAY}s..."
        sleep "${PROBE_DELAY}"
    done
fi

if [[ "${CONNECTED}" -ne 1 ]]; then
    echo "❌ Erro: Não foi possível autenticar via chave SSH após múltiplas tentativas."
    echo "💡 Verifique se sua chave pública está autorizada na instância de destino (${TARGET_IP})."
    exit 1
fi

echo "✅ Autenticação confirmada!"

# 3. Execução do comando ou início da sessão interativa
if [[ $# -gt 0 ]]; then
    echo "▶️ Executando comando remoto..."
    exec ssh "${SSH_BASE_ARGS[@]}" "${SSH_USER}@${TARGET_IP}" "$@"
else
    echo "✨ Sessão interativa iniciada em ${TARGET} (digite 'exit' para sair):"
    exec ssh "${SSH_BASE_ARGS[@]}" "${SSH_USER}@${TARGET_IP}"
fi
