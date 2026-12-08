# ==============================================================================
# OKE Basic Cluster (Control Plane Gratuito Always Free + Endpoint Privado)
# ==============================================================================

data "oci_containerengine_cluster_option" "oke" {
  cluster_option_id = "all"
  compartment_id    = var.compartment_ocid
}

data "oci_containerengine_node_pool_option" "oke" {
  node_pool_option_id = "all"
  compartment_id      = var.compartment_ocid
}

locals {
  # Seleciona a versão fixada em variável ou, por padrão, a versão mais recente suportada pelo OKE
  k8s_version     = var.kubernetes_version != "" ? var.kubernetes_version : element(reverse(data.oci_containerengine_cluster_option.oke.kubernetes_versions), 0)
  k8s_version_num = trimprefix(local.k8s_version, "v")

  # Descobre dinamicamente a imagem Oracle Linux ARM64 (aarch64) otimizada para OKE (não-GPU)
  oke_arm_images = [
    for s in data.oci_containerengine_node_pool_option.oke.sources : s
    if s.source_type == "IMAGE" &&
    can(regex("Oracle-Linux-.*-aarch64-.*-OKE-${replace(local.k8s_version_num, ".", "\\.")}", s.source_name)) &&
    !can(regex("GPU", s.source_name))
  ]

  oke_arm_image_id = local.oke_arm_images[0].image_id
}

# Cluster OKE Basic (Control Plane gerenciado 100% gratuito na OCI)
resource "oci_containerengine_cluster" "oke" {
  compartment_id     = var.compartment_ocid
  kubernetes_version = local.k8s_version
  name               = "oke-blog-do-zeca"
  vcn_id             = var.vcn_id
  type               = "BASIC_CLUSTER"

  endpoint_config {
    is_public_ip_enabled = false
    subnet_id            = var.oke_api_subnet_id
    nsg_ids              = [oci_core_network_security_group.oke_api_nsg.id]
  }

  cluster_pod_network_options {
    cni_type = "FLANNEL_OVERLAY"
  }

  options {
    service_lb_subnet_ids = [var.public_subnet_id]

    kubernetes_network_config {
      pods_cidr     = "10.244.0.0/16"
      services_cidr = "10.96.0.0/16"
    }

    add_ons {
      is_kubernetes_dashboard_enabled = false
      is_tiller_enabled               = false
    }
  }

  lifecycle {
    ignore_changes = [kubernetes_version]
  }

  freeform_tags = {
    "Project" = var.tag_project
  }
}

# Node Pool ARM Ampere A1 Flex (1 nó x 2 OCPUs / 12 GB RAM / 50 GB Boot Volume = 100% Always Free 2026)
resource "oci_containerengine_node_pool" "arm_workers" {
  cluster_id         = oci_containerengine_cluster.oke.id
  compartment_id     = var.compartment_ocid
  kubernetes_version = local.k8s_version
  name               = "pool-arm-always-free"
  node_shape         = "VM.Standard.A1.Flex"

  node_shape_config {
    ocpus         = var.arm_ocpus
    memory_in_gbs = var.arm_memory_in_gbs
  }

  node_source_details {
    source_type             = "IMAGE"
    image_id                = local.oke_arm_image_id
    boot_volume_size_in_gbs = var.boot_volume_size_in_gbs
  }

  node_config_details {
    size    = var.arm_node_count
    nsg_ids = [oci_core_network_security_group.k8s_nsg.id]

    placement_configs {
      availability_domain = var.availability_domain_name
      subnet_id           = var.subnet_id
    }

    freeform_tags = {
      "Project" = var.tag_project
    }
  }

  initial_node_labels {
    key   = "tier"
    value = "always-free-arm"
  }

  ssh_public_key = var.ssh_public_key_value

  lifecycle {
    ignore_changes = [
      node_source_details[0].image_id,
      kubernetes_version,
      ssh_public_key,
    ]
  }

  freeform_tags = {
    "Project" = var.tag_project
  }
}
