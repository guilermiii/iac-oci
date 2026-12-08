output "vpn_private_ip" {
  value       = oci_core_instance.vpn.private_ip
  description = "IP Privado da instância x86 VPN Management / Servidor NFS"
}

output "vpn_public_ip" {
  value       = oci_core_instance.vpn.public_ip
  description = "IP Público Efêmero da instância x86 VPN Management (DuckDNS WireGuard)"
}

output "vpn_id" {
  value       = oci_core_instance.vpn.id
  description = "OCID da instância x86 VPN Management"
}

output "vpn_nfs_volume_id" {
  value       = oci_core_volume.vpn_nfs_data.id
  description = "OCID do Block Volume de 50 GB anexado à instância x86-vpn para NFS"
}

output "vpn_nfs_device_path" {
  value       = oci_core_volume_attachment.vpn_nfs_data_attachment.device
  description = "Caminho do dispositivo de bloco paravirtualizado na instância x86-vpn"
}
