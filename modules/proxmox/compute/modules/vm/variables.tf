variable "name" {
  description = "Virtual machine name."
  type        = string
}

variable "node" {
  description = "Proxmox node the virtual machine is provisioned on."
  type        = string
}

variable "vm_id" {
  description = "Guest id. Null lets Proxmox assign one."
  type        = number
}

variable "pool_id" {
  description = "Resource pool the virtual machine joins. Null for none."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to the virtual machine."
  type        = list(string)
}

variable "description" {
  description = "Virtual machine description."
  type        = string
}

variable "template_id" {
  description = "Guest id of the template to clone."
  type        = number
}

variable "cores" {
  description = "Number of CPU cores."
  type        = number
}

variable "cpu_type" {
  description = "QEMU CPU type."
  type        = string
}

variable "memory" {
  description = "Dedicated memory in MiB."
  type        = number
}

variable "datastore" {
  description = "Datastore holding the disk and the cloud-init drive."
  type        = string
}

variable "disk_size" {
  description = "Disk size in GiB. Null keeps the size inherited from the template."
  type        = number
}

variable "disk_interface" {
  description = "Disk interface, for example scsi0 or virtio0."
  type        = string
}

variable "agent" {
  description = "Whether the QEMU guest agent is enabled."
  type        = bool
}

variable "stop_on_destroy" {
  description = "Stop rather than shut down the guest on destroy."
  type        = bool
}

variable "bridge" {
  description = "Network bridge for the primary interface."
  type        = string
}

variable "username" {
  description = "Cloud-init user account name. Null is allowed: the user_account block is still emitted whenever ssh_keys is non-empty, so keys reach the image's default user."
  type        = string
}

variable "ssh_keys" {
  description = "Public keys authorised for the cloud-init user."
  type        = list(string)
}

variable "nameservers" {
  description = "DNS servers pushed via cloud-init."
  type        = list(string)
}

variable "searchdomain" {
  description = "DNS search domain pushed via cloud-init."
  type        = string
}

variable "ipv4" {
  description = "IPv4 configuration. Null omits ip_config. Use address = \"dhcp\" for DHCP."
  type = object({
    address = string
    gateway = optional(string)
  })
}

variable "cloud_init_file_id" {
  description = "File id of a cloud-init snippet to attach as user data. Null omits it."
  type        = string
  default     = null
}
