resource "proxmox_virtual_environment_container" "this" {
  node_name   = var.node
  vm_id       = var.vm_id
  pool_id     = var.pool_id
  tags        = var.tags
  description = var.description

  unprivileged  = var.unprivileged
  start_on_boot = var.start_on_boot

  operating_system {
    template_file_id = var.template_file_id
    type             = var.os_type
  }

  cpu {
    cores = var.cores
  }

  memory {
    dedicated = var.memory
  }

  disk {
    datastore_id = var.datastore
    size         = var.disk_size
  }

  initialization {
    hostname = var.name

    dns {
      # Unlike the vm resource, this provider enforces a 1-item minimum on
      # servers when it is explicitly set. An empty list is the def_*
      # default, so it must be passed as null rather than [] to avoid a
      # plan-time "Not enough list items" error.
      servers = try(length(var.nameservers), 0) > 0 ? var.nameservers : null
      domain  = var.searchdomain
    }

    dynamic "ip_config" {
      for_each = var.ipv4 == null ? [] : [var.ipv4]

      content {
        ipv4 {
          address = ip_config.value.address
          gateway = try(ip_config.value.gateway, null)
        }
      }
    }

    # Containers expose keys and password for root only; there is no
    # username argument, unlike the virtual machine resource.
    dynamic "user_account" {
      for_each = length(var.ssh_keys) == 0 ? [] : [var.ssh_keys]

      content {
        keys = user_account.value
      }
    }
  }

  network_interface {
    name   = var.interface_name
    bridge = var.bridge
  }

  dynamic "features" {
    for_each = var.features == null ? [] : [var.features]

    content {
      nesting = features.value.nesting
      keyctl  = features.value.keyctl
      fuse    = features.value.fuse
      mknod   = features.value.mknod
      mount   = features.value.mount
    }
  }
}
