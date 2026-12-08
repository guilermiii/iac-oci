# Módulo Cluster OKE (Always Free)
# Provisiona o OKE Basic Cluster (control plane gratuito, endpoint privado),
# 1 worker node ARM Ampere A1 Flex (2 OCPUs / 12 GB RAM / 50 GB Boot)
# e mantém o IP público fixo reservado para uso pelo OKE Cloud Controller Manager (CCM).

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 5.0.0"
    }
  }
}
