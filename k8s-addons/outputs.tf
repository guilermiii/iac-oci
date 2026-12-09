output "ingress_nginx_namespace" {
  value       = helm_release.ingress_nginx.namespace
  description = "Namespace onde o ingress-nginx foi instalado"
}

output "ingress_nginx_chart_version" {
  value       = helm_release.ingress_nginx.version
  description = "Versão do Helm chart ingress-nginx instalada"
}

output "ingress_nginx_load_balancer_type" {
  value       = var.load_balancer_type
  description = "Tipo do Load Balancer Always Free configurado (nlb ou flexible)"
}

output "ingress_nginx_load_balancer_ip" {
  value       = local.load_balancer_ip
  description = "IP Público Fixo Reservado associado ao Service LoadBalancer do ingress-nginx"
}
