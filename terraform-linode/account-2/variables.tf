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

# role = "service" (data/broker) or "headscale" (control server).
variable "nodes" {
  type = map(object({
    type = string
    ip   = string
    tags = list(string)
    role = optional(string, "service")
  }))
}
