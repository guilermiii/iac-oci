variable "kubeconfig_path" {
  type        = string
  description = "Caminho do kubeconfig apontando para o túnel local do OKE (ex: ~/.kube/config)"
  default     = "~/.kube/config"
}

variable "auth" {
  type        = string
  description = "Tipo de autenticação OCI usado na leitura do terraform_remote_state da infra principal"
  default     = "SecurityToken"
}

variable "oci_config_profile" {
  type        = string
  description = "Perfil configurado em ~/.oci/config para leitura do terraform_remote_state"
  default     = "DEFAULT"
}

variable "load_balancer_type" {
  type        = string
  description = "Tipo do Load Balancer Always Free provisionado pelo OKE CCM: 'nlb' (Opção A - Recomendada) ou 'flexible' (Opção B - 10 Mbps)"
  default     = "nlb"

  validation {
    condition     = contains(["nlb", "flexible"], var.load_balancer_type)
    error_message = "load_balancer_type deve ser 'nlb' (Network Load Balancer Always Free) ou 'flexible' (Flexible Load Balancer 10 Mbps Always Free)."
  }
}

variable "load_balancer_ip" {
  type        = string
  description = "IP Público Fixo Reservado (opcional). Quando vazio, lê automaticamente o output load_balancer_public_ip do state principal."
  default     = ""
}

variable "ingress_nginx_chart_version" {
  type        = string
  description = "Versão pinada do Helm chart ingress-nginx"
  default     = "4.15.1"
}

variable "ingress_nginx_replicas" {
  type        = number
  description = "Número de réplicas do ingress-nginx-controller"
  default     = 1
}
