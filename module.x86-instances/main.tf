# Módulo Instância x86 (Always Free)
# Responsável pelo provisionamento da instância x86 VM.Standard.E2.1.Micro
# dedicada a VPN WireGuard + DuckDNS e ao servidor NFS privado (Block Volume 50 GB)
# para volumes persistentes do cluster OKE.

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 5.0.0"
    }
  }
}
