variable "name" {
  description = "Container name, used as the hostname."
  type        = string
}

variable "node" {
  description = "Proxmox node the container is provisioned on."
  type        = string
}

variable "vm_id" {
  description = "Guest id. Null lets Proxmox assign one."
  type        = number
}

variable "pool_id" {
  description = "Resource pool the container joins. Null for none."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to the container."
  type        = list(string)
}

variable "description" {
  description = "Container description."
  type        = string
}

variable "template_file_id" {
  description = "OS template file id, for example local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst."
  type        = string
}

variable "os_type" {
  description = "Container OS type, for example debian or ubuntu. Defaults upstream to unmanaged."
  type        = string
}

variable "cores" {
  description = "Number of CPU cores."
  type        = number
}

variable "memory" {
  description = "Dedicated memory in MiB."
  type        = number
}

variable "datastore" {
  description = "Datastore holding the container rootfs."
  type        = string
}

variable "disk_size" {
  description = "Rootfs size in GiB."
  type        = number
}

variable "unprivileged" {
  description = "Run the container unprivileged."
  type        = bool
}

variable "start_on_boot" {
  description = "Start the container when the host boots."
  type        = bool
}

variable "bridge" {
  description = "Network bridge for the primary interface."
  type        = string
}

variable "interface_name" {
  description = "Name of the container network interface, for example eth0. Required by the provider."
  type        = string
}

variable "ssh_keys" {
  description = "Public keys authorised for root. Containers have no named-user account block."
  type        = list(string)
}

variable "nameservers" {
  description = "DNS servers configured on the container."
  type        = list(string)
}

variable "searchdomain" {
  description = "DNS search domain configured on the container."
  type        = string
}

variable "ipv4" {
  description = "IPv4 configuration. Null omits ip_config. Use address = \"dhcp\" for DHCP."
  type = object({
    address = string
    gateway = optional(string)
  })
}

variable "features" {
  description = "LXC feature flags. Null omits the features block; an unset attribute takes the provider default (false, no mount types)."
  type = object({
    nesting = optional(bool)
    keyctl  = optional(bool)
    fuse    = optional(bool)
    mknod   = optional(bool)
    mount   = optional(list(string))
  })
  default = null
}
