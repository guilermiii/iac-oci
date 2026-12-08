variable "compartment_ocid" {
  type        = string
  description = "OCID do Compartment para a instância x86"
}

variable "availability_domain_name" {
  type        = string
  description = "Nome do Availability Domain para provisionamento da instância x86 e do Block Volume NFS"
}

variable "subnet_id" {
  type        = string
  description = "OCID da Subnet Privada (referência de CIDR para liberar SSH do Bastion e NFSv4 dos workers OKE)"
}

variable "public_subnet_id" {
  type        = string
  description = "OCID da Subnet Pública para alocação da instância VPN (com IP público efêmero)"
}

variable "ubuntu_x86_image_ocid" {
  type        = string
  description = "OCID da imagem oficial Ubuntu 24.04 LTS x86_64 para a instância Micro"
}

variable "ssh_public_key_value" {
  type        = string
  description = "Chave pública SSH injetada na instância"
}

variable "tag_vpn" {
  type        = string
  description = "Tag de identificação do projeto para a instância VPN (VpnManagement)"
}

variable "duckdns_token" {
  type        = string
  sensitive   = true
  description = "Token de autenticação da API DuckDNS (sigiloso)"
}

variable "duckdns_domain" {
  type        = string
  description = "Subdomínio DuckDNS para resolução dinâmica da VPN"
  default     = "guilermiii-vpn"
}

variable "boot_volume_size_in_gbs" {
  type        = number
  description = "Tamanho em GB do boot volume (50 GB)"
  default     = 50
}

variable "nfs_volume_size_in_gbs" {
  type        = number
  description = "Tamanho em GB do segundo disco (Block Volume) dedicado ao compartilhamento NFS privado (50 GB)"
  default     = 50
}
