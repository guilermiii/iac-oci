# ==============================================================================
# IP Público Fixo Reservado (Always Free)
# ==============================================================================
# O Load Balancer (Flexible 10 Mbps ou NLB — ambos $0 no Always Free) é gerenciado
# automaticamente pelo OCI Cloud Controller Manager (CCM) do OKE via Service LoadBalancer,
# reutilizando este IP público fixo reservado através do campo `spec.loadBalancerIP`.

resource "oci_core_public_ip" "lb_fixed_ip" {
  compartment_id = var.compartment_ocid
  lifetime       = "RESERVED"
  display_name   = "pip-blog-do-zeca-fixed"

  lifecycle {
    ignore_changes = [private_ip_id]
  }

  freeform_tags = {
    "Project" = var.tag_project
  }
}
