output "nodes" {
  value = {
    for name, inst in linode_instance.this : name => {
      id        = inst.id
      public_ip = data.linode_instance_networking.this[name].ipv4[0].public[0].address
      vpc_ip    = var.nodes[name].ip
    }
  }
}

output "subnet_id" {
  value = linode_vpc_subnet.services.id
}

output "ssh_config" {
  value = join("\n", [
    for name, inst in linode_instance.this :
    "Host ${name}\n  HostName ${data.linode_instance_networking.this[name].ipv4[0].public[0].address}\n  User root"
  ])
}
