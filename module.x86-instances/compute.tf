# Instância x86 Micro: VPN Management (WireGuard Hub + DuckDNS + Servidor NFS privado)
resource "oci_core_instance" "vpn" {
  compartment_id      = var.compartment_ocid
  availability_domain = var.availability_domain_name
  display_name        = "x86-vpn"
  shape               = "VM.Standard.E2.1.Micro"

  source_details {
    source_type             = "image"
    source_id               = var.ubuntu_x86_image_ocid
    boot_volume_size_in_gbs = var.boot_volume_size_in_gbs
  }

  create_vnic_details {
    subnet_id        = var.public_subnet_id
    assign_public_ip = true
    hostname_label   = "vpn"
    nsg_ids          = [oci_core_network_security_group.vpn_nsg.id]
  }

  metadata = {
    ssh_authorized_keys = var.ssh_public_key_value
    user_data           = base64encode(replace(replace(file("${path.module}/cli/vpn.sh"), "__DUCKDNS_DOMAIN__", var.duckdns_domain), "__DUCKDNS_TOKEN__", var.duckdns_token))
  }

  lifecycle {
    ignore_changes = [metadata, source_details[0].source_id]
  }

  freeform_tags = {
    "Project" = var.tag_vpn
  }
}

# Block Volume dedicado (50 GB Always Free) para compartilhamento NFS privado com o OKE
resource "oci_core_volume" "vpn_nfs_data" {
  compartment_id      = var.compartment_ocid
  availability_domain = var.availability_domain_name
  display_name        = "vol-x86-vpn-nfs-data"
  size_in_gbs         = var.nfs_volume_size_in_gbs
  vpus_per_gb         = 10 # Balanced (Always Free)

  freeform_tags = {
    "Project" = var.tag_vpn
    "Role"    = "nfs-storage"
  }
}

# Anexação Paravirtualizada do Volume NFS à instância x86-vpn (dispensa configuração iSCSI manual)
resource "oci_core_volume_attachment" "vpn_nfs_data_attachment" {
  attachment_type = "paravirtualized"
  instance_id     = oci_core_instance.vpn.id
  volume_id       = oci_core_volume.vpn_nfs_data.id
  display_name    = "attach-x86-vpn-nfs-data"
  device          = "/dev/oracleoci/oraclevdb"
}
