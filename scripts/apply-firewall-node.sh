#!/usr/bin/env bash
# ==============================================================================
# Script de Aplicação de Regras de Firewall (iptables + netfilter-persistent)
# Aplicável nos nós Kubernetes: Control Plane e Worker
# ==============================================================================

set -euo pipefail

echo "=========================================================="
echo "Iniciando aplicação de regras de firewall em $(hostname)..."
echo "=========================================================="

# 1. Backup defensivo de /etc/iptables/rules.v4
BACKUP_FILE="/etc/iptables/rules.v4.bak_$(date +%Y%m%d_%H%M%S)"
echo "==> 1. Fazendo backup para ${BACKUP_FILE}..."
sudo cp /etc/iptables/rules.v4 "${BACKUP_FILE}"

# 2. Ajuste cirúrgico das regras ativas em memória
echo "==> 2. Atualizando regras ativas em memória no iptables..."
# Remover regra ampla anterior se existir (10.0.0.0/16)
while sudo iptables -D INPUT -s 10.0.0.0/16 -j ACCEPT 2>/dev/null; do
    echo "    Removida regra antiga ampla -s 10.0.0.0/16 -j ACCEPT"
done

# Garantir Pod Network (10.244.0.0/16)
if ! sudo iptables -C INPUT -s 10.244.0.0/16 -j ACCEPT 2>/dev/null; then
    sudo iptables -I INPUT 5 -s 10.244.0.0/16 -j ACCEPT
    echo "    Adicionada regra para Pod Network 10.244.0.0/16"
fi

# Regra: Métricas Prometheus, Node Exporter e Control Plane restritas à Subnet Privada (10.0.2.0/24)
if ! sudo iptables -C INPUT -p tcp -s 10.0.2.0/24 -m multiport --dports 9100,10249,10250,10257,10259 -m comment --comment "prometheus-node-exporter-controlplane-private" -j ACCEPT 2>/dev/null; then
    sudo iptables -I INPUT 6 -p tcp -s 10.0.2.0/24 -m multiport --dports 9100,10249,10250,10257,10259 -m comment --comment "prometheus-node-exporter-controlplane-private" -j ACCEPT
    echo "    Adicionada regra para portas 9100,10249,10250,10257,10259 a partir de 10.0.2.0/24"
fi

# Regra: K8s API Server (6443) na Subnet Privada
if ! sudo iptables -C INPUT -p tcp -s 10.0.2.0/24 --dport 6443 -m comment --comment "k8s-apiserver" -j ACCEPT 2>/dev/null; then
    sudo iptables -I INPUT 7 -p tcp -s 10.0.2.0/24 --dport 6443 -m comment --comment "k8s-apiserver" -j ACCEPT
    echo "    Adicionada regra para API Server (6443) a partir de 10.0.2.0/24"
fi

# Regra: Flannel VXLAN (8472/udp) na Subnet Privada
if ! sudo iptables -C INPUT -p udp -s 10.0.2.0/24 --dport 8472 -m comment --comment "flannel-vxlan" -j ACCEPT 2>/dev/null; then
    sudo iptables -I INPUT 8 -p udp -s 10.0.2.0/24 --dport 8472 -m comment --comment "flannel-vxlan" -j ACCEPT
    echo "    Adicionada regra para Flannel VXLAN (8472/udp) a partir de 10.0.2.0/24"
fi

# Regra: etcd (2379,2380) na Subnet Privada
if ! sudo iptables -C INPUT -p tcp -s 10.0.2.0/24 -m multiport --dports 2379,2380 -m comment --comment "etcd" -j ACCEPT 2>/dev/null; then
    sudo iptables -I INPUT 9 -p tcp -s 10.0.2.0/24 -m multiport --dports 2379,2380 -m comment --comment "etcd" -j ACCEPT
    echo "    Adicionada regra para etcd (2379,2380) a partir de 10.0.2.0/24"
fi

# Regra: NodePorts internos (30000:32767) na Subnet Privada
if ! sudo iptables -C INPUT -p tcp -s 10.0.2.0/24 --dport 30000:32767 -m comment --comment "k8s-nodeports-internal" -j ACCEPT 2>/dev/null; then
    sudo iptables -I INPUT 10 -p tcp -s 10.0.2.0/24 --dport 30000:32767 -m comment --comment "k8s-nodeports-internal" -j ACCEPT
    echo "    Adicionada regra para NodePorts internos a partir de 10.0.2.0/24"
fi

# Regra: Load Balancer (Subnet Pública 10.0.1.0/24) estritamente restrito a HTTP, HTTPS e NodePorts
if ! sudo iptables -C INPUT -p tcp -s 10.0.1.0/24 -m multiport --dports 80,443,30000:32767 -m comment --comment "lb-ingress" -j ACCEPT 2>/dev/null; then
    sudo iptables -I INPUT 11 -p tcp -s 10.0.1.0/24 -m multiport --dports 80,443,30000:32767 -m comment --comment "lb-ingress" -j ACCEPT
    echo "    Adicionada regra para Load Balancer (80,443,30000-32767) a partir de 10.0.1.0/24"
fi

# 3. Escrever configuração limpa e persistente em /etc/iptables/rules.v4
echo "==> 3. Escrevendo /etc/iptables/rules.v4 persistente..."
cat << 'EOF' | sudo tee /etc/iptables/rules.v4
# Persistent iptables rules for Kubernetes Node (Blog do Zeca)
*filter
:INPUT ACCEPT [0:0]
:FORWARD ACCEPT [0:0]
:OUTPUT ACCEPT [0:0]
:InstanceServices - [0:0]
-A INPUT -m state --state RELATED,ESTABLISHED -j ACCEPT
-A INPUT -p icmp -j ACCEPT
-A INPUT -i lo -j ACCEPT
-A INPUT -p tcp -m state --state NEW -m tcp --dport 22 -j ACCEPT
-A INPUT -s 10.244.0.0/16 -j ACCEPT
-A INPUT -s 10.0.2.0/24 -p tcp -m multiport --dports 9100,10249,10250,10257,10259 -m comment --comment "prometheus-node-exporter-controlplane-private" -j ACCEPT
-A INPUT -s 10.0.2.0/24 -p tcp --dport 6443 -m comment --comment "k8s-apiserver" -j ACCEPT
-A INPUT -s 10.0.2.0/24 -p udp --dport 8472 -m comment --comment "flannel-vxlan" -j ACCEPT
-A INPUT -s 10.0.2.0/24 -p tcp -m multiport --dports 2379,2380 -m comment --comment "etcd" -j ACCEPT
-A INPUT -s 10.0.2.0/24 -p tcp --dport 30000:32767 -m comment --comment "k8s-nodeports-internal" -j ACCEPT
-A INPUT -s 10.0.1.0/24 -p tcp -m multiport --dports 80,443,30000:32767 -m comment --comment "lb-ingress" -j ACCEPT
-A INPUT -j REJECT --reject-with icmp-host-prohibited
-A FORWARD -j ACCEPT
-A FORWARD -j REJECT --reject-with icmp-host-prohibited
-A OUTPUT -d 169.254.0.0/16 -j InstanceServices
-A InstanceServices -d 169.254.0.2/32 -p tcp -m owner --uid-owner 0 -m tcp --dport 3260 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.2.0/24 -p tcp -m owner --uid-owner 0 -m tcp --dport 3260 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.4.0/24 -p tcp -m owner --uid-owner 0 -m tcp --dport 3260 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.5.0/24 -p tcp -m owner --uid-owner 0 -m tcp --dport 3260 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.0.2/32 -p tcp -m tcp --dport 80 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.169.254/32 -p udp -m udp --dport 53 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.169.254/32 -p tcp -m tcp --dport 53 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.0.3/32 -p tcp -m owner --uid-owner 0 -m tcp --dport 80 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.0.4/32 -p tcp -m tcp --dport 80 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.169.254/32 -p tcp -m tcp --dport 80 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.169.254/32 -p udp -m udp --dport 67 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.169.254/32 -p udp -m udp --dport 69 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.169.254/32 -p udp -m udp --dport 123 -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j ACCEPT
-A InstanceServices -d 169.254.0.0/16 -p tcp -m tcp -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j REJECT --reject-with tcp-reset
-A InstanceServices -d 169.254.0.0/16 -p udp -m udp -m comment --comment "See the Oracle-Provided Images section in the Oracle Cloud Infrastructure documentation for security impact of modifying or removing this rule" -j REJECT --reject-with icmp-port-unreachable
COMMIT
EOF

# 4. Validar e habilitar netfilter-persistent
echo "==> 4. Validando serviço netfilter-persistent..."
sudo systemctl enable netfilter-persistent

echo "=========================================================="
echo "✅ Firewall atualizado e persistido com sucesso em $(hostname)!"
echo "=========================================================="
