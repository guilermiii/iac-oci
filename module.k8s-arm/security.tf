# ==============================================================================
# Network Security Group: Endpoint Privado da API do OKE (10.0.3.0/28)
# ==============================================================================
resource "oci_core_network_security_group" "oke_api_nsg" {
  compartment_id = var.compartment_ocid
  vcn_id         = var.vcn_id
  display_name   = "nsg-oke-api-private"

  freeform_tags = {
    "Project" = var.tag_project
  }
}

# Ingress OKE API (6443): Workers OKE e sessões Port-Forwarding do OCI Bastion (Subnet Privada 10.0.2.0/24)
resource "oci_core_network_security_group_security_rule" "oke_api_ingress_6443" {
  network_security_group_id = oci_core_network_security_group.oke_api_nsg.id
  direction                 = "INGRESS"
  protocol                  = "6" # TCP
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.2.0/24"
  stateless                 = false

  tcp_options {
    destination_port_range {
      min = 6443
      max = 6443
    }
  }
}

# Ingress OKE Control Plane (12250): Comunicação interna Worker -> Control Plane OKE
resource "oci_core_network_security_group_security_rule" "oke_api_ingress_12250" {
  network_security_group_id = oci_core_network_security_group.oke_api_nsg.id
  direction                 = "INGRESS"
  protocol                  = "6" # TCP
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.2.0/24"
  stateless                 = false

  tcp_options {
    destination_port_range {
      min = 12250
      max = 12250
    }
  }
}

# Ingress ICMP Path MTU Discovery a partir da Subnet Privada
resource "oci_core_network_security_group_security_rule" "oke_api_ingress_icmp" {
  network_security_group_id = oci_core_network_security_group.oke_api_nsg.id
  direction                 = "INGRESS"
  protocol                  = "1" # ICMP
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.2.0/24"
  stateless                 = false

  icmp_options {
    type = 3
    code = 4
  }
}

# Egress OKE API: Comunicação com Workers (Kubelet 10250) e serviços OCI via Service Gateway
resource "oci_core_network_security_group_security_rule" "oke_api_egress_all" {
  network_security_group_id = oci_core_network_security_group.oke_api_nsg.id
  direction                 = "EGRESS"
  protocol                  = "all"
  destination_type          = "CIDR_BLOCK"
  destination               = "0.0.0.0/0"
  stateless                 = false
}

# ==============================================================================
# Network Security Group: Worker Node ARM do OKE (10.0.2.0/24)
# ==============================================================================
resource "oci_core_network_security_group" "k8s_nsg" {
  compartment_id = var.compartment_ocid
  vcn_id         = var.vcn_id
  display_name   = "nsg-blog-do-zeca-k8s"

  freeform_tags = {
    "Project" = var.tag_project
  }
}

# Ingress: NodePort Services (30000-32767) a partir da Subnet Pública (Load Balancer gerenciado pelo OKE)
resource "oci_core_network_security_group_security_rule" "ingress_nodeport_from_lb" {
  network_security_group_id = oci_core_network_security_group.k8s_nsg.id
  direction                 = "INGRESS"
  protocol                  = "6" # TCP
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.1.0/24"
  stateless                 = false

  tcp_options {
    destination_port_range {
      min = 30000
      max = 32767
    }
  }
}

# Ingress: kube-proxy Health Check (10256) a partir da Subnet Pública (Load Balancer gerenciado pelo OKE)
resource "oci_core_network_security_group_security_rule" "ingress_kubeproxy_hc_from_lb" {
  network_security_group_id = oci_core_network_security_group.k8s_nsg.id
  direction                 = "INGRESS"
  protocol                  = "6" # TCP
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.1.0/24"
  stateless                 = false

  tcp_options {
    destination_port_range {
      min = 10256
      max = 10256
    }
  }
}

# Ingress: Kubelet API (10250) a partir do Endpoint Privado do OKE (10.0.3.0/28)
resource "oci_core_network_security_group_security_rule" "ingress_kubelet_from_oke" {
  network_security_group_id = oci_core_network_security_group.k8s_nsg.id
  direction                 = "INGRESS"
  protocol                  = "6" # TCP
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.3.0/28"
  stateless                 = false

  tcp_options {
    destination_port_range {
      min = 10250
      max = 10250
    }
  }
}

# Ingress: Comunicação inter-nós e Flannel na Subnet Privada (10.0.2.0/24)
resource "oci_core_network_security_group_security_rule" "ingress_internal_private" {
  network_security_group_id = oci_core_network_security_group.k8s_nsg.id
  direction                 = "INGRESS"
  protocol                  = "all"
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.2.0/24"
  stateless                 = false
}

# Ingress: SSH (porta 22) restrito à Subnet Privada (OCI Bastion Service)
resource "oci_core_network_security_group_security_rule" "ingress_ssh_bastion" {
  network_security_group_id = oci_core_network_security_group.k8s_nsg.id
  direction                 = "INGRESS"
  protocol                  = "6" # TCP
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.2.0/24"
  stateless                 = false

  tcp_options {
    destination_port_range {
      min = 22
      max = 22
    }
  }
}

# Egress: Saída para NAT Gateway, Service Gateway, OKE API (10.0.3.0/28) e NFS na x86-vpn (10.0.1.0/24)
resource "oci_core_network_security_group_security_rule" "egress_all" {
  network_security_group_id = oci_core_network_security_group.k8s_nsg.id
  direction                 = "EGRESS"
  protocol                  = "all"
  destination_type          = "CIDR_BLOCK"
  destination               = "0.0.0.0/0"
  stateless                 = false
}
