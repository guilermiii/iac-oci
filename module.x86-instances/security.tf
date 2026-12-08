data "oci_core_subnet" "selected" {
  subnet_id = var.subnet_id
}

# ==============================================================================
# Network Security Group dedicado para a instância VPN WireGuard + NFS (Subnet Pública)
# ==============================================================================
resource "oci_core_network_security_group" "vpn_nsg" {
  compartment_id = var.compartment_ocid
  vcn_id         = data.oci_core_subnet.selected.vcn_id
  display_name   = "nsg-vpn-public"
}

# Ingress VPN: WireGuard porta UDP 51820 aberta para conexão client-to-site / on-premise
resource "oci_core_network_security_group_security_rule" "vpn_ingress_wireguard" {
  network_security_group_id = oci_core_network_security_group.vpn_nsg.id
  direction                 = "INGRESS"
  protocol                  = "17" # UDP
  source_type               = "CIDR_BLOCK"
  source                    = "0.0.0.0/0"
  stateless                 = false

  udp_options {
    destination_port_range {
      min = 51820
      max = 51820
    }
  }
}

# Ingress VPN: SSH (TCP 22) restrito ao OCI Bastion (Subnet Privada 10.0.2.0/24)
resource "oci_core_network_security_group_security_rule" "vpn_ingress_ssh_bastion" {
  network_security_group_id = oci_core_network_security_group.vpn_nsg.id
  direction                 = "INGRESS"
  protocol                  = "6" # TCP
  source_type               = "CIDR_BLOCK"
  source                    = data.oci_core_subnet.selected.cidr_block
  stateless                 = false

  tcp_options {
    destination_port_range {
      min = 22
      max = 22
    }
  }
}

# Ingress NFSv4 (TCP 2049): Restrito estritamente à Subnet Privada dos workers OKE (10.0.2.0/24)
resource "oci_core_network_security_group_security_rule" "vpn_ingress_nfs_from_oke" {
  network_security_group_id = oci_core_network_security_group.vpn_nsg.id
  direction                 = "INGRESS"
  protocol                  = "6" # TCP
  source_type               = "CIDR_BLOCK"
  source                    = data.oci_core_subnet.selected.cidr_block
  stateless                 = false

  tcp_options {
    destination_port_range {
      min = 2049
      max = 2049
    }
  }
}

# Egress VPN: Direto à Internet via Internet Gateway (updates DuckDNS e respostas VPN)
resource "oci_core_network_security_group_security_rule" "vpn_egress_all" {
  network_security_group_id = oci_core_network_security_group.vpn_nsg.id
  direction                 = "EGRESS"
  protocol                  = "all"
  destination_type          = "CIDR_BLOCK"
  destination               = "0.0.0.0/0"
  stateless                 = false
}
