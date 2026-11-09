output "nodes" {
  value = {
    for name, inst in linode_instance.this : name => {
      id        = inst.id
      segment   = var.nodes[name].segment
      public_ip = data.linode_instance_networking.this[name].ipv4[0].public[0].address
      vpc_ip    = var.nodes[name].ip
    }
  }
}

output "subnets" {
  value = {
    "control-plane" = linode_vpc_subnet.control_plane.id
    "worker"        = linode_vpc_subnet.worker.id
  }
}

output "ssh_config" {
  value = join("\n", [
    for name, inst in linode_instance.this :
    "Host ${name}\n  HostName ${data.linode_instance_networking.this[name].ipv4[0].public[0].address}\n  User root"
  ])
}
