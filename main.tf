# Orquestração Principal da Infraestrutura OCI Always Free (Regras 2026)

# Módulo 1: OKE Basic Cluster (Control Plane Gratuito + 1 Worker ARM 2 OCPUs / 12 GB / 50 GB) + IP Fixo Reservado
module "blog_do_zeca" {
  source = "./module.k8s-arm"

  compartment_ocid         = var.compartment_ocid
  vcn_id                   = oci_core_vcn.main.id
  availability_domain_name = data.oci_identity_availability_domains.ads.availability_domains[0].name
  subnet_id                = oci_core_subnet.private_subnet.id
  oke_api_subnet_id        = oci_core_subnet.oke_api_subnet.id
  public_subnet_id         = oci_core_subnet.public_subnet.id
  ssh_public_key_value     = var.ssh_public_key_value
  tag_project              = var.tag_project_arm
  kubernetes_version       = var.oke_kubernetes_version
  arm_node_count           = 1
  arm_ocpus                = 2
  arm_memory_in_gbs        = 12
  boot_volume_size_in_gbs  = 50
}

# Módulo 2: Instância x86 Micro (VPN WireGuard + DuckDNS + Block Volume 50 GB para NFS privado)
module "x86" {
  count  = var.enable_x86_instances ? 1 : 0
  source = "./module.x86-instances"

  compartment_ocid         = var.compartment_ocid
  availability_domain_name = data.oci_identity_availability_domains.ads.availability_domains[0].name
  subnet_id                = oci_core_subnet.private_subnet.id
  public_subnet_id         = oci_core_subnet.public_subnet.id
  ubuntu_x86_image_ocid    = data.oci_core_images.ubuntu_x86.images[0].id
  ssh_public_key_value     = var.ssh_public_key_value
  tag_vpn                  = var.tag_project_vpn
  duckdns_domain           = var.duckdns_domain
  duckdns_token            = var.duckdns_token
  boot_volume_size_in_gbs  = 50
  nfs_volume_size_in_gbs   = 50
}
