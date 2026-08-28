resource "proxmox_virtual_environment_vm" "this" {
  name        = var.name
  node_name   = var.node
  vm_id       = var.vm_id
  pool_id     = var.pool_id
  tags        = var.tags
  description = var.description

  stop_on_destroy = var.stop_on_destroy

  clone {
    vm_id = var.template_id
    full  = true
  }

  agent {
    enabled = var.agent
  }

  cpu {
    cores = var.cores
    type  = var.cpu_type
  }

  memory {
    dedicated = var.memory
  }

  # Only emitted when a size is requested. Declaring a disk on a clone
  # resizes the inherited disk; omitting the block keeps the template's.
  dynamic "disk" {
    for_each = var.disk_size == null ? [] : [var.disk_size]

    content {
      datastore_id = var.datastore
      interface    = var.disk_interface
      size         = disk.value
    }
  }

  initialization {
    datastore_id = var.datastore

    # Emitted only when there is something to configure. Proxmox stores
    # nothing for an empty DNS list, so an unconditional block with
    # servers = [] reads back as no dns block at all on the next refresh,
    # producing a permanent, never-converging diff.
    dynamic "dns" {
      for_each = try(length(var.nameservers), 0) > 0 || var.searchdomain != null ? [1] : []

      content {
        servers = var.nameservers
        domain  = var.searchdomain
      }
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

    # Emitted when EITHER a username or at least one ssh key is set. Gating on
    # username alone dropped the keys silently, because keys live inside this
    # block and the resolved username is null unless explicitly configured.
    # initialization.user_account.username is Optional in the provider schema
    # (bpg/proxmox 0.111.1), so a keys-only block with a null username is valid.
    dynamic "user_account" {
      for_each = var.username == null && length(var.ssh_keys) == 0 ? [] : [1]

      content {
        username = var.username
        keys     = var.ssh_keys
      }
    }

    user_data_file_id = var.cloud_init_file_id
  }

  network_device {
    bridge = var.bridge
  }
}
