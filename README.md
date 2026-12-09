# ☁️ OCI Always Free Infrastructure as Code (IaC) & GitOps

[![Terraform](https://img.shields.io/badge/Terraform-1.5+-623CE4?style=for-the-badge&logo=terraform&logoColor=white)](https://www.terraform.io/)
[![Oracle Cloud](https://img.shields.io/badge/Oracle_Cloud-OCI_Always_Free-F80000?style=for-the-badge&logo=oracle&logoColor=white)](https://www.oracle.com/cloud/)
[![GitHub Actions](https://img.shields.io/badge/GitHub_Actions-CI%2FCD-2088FF?style=for-the-badge&logo=githubactions&logoColor=white)](https://github.com/features/actions)
[![OKE](https://img.shields.io/badge/Kubernetes-OKE_Basic_ARM64-326CE5?style=for-the-badge&logo=kubernetes&logoColor=white)](https://www.oracle.com/cloud/cloud-native/container-engine-kubernetes/)
[![WireGuard](https://img.shields.io/badge/VPN-WireGuard_Hub-red?style=for-the-badge&logo=wireguard&logoColor=white)](#-hub-vpn-wireguard--servidor-nfs-privado)
[![Security](https://img.shields.io/badge/Security-OIDC_Token_Exchange-success?style=for-the-badge&logo=opensecurity&logoColor=white)](#-autenticação-federada-oidc-token-exchange)

Projeto modular de **Infrastructure as Code (IaC)** e esteira **GitOps/CI-CD** para provisionamento automatizado de uma arquitetura completa na **Oracle Cloud Infrastructure (OCI)**, 100% aderente às regras atualizadas do tier **Always Free (2026)**.

O projeto adota os mais elevados padrões de **segurança em nuvem**: autenticação sem chaves estáticas (*keyless*) via **OIDC Token Exchange**, **OKE Basic Cluster** com **control plane gratuito e endpoint privado**, segregação em subnets privadas com **Service Gateway + NAT Gateway**, acesso administrativo exclusivo via **OCI Bastion Service**, e controle de estado nativo com **state locking** em OCI Object Storage.

---

## 🏗️ Arquitetura da Solução

<p align="center">
  <a href="https://raw.githubusercontent.com/guilermiii/iac-oci/main/assets/architecture-dark-2026.svg" target="_blank" title="Clique na imagem para ampliar">
    <img src="assets/architecture-dark-2026.svg" alt="Arquitetura OCI Always Free 2026 com OKE Basic Cluster, Worker ARM64, x86-vpn com NFSv4 e GitOps OIDC" width="100%">
  </a>
</p>

<p align="center">
  <sub><i>Clique na imagem para ampliar.</i></sub>
</p>

### Orçamento de Recursos (Always Free 2026)

| Recurso | Alocação no Projeto | Limite Always Free | Custo |
| :--- | :--- | :--- | :--- |
| **OKE Control Plane** | `BASIC_CLUSTER` (endpoint privado) | Gratuito | **$0** |
| **Compute ARM (`VM.Standard.A1.Flex`)** | 1 worker node × **2 OCPUs / 12 GB RAM** | 2 OCPUs / 12 GB RAM | **$0** |
| **Compute x86 (`VM.Standard.E2.1.Micro`)** | 1 instância (`x86-vpn`: 1/8 OCPU / 1 GB RAM) | 2 instâncias Micro | **$0** |
| **Armazenamento (Boot + Block Volumes)** | 50 GB (Worker) + 50 GB (`x86-vpn`) + 50 GB (Volume NFS) = **150 GB** | 200 GB totais (50 GB livres) | **$0** |
| **Load Balancer + IP Reservado** | Gerenciado pelo OKE CCM (Flexible 10 Mbps ou NLB) + 1 IP Reservado | 1 LB Always Free | **$0** |
| **Rede e Acesso** | VCN, IGW, NAT GW, Service GW, OCI Bastion Service | Gratuitos | **$0** |

---

## ⚖️ Ingress Controller (`ingress-nginx`) & Load Balancer Custo Zero ($0) no OKE

O IP Público Fixo Reservado (`pip-blog-do-zeca-fixed`) é mantido pelo Terraform na stack raiz (`terraform.tfstate`) e exposto no output `load_balancer_public_ip`. O **`ingress-nginx`** (Deployment, IngressClass, RBAC e `Service` `LoadBalancer` já com o `selector` correto e annotations gratuitas) é declarado como código via **Terraform (`hashicorp/helm`)** na stack dedicada [`k8s-addons/`](k8s-addons/ingress_nginx.tf).

Essa separação em duas camadas mantém o state de addons Kubernetes (`k8s-addons.tfstate`) isolado da stack raiz de infraestrutura OCI — permitindo que o GitHub Actions execute `terraform apply` na infra sem depender de túnel privado para a API do OKE, enquanto `k8s-addons/` lê automaticamente o IP reservado via `terraform_remote_state`.

> [!WARNING]
> **Trava obrigatória de custo zero**: nunca provisione um `Service` `LoadBalancer` no OKE sem annotations de shape/tipo — o padrão do OKE CCM é `100Mbps`, que gera cobrança. A stack `k8s-addons/` aplica automaticamente as travas gratuitas para a opção escolhida (`nlb` ou `flexible`).

### Provisionamento declarativo via Terraform (`k8s-addons/`)

Com o túnel OKE ativo (`./scripts/ssh-connect.sh oke-api start`) e o `~/.kube/config` apontando para `https://127.0.0.1:6443`:

```bash
cd k8s-addons
terraform init

# Opção A (Padrão / Recomendada) — Network Load Balancer ($0, L4 TCP Passthrough, sem teto de 10 Mbps)
terraform apply

# Opção B (Alternativa) — Flexible Load Balancer (10 Mbps Always Free)
terraform apply -var="load_balancer_type=flexible"
```

> [!NOTE]
> Com `externalTrafficPolicy: Cluster`, o OCI CCM configura automaticamente o NLB sem preservação de IP de origem (SNAT via subnet pública `10.0.1.0/24`, compatível com a NSG `nsg-blog-do-zeca-k8s`) e dispensa a annotation `is-preserve-source` (aceita apenas quando `externalTrafficPolicy: Local`).

---

## 🔒 Hub VPN WireGuard & Servidor NFS Privado (`x86-vpn`)

A instância dedicada `x86-vpn` (`VM.Standard.E2.1.Micro`) acumula duas funções enxutas e isoladas:
1. **Hub WireGuard & DuckDNS**: interconecta dispositivos remotos (`10.200.0.0/24`) ao servidor on-premise com atualização dinâmica via cron (`/opt/duckdns/duck.sh`) e roteamento estritamente P2P (`wg0 <-> wg0`), sem rota para a VCN interna.
2. **Servidor NFS Privado para o OKE (Block Volume 50 GB)**: possui um segundo disco paravirtualizado de **50 GB** (`/dev/oracleoci/oraclevdb`) e regra na NSG `vpn_nsg` liberando **NFSv4 (TCP 2049)** exclusivamente para a subnet privada dos workers (`10.0.2.0/24`).

### Setup inicial do disco NFS na `x86-vpn` (executar 1 vez após `terraform apply`):
```bash
# 1. Conectar via Bastion
./scripts/ssh-connect.sh vpn

# 2. Formatar e montar o volume paravirtualizado de 50 GB
sudo mkfs.ext4 /dev/oracleoci/oraclevdb
sudo mkdir -p /srv/nfs/k8s
echo '/dev/oracleoci/oraclevdb /srv/nfs/k8s ext4 defaults,_netdev,nofail 0 2' | sudo tee -a /etc/fstab
sudo mount -a

# 3. Instalar e exportar NFSv4 exclusivamente para a subnet privada do OKE (10.0.2.0/24)
sudo apt-get update && sudo apt-get install -y nfs-kernel-server
echo '/srv/nfs/k8s 10.0.2.0/24(rw,sync,no_subtree_check,no_root_squash)' | sudo tee -a /etc/exports
sudo exportfs -ra && sudo systemctl enable --now nfs-kernel-server

# 4. Liberar e persistir TCP 2049 no iptables local para 10.0.2.0/24
sudo iptables -I INPUT 4 -s 10.0.2.0/24 -p tcp --dport 2049 -m comment --comment "nfs4-from-oke-private" -j ACCEPT
sudo netfilter-persistent save
```

---

## 🔐 Autenticação Federada: OIDC Token Exchange (Keyless CI/CD)

Este projeto adota **OpenID Connect (OIDC) Token Exchange** no GitHub Actions (`.github/workflows/main.yaml`), eliminando chaves `.pem` estáticas e emitindo tokens UPST de curta duração (60 minutos).

### Políticas IAM necessárias para o grupo `GithubActionsGroup`:
- `Allow group GithubActionsGroup to manage cluster-family in compartment <compartment>`
- `Allow group GithubActionsGroup to manage instance-family in compartment <compartment>`
- `Allow group GithubActionsGroup to manage volume-family in compartment <compartment>`
- `Allow group GithubActionsGroup to manage virtual-network-family in compartment <compartment>`
- `Allow group GithubActionsGroup to manage bastion-family in compartment <compartment>`

---

## 📁 Estrutura do Repositório

```text
oci-iac/
├── .github/
│   └── workflows/
│       └── main.yaml               # Pipeline CI/CD GitHub Actions com OIDC Token Exchange
├── k8s-addons/                     # Stack Terraform dedicada para addons K8s (state k8s-addons.tfstate)
│   ├── backend.tf                  # Backend nativo OCI Object Storage isolado para addons
│   ├── ingress_nginx.tf            # helm_release do ingress-nginx (NLB/Flexible Always Free + IP fixo)
│   ├── outputs.tf                  # Outputs da release ingress-nginx e IP do Load Balancer
│   ├── provider.tf                 # Provider hashicorp/helm conectado via túnel OCI Bastion
│   └── variables.tf                # Variáveis (load_balancer_type, chart version, replicas)
├── module.k8s-arm/                 # Módulo OKE Basic Cluster (ARM64 Always Free)
│   ├── load_balancer.tf            # IP Público Fixo Reservado para o OKE CCM
│   ├── main.tf                     # Entrypoint do módulo OKE
│   ├── oke.tf                      # OKE Basic Cluster + Node Pool ARM (1x 2 OCPU / 12GB / 50GB)
│   ├── outputs.tf                  # Outputs do cluster, endpoint privado, worker IPs e IP fixo
│   ├── security.tf                 # NSGs dedicados para API privada OKE e Worker Node
│   └── variables.tf                # Variáveis de entrada do módulo OKE
├── module.x86-instances/           # Módulo x86 Micro (VPN WireGuard + Block Volume NFS 50 GB)
│   ├── cli/
│   │   └── vpn.sh                  # Automação WireGuard Hub, geração de clientes e DuckDNS
│   ├── compute.tf                  # Instância x86-vpn + Block Volume 50 GB paravirtualizado
│   ├── main.tf                     # Entrypoint do módulo x86
│   ├── outputs.tf                  # IPs da VPN e detalhes do Block Volume NFS
│   ├── security.tf                 # NSG vpn_nsg (WireGuard UDP 51820, SSH Bastion, NFSv4 2049)
│   └── variables.tf                # Variáveis de entrada do módulo x86
├── scripts/
│   ├── oke-kubectl.sh              # Wrapper kubectl com auto-start do túnel OKE em background
│   └── ssh-connect.sh              # SSH (worker/vpn) e túnel OKE Private API (start/status/stop) via Bastion
├── backend.tf                      # Backend nativo OCI Object Storage com state locking
├── bastion.tf                      # OCI Bastion Service gerenciado (Always Free)
├── datasources.tf                  # Descoberta dinâmica de ADs, OCI Services e Ubuntu x86
├── main.tf                         # Orquestrador raiz invocando módulos de infraestrutura
├── network.tf                      # VCN, Subnets (Pública, Privada, OKE API), IGW, NAT e Service GW
├── outputs.tf                      # Outputs consolidados (OKE, kubeconfig, IP reservado, VPN/NFS)
├── provider.tf                     # Configuração do provedor OCI
├── terraform.tfvars.example        # Exemplo documentado de variáveis locais (sem segredos)
├── variables.tf                    # Declaração das variáveis do projeto
└── README.md                       # Documentação técnica do projeto
```

---

## 💻 Acesso Administrativo e `kubectl` via OCI Bastion

Nenhuma porta SSH (TCP 22) nem a API do Kubernetes (TCP 6443) são expostas para a internet. Todo acesso administrativo é intermediado pelo **OCI Bastion Service** através dos scripts [`scripts/ssh-connect.sh`](file:///home/guilermiii/github/oci-iac/scripts/ssh-connect.sh) e [`scripts/oke-kubectl.sh`](file:///home/guilermiii/github/oci-iac/scripts/oke-kubectl.sh):

```bash
# 1. Gerar kubeconfig do OKE e apontar o servidor para o túnel local (executar uma vez)
#    (o certificado TLS do OKE já inclui 127.0.0.1 no SAN, mantendo validação TLS completa)
$(terraform output -raw oke_kubeconfig_command)
kubectl config set-cluster "$(kubectl config view --minify -o jsonpath='{.clusters[0].name}')" \
  --server=https://127.0.0.1:6443

# 2. Subir o túnel em background e usar kubectl/helm/k9s normalmente
./scripts/ssh-connect.sh oke-api start    # sobe o túnel em background (TTL até 3h)
kubectl get nodes -o wide
kubectl get pods -A

# Alternativa: wrapper com auto-start do túnel em background (sem travar terminal)
./scripts/oke-kubectl.sh get nodes -o wide

# Dica: crie um alias no seu ~/.bashrc ou ~/.zshrc
# alias koke='/caminho/para/oci-iac/scripts/oke-kubectl.sh'

# 3. Gerenciar o túnel em background (ControlMaster)
./scripts/ssh-connect.sh oke-api status   # verifica se o túnel está ativo
./scripts/ssh-connect.sh oke-api stop     # encerra o túnel com segurança

# 4. Conectar via SSH ao Worker Node ARM do OKE (Oracle Linux 9.8 — usuário opc)
./scripts/ssh-connect.sh worker

# 5. Conectar via SSH à instância VPN / Servidor NFS (Ubuntu 24.04 — usuário ubuntu)
./scripts/ssh-connect.sh vpn
```

---

## 📄 Licença

Distribuído sob a licença MIT. Consulte `LICENSE` para mais informações.
