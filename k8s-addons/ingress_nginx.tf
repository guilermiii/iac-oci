data "terraform_remote_state" "infra" {
  backend = "oci"

  config = {
    bucket              = "tf-state-lock-blog"
    namespace           = "gr2g4g6jibse"
    region              = "sa-saopaulo-1"
    key                 = "terraform.tfstate"
    auth                = var.auth
    config_file_profile = var.oci_config_profile
  }
}

locals {
  load_balancer_ip = var.load_balancer_ip != "" ? var.load_balancer_ip : data.terraform_remote_state.infra.outputs.load_balancer_public_ip

  lb_annotations = var.load_balancer_type == "nlb" ? {
    "oci.oraclecloud.com/load-balancer-type"                                  = "nlb"
    "oci-network-load-balancer.oraclecloud.com/security-list-management-mode" = "None"
    } : {
    "service.beta.kubernetes.io/oci-load-balancer-shape"                         = "flexible"
    "service.beta.kubernetes.io/oci-load-balancer-shape-flex-min"                = "10"
    "service.beta.kubernetes.io/oci-load-balancer-shape-flex-max"                = "10"
    "service.beta.kubernetes.io/oci-load-balancer-security-list-management-mode" = "None"
  }
}

resource "helm_release" "ingress_nginx" {
  name             = "ingress-nginx"
  repository       = "https://kubernetes.github.io/ingress-nginx"
  chart            = "ingress-nginx"
  version          = var.ingress_nginx_chart_version
  namespace        = "ingress-nginx"
  create_namespace = true
  atomic           = true
  timeout          = 300

  values = [
    yamlencode({
      controller = {
        replicaCount = var.ingress_nginx_replicas
        service = {
          type                  = "LoadBalancer"
          externalTrafficPolicy = "Cluster"
          loadBalancerIP        = local.load_balancer_ip
          annotations           = local.lb_annotations
        }
      }
    })
  ]
}
