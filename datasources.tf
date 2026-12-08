# ==============================================================================
# Data Sources: Descoberta Automática de Recursos da Região (OCI Always Free)
# ==============================================================================

# Consulta os Availability Domains disponíveis na região informada
data "oci_identity_availability_domains" "ads" {
  compartment_id = var.compartment_ocid
}

# Consulta o CIDR de todos os serviços da OCI na região (para o Service Gateway do OKE)
data "oci_core_services" "all_oci_services" {
  filter {
    name   = "name"
    values = ["All .* Services In Oracle Services Network"]
    regex  = true
  }
}

# Consulta a imagem oficial mais recente do Ubuntu 24.04 LTS para x86 (Micro E2.1 - VPN)
data "oci_core_images" "ubuntu_x86" {
  compartment_id           = var.compartment_ocid
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "24.04"
  shape                    = "VM.Standard.E2.1.Micro"
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}
