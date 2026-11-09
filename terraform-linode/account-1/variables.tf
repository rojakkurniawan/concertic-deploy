variable "token" {
  type      = string
  sensitive = true
}

variable "region" {
  type    = string
  default = "sg-sin-2"
}

variable "image" {
  type    = string
  default = "linode/ubuntu26.04"
}

# Required, the node has no root password.
variable "ssh_key" {
  type = string

  validation {
    condition     = length(trimspace(var.ssh_key)) > 0
    error_message = "ssh_key must be set, otherwise the node cannot be accessed."
  }
}

# segment = "control-plane" (10.10.1.0/24) or "worker" (10.10.2.0/24)
variable "nodes" {
  type = map(object({
    type    = string
    segment = string
    ip      = string
    tags    = list(string)
  }))
}
