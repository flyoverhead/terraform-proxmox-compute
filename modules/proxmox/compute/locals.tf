locals {
  int_raw_config = yamldecode(file(var.config_file))

  int_general_settings = try(local.int_raw_config.general_settings, {})

  # Level 1: def_* variable defaults. Every key a submodule may read must
  # appear here, so submodules never encounter a missing attribute.
  int_def_settings = {
    node              = null
    pool              = null
    datastore         = "local-lvm"
    snippet_datastore = "local"
    bridge            = var.def_bridge
    tags              = []
    description       = "Managed by Terraform"

    # virtual machine defaults
    template_id    = null
    cores          = var.def_cores
    cpu_type       = var.def_cpu_type
    memory         = var.def_memory
    disk_size      = var.def_disk_size
    disk_interface = "scsi0"
    # The agent must be both installed AND running in the clone template
    # before this is ever set to true. A template without a running
    # qemu-guest-agent causes a silent ~15-minute stall: the provider blocks
    # on its agent timeout waiting for IP addresses that never arrive, with
    # no error message pointing at the cause. Since this module clones
    # arbitrary templates, it cannot assume any of them run the agent, so the
    # safe default is off; callers with an agent-enabled template opt in
    # explicitly with `agent: true`.
    agent           = false
    stop_on_destroy = true

    # container defaults
    template_file_id = null
    unprivileged     = true
    start_on_boot    = true
    interface_name   = "eth0"
    os_type          = "unmanaged"
    features         = null

    # initialization defaults
    username     = null
    ssh_keys     = []
    nameservers  = []
    searchdomain = null
    ipv4         = null
    cloud_init   = null
    vm_id        = null
  }

  # Level 2: general_settings overlays the def_* defaults.
  int_base_settings = merge(local.int_def_settings, local.int_general_settings)

  # Level 3: each entity overlays the base, and the map key becomes the name.
  #
  # tags are sorted defensively: Proxmox always returns tags in sorted order,
  # so an unsorted list in terraform.yml produces a diff on every plan that no
  # apply can ever converge. Normalising here means a caller's tag order cannot
  # cause drift. This is normalisation of a resolved value, not defaulting —
  # the submodules still receive a fully-resolved list.
  int_vm_dict = {
    for entity_name, entity_config in try(local.int_raw_config.virtual_machines, {}) :
    entity_name => merge(
      local.int_base_settings,
      entity_config,
      {
        name = entity_name
        tags = sort(try(entity_config.tags, local.int_base_settings.tags))

        # general_settings.features is a container default; a VM declaring it
        # on itself is rejected in validate.tf.
        features = null
      }
    )
  }

  int_container_dict = {
    for entity_name, entity_config in try(local.int_raw_config.containers, {}) :
    entity_name => merge(
      local.int_base_settings,
      entity_config,
      {
        name = entity_name
        tags = sort(try(entity_config.tags, local.int_base_settings.tags))

        # Cloud-init snippets are attached as VM user-data and have no
        # container equivalent, so a general_settings-level cloud_init must not
        # linger in a container's resolved map as dead data. A container that
        # declares cloud_init on itself is rejected outright in validate.tf.
        cloud_init = null
      }
    )
  }

  # Guests share one vm_id space in Proxmox, so validation treats them as one set.
  # Consumed by the vm_id validation added in Task 3.
  int_all_guests = merge(local.int_vm_dict, local.int_container_dict)

  # Consumed by the cloud-init snippet resources added in Task 6.
  int_cloud_init_dict = try(local.int_raw_config.cloud_init, {})
}
