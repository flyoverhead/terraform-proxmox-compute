variable "config_file" {
  description = "The configuration yaml file path or filename."
  type        = string
  default     = "terraform.yml"
}

variable "def_cores" {
  description = "Default number of CPU cores assigned to a guest when set in neither general_settings nor the entity."
  type        = number
  default     = 2

  validation {
    condition     = var.def_cores > 0
    error_message = <<-EOM
    ***********************************************************************
    <def_cores>: must be a positive integer, got ${var.def_cores}
    ***********************************************************************
    EOM
  }
}

variable "def_memory" {
  description = "Default dedicated memory in MiB assigned to a guest."
  type        = number
  default     = 2048

  validation {
    condition     = var.def_memory > 0
    error_message = <<-EOM
    ***********************************************************************
    <def_memory>: must be a positive integer, got ${var.def_memory}
    ***********************************************************************
    EOM
  }
}

variable "def_disk_size" {
  description = "Default disk size in GiB assigned to a guest. Null, the default, means no size is imposed: a cloned virtual machine keeps its template's disk and a container takes the provider's own rootfs default. Set a number only to override deliberately — Proxmox cannot shrink a disk, so a default here can turn into an apply failure or an unwanted second disk on a clone."
  type        = number
  default     = null

  validation {
    condition     = var.def_disk_size == null || try(var.def_disk_size > 0, false)
    error_message = <<-EOM
    ***********************************************************************
    <def_disk_size>: must be null or a positive integer, got ${coalesce(try(tostring(var.def_disk_size), null), "null")}
    ***********************************************************************
    EOM
  }
}

variable "def_cpu_type" {
  description = "Default QEMU CPU type for virtual machines."
  type        = string
  default     = "x86-64-v2-AES"

  validation {
    condition     = length(var.def_cpu_type) > 0
    error_message = <<-EOM
    ***********************************************************************
    <def_cpu_type>: must be a non-empty string
    ***********************************************************************
    EOM
  }
}

variable "def_bridge" {
  description = "Default network bridge attached to a guest."
  type        = string
  default     = "vmbr0"

  validation {
    condition     = can(regex("^vmbr[0-9]+$", var.def_bridge))
    error_message = <<-EOM
    ***********************************************************************
    <def_bridge>: must match ^vmbr[0-9]+$, got "${var.def_bridge}"
    ***********************************************************************
    EOM
  }
}
