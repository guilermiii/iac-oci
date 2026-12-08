output "load_balancer_public_ip" {
  value       = module.blog_do_zeca.load_balancer_public_ip
  description = "IP Público Fixo Reservado disponível para reutilização via spec.loadBalancerIP no OKE"
}

output "oke_cluster_id" {
  value       = module.blog_do_zeca.oke_cluster_id
  description = "OCID do OKE Basic Cluster"
}

output "oke_kubernetes_version" {
  value       = module.blog_do_zeca.oke_kubernetes_version
  description = "Versão do Kubernetes provisionada no OKE Basic Cluster"
}

output "oke_private_endpoint" {
  value       = module.blog_do_zeca.oke_private_endpoint
  description = "Endpoint privado da API do Kubernetes no OKE (<ip>:6443)"
}

output "oke_node_pool_id" {
  value       = module.blog_do_zeca.oke_node_pool_id
  description = "OCID do Node Pool ARM Always Free"
}

output "oke_worker_private_ips" {
  value       = module.blog_do_zeca.oke_worker_private_ips
  description = "IPs privados dos worker nodes ARM do OKE"
}

output "oke_kubeconfig_command" {
  value       = "oci ce cluster create-kubeconfig --cluster-id ${module.blog_do_zeca.oke_cluster_id} --file $HOME/.kube/config --region ${var.region} --token-version 2.0.0 --kube-endpoint PRIVATE_ENDPOINT"
  description = "Comando OCI CLI para gerar o kubeconfig (use em conjunto com ./scripts/ssh-connect.sh oke-api)"
}

output "vpn_private_ip" {
  value       = var.enable_x86_instances ? module.x86[0].vpn_private_ip : null
  description = "IP Privado da instância x86 VPN Management / Servidor NFS"
}

output "vpn_public_ip" {
  value       = var.enable_x86_instances ? module.x86[0].vpn_public_ip : null
  description = "IP Público Efêmero da instância x86 VPN Management (DuckDNS WireGuard)"
}

output "vpn_nfs_volume_id" {
  value       = var.enable_x86_instances ? module.x86[0].vpn_nfs_volume_id : null
  description = "OCID do Block Volume de 50 GB anexado à instância x86-vpn para NFS"
}

output "vpn_nfs_device_path" {
  value       = var.enable_x86_instances ? module.x86[0].vpn_nfs_device_path : null
  description = "Caminho do dispositivo de bloco paravirtualizado na instância x86-vpn"
}

output "discovered_availability_domain" {
  value       = data.oci_identity_availability_domains.ads.availability_domains[0].name
  description = "Availability Domain selecionado automaticamente"
}

output "discovered_ubuntu_x86_image" {
  value       = data.oci_core_images.ubuntu_x86.images[0].display_name
  description = "Imagem Ubuntu 24.04 x86 selecionada automaticamente"
}

output "bastion_id" {
  value       = oci_bastion_bastion.bastion.id
  description = "OCID do OCI Bastion Service"
}

output "bastion_target_subnet_id" {
  value       = oci_bastion_bastion.bastion.target_subnet_id
  description = "OCID da Subnet Privada associada ao Bastion"
}
