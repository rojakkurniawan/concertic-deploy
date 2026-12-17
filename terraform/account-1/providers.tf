terraform {
  required_version = "1.17.1"

  required_providers {
    linode = {
      source  = "linode/linode"
      version = "4.9.0"
    }
  }
}

# Token account 1. Proxy is read from the HTTPS_PROXY env var.
provider "linode" {
  token = var.token
}
