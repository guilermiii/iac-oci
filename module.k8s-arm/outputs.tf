output "load_balancer_public_ip" {
  value       = oci_core_public_ip.lb_fixed_ip.ip_address
  description = "IP Público Fixo Reservado disponível para uso via spec.loadBalancerIP no OKE"
}

output "oke_cluster_id" {
  value       = oci_containerengine_cluster.oke.id
  description = "OCID do OKE Basic Cluster"
}

output "oke_kubernetes_version" {
  value       = oci_containerengine_cluster.oke.kubernetes_version
  description = "Versão do Kubernetes provisionada no OKE Basic Cluster"
}

output "oke_private_endpoint" {
  value       = try(oci_containerengine_cluster.oke.endpoints[0].private_endpoint, null)
  description = "Endpoint privado da API do Kubernetes no OKE (<ip>:6443)"
}

output "oke_node_pool_id" {
  value       = oci_containerengine_node_pool.arm_workers.id
  description = "OCID do Node Pool ARM Always Free"
}

output "oke_worker_private_ips" {
  value       = [for n in oci_containerengine_node_pool.arm_workers.nodes : n.private_ip]
  description = "Lista de IPs privados dos worker nodes ARM no OKE"
}
