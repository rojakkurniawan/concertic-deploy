locals {
  ssh_keys = [var.ssh_key]

  service_ids   = [for k, v in var.nodes : linode_instance.this[k].id if v.role == "service"]
  headscale_ids = [for k, v in var.nodes : linode_instance.this[k].id if v.role == "headscale"]

  # The API rejects protocol ALL, so intra-subnet access is split per protocol.
  internal_protocols = ["TCP", "UDP", "ICMP", "IPENCAP"]
  internal_cidrs     = ["10.10.3.0/24"]
}

# Account 2: support services VPC.
resource "linode_vpc" "this" {
  label       = "vpc-services"
  region      = var.region
  description = "Support services VPC"
}

resource "linode_vpc_subnet" "services" {
  vpc_id = linode_vpc.this.id
  label  = "subnet-services"
  ipv4   = "10.10.3.0/24"
}

resource "linode_instance" "this" {
  for_each = var.nodes

  label  = each.key
  region = var.region
  type   = each.value.type
  image  = var.image
  tags   = each.value.tags

  authorized_keys = local.ssh_keys

  interface {
    purpose   = "vpc"
    primary   = true
    subnet_id = linode_vpc_subnet.services.id

    ipv4 {
      vpc     = each.value.ip
      nat_1_1 = "any"
    }
  }
}

# Service firewall: SSH, Tailscale, and intra-subnet traffic only.
# Database ports stay closed here and are restricted to tailscale0 inside the OS.
resource "linode_firewall" "service" {
  label           = "fw-service"
  inbound_policy  = "DROP"
  outbound_policy = "ACCEPT"

  inbound {
    label    = "ssh"
    action   = "ACCEPT"
    protocol = "TCP"
    ports    = "22"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  inbound {
    label    = "tailscale-wireguard"
    action   = "ACCEPT"
    protocol = "UDP"
    ports    = "41641"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  dynamic "inbound" {
    for_each = local.internal_protocols

    content {
      label    = "internal-${lower(inbound.value)}"
      action   = "ACCEPT"
      protocol = inbound.value
      ipv4     = local.internal_cidrs
    }
  }

  linodes = local.service_ids
}

# Headscale firewall: adds control API, DERP relay, and STUN on top of service rules.
resource "linode_firewall" "headscale" {
  label           = "fw-headscale"
  inbound_policy  = "DROP"
  outbound_policy = "ACCEPT"

  inbound {
    label    = "ssh"
    action   = "ACCEPT"
    protocol = "TCP"
    ports    = "22"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  inbound {
    label    = "headscale-api"
    action   = "ACCEPT"
    protocol = "TCP"
    ports    = "443"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  inbound {
    label    = "stun"
    action   = "ACCEPT"
    protocol = "UDP"
    ports    = "3478"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  inbound {
    label    = "tailscale-wireguard"
    action   = "ACCEPT"
    protocol = "UDP"
    ports    = "41641"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  dynamic "inbound" {
    for_each = local.internal_protocols

    content {
      label    = "internal-${lower(inbound.value)}"
      action   = "ACCEPT"
      protocol = inbound.value
      ipv4     = local.internal_cidrs
    }
  }

  linodes = local.headscale_ids
}

# Reads public IPv4 from the API, replaces the deprecated ip_address attribute.
data "linode_instance_networking" "this" {
  for_each = linode_instance.this

  linode_id = each.value.id
}
