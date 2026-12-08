variable "compartment_ocid" {
  type        = string
  description = "OCID do Compartment para os recursos do cluster OKE"
}

variable "vcn_id" {
  type        = string
  description = "OCID da VCN principal onde o cluster OKE será provisionado"
}

variable "availability_domain_name" {
  type        = string
  description = "Nome do Availability Domain para provisionamento do worker node ARM"
}

variable "subnet_id" {
  type        = string
  description = "OCID da Subnet Privada para alocação dos worker nodes ARM do OKE"
}

variable "oke_api_subnet_id" {
  type        = string
  description = "OCID da Subnet Privada dedicada ao Kubernetes API Endpoint do OKE"
}

variable "public_subnet_id" {
  type        = string
  description = "OCID da Subnet Pública utilizada pelo OKE CCM para provisionamento de Load Balancers"
}

variable "ssh_public_key_value" {
  type        = string
  description = "Chave pública SSH injetada no worker node do OKE"
}

variable "tag_project" {
  type        = string
  description = "Tag de identificação do projeto (ex: Cluster K8s)"
}

variable "kubernetes_version" {
  type        = string
  description = "Versão do Kubernetes no OKE (ex: v1.31.1). Deixe vazio para selecionar automaticamente a versão mais recente."
  default     = ""
}

variable "arm_node_count" {
  type        = number
  description = "Quantidade de worker nodes ARM no Node Pool (Always Free 2026: 1 nó de 2 OCPUs / 12 GB)"
  default     = 1
}

variable "arm_ocpus" {
  type        = number
  description = "Quantidade de OCPUs por worker node ARM A1 Flex (Always Free 2026: 2)"
  default     = 2
}

variable "arm_memory_in_gbs" {
  type        = number
  description = "Quantidade de memória RAM em GB por worker node ARM A1 Flex (Always Free 2026: 12)"
  default     = 12
}

variable "boot_volume_size_in_gbs" {
  type        = number
  description = "Tamanho em GB do boot volume do worker node ARM (50 GB)"
  default     = 50
}
