locals {
  ssh_keys = [var.ssh_key]

  subnets = {
    "control-plane" = linode_vpc_subnet.control_plane.id
    "worker"        = linode_vpc_subnet.worker.id
  }

  control_plane_ids = [for k, v in var.nodes : linode_instance.this[k].id if v.segment == "control-plane"]
  worker_ids        = [for k, v in var.nodes : linode_instance.this[k].id if v.segment == "worker"]

  # The API rejects protocol ALL, so intra-cluster access is split per protocol.
  cluster_protocols = ["TCP", "UDP", "ICMP", "IPENCAP"]
  cluster_cidrs     = ["10.10.1.0/24", "10.10.2.0/24"]
}

# Account 1: Kubernetes cluster VPC.
resource "linode_vpc" "this" {
  label       = "vpc-kubernetes"
  region      = var.region
  description = "Kubernetes cluster VPC"
}

resource "linode_vpc_subnet" "control_plane" {
  vpc_id = linode_vpc.this.id
  label  = "subnet-control-plane"
  ipv4   = "10.10.1.0/24"
}

resource "linode_vpc_subnet" "worker" {
  vpc_id = linode_vpc.this.id
  label  = "subnet-worker"
  ipv4   = "10.10.2.0/24"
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
    subnet_id = local.subnets[each.value.segment]

    ipv4 {
      vpc     = each.value.ip
      nat_1_1 = "any"
    }
  }
}

# Control plane firewall: SSH, Tailscale, and intra-cluster traffic only.
resource "linode_firewall" "control_plane" {
  label           = "fw-control-plane"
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
    for_each = local.cluster_protocols

    content {
      label    = "cluster-${lower(inbound.value)}"
      action   = "ACCEPT"
      protocol = inbound.value
      ipv4     = local.cluster_cidrs
    }
  }

  linodes = local.control_plane_ids
}

# Worker firewall: same policy as control plane.
resource "linode_firewall" "worker" {
  label           = "fw-worker"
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
    for_each = local.cluster_protocols

    content {
      label    = "cluster-${lower(inbound.value)}"
      action   = "ACCEPT"
      protocol = inbound.value
      ipv4     = local.cluster_cidrs
    }
  }

  linodes = local.worker_ids
}

# Reads public IPv4 from the API, replaces the deprecated ip_address attribute.
data "linode_instance_networking" "this" {
  for_each = linode_instance.this

  linode_id = each.value.id
}
