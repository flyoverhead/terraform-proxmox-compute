locals {
  # vm_ids explicitly assigned in config. Nulls mean "let Proxmox choose"
  # and are excluded from the uniqueness check.
  int_assigned_vmid_list = [
    for entity_name, entity_config in local.int_all_guests :
    entity_config.vm_id
    if entity_config.vm_id != null
  ]

  # Static addresses only. "dhcp" may legitimately repeat.
  int_static_ipv4_list = [
    for entity_name, entity_config in local.int_all_guests :
    entity_config.ipv4.address
    if entity_config.ipv4 != null && try(entity_config.ipv4.address, "dhcp") != "dhcp"
  ]

  # int_all_guests is a merge, so a shared name silently drops one entity.
  # Compare the summed counts against the merged count to catch it.
  int_guest_name_collision = (
    length(keys(local.int_vm_dict)) + length(keys(local.int_container_dict))
    != length(keys(local.int_all_guests))
  )

  int_vms_missing_template_list = [
    for entity_name, entity_config in local.int_vm_dict :
    entity_name
    if entity_config.template_id == null
  ]

  int_containers_missing_template_list = [
    for entity_name, entity_config in local.int_container_dict :
    entity_name
    if entity_config.template_file_id == null
  ]

  int_bad_static_ipv4_list = [
    for entity_name, entity_config in local.int_all_guests :
    entity_name
    if entity_config.ipv4 != null
    && try(entity_config.ipv4.address, "dhcp") != "dhcp"
    && (
      !can(regex("^[0-9.]+/[0-9]{1,2}$", try(entity_config.ipv4.address, "")))
      || try(entity_config.ipv4.gateway, null) == null
    )
  ]

  int_unknown_cloud_init_list = [
    for entity_name, entity_config in local.int_vm_dict :
    entity_name
    if entity_config.cloud_init != null
    && !contains(keys(local.int_cloud_init_dict), tostring(entity_config.cloud_init))
  ]

  # Snippet files are uploaded to int_base_settings.node only. A VM resolving a
  # different per-entity node would reference a volume id that does not exist
  # on its own host unless the snippet datastore happens to be shared storage,
  # which the module cannot determine (it holds no data sources).
  int_offnode_cloud_init_list = [
    for entity_name, entity_config in local.int_vm_dict :
    entity_name
    if entity_config.cloud_init != null
    && entity_config.node != local.int_base_settings.node
  ]

  # Read from the RAW container config, not the resolved map: a
  # general_settings-level cloud_init is a shared default that legitimately
  # targets the VMs, and is dropped for containers in locals.tf. Only a
  # container declaring cloud_init on itself states an intent this module
  # cannot honour.
  int_containers_declaring_cloud_init_list = [
    for entity_name, entity_config in try(local.int_raw_config.containers, {}) :
    entity_name
    if try(entity_config.cloud_init, null) != null
  ]

  # var.def_bridge carries the same regex, but a bridge set in
  # general_settings or on an entity never passes through that variable, so the
  # variable-level check cannot see it. Only the resolved value covers all
  # three cascade levels. node, datastore, disk_interface and cpu_type are
  # deliberately NOT pattern-checked: they are cluster-specific strings with no
  # knowable valid form.
  int_bad_bridge_list = [
    for entity_name, entity_config in local.int_all_guests :
    entity_name
    if !can(regex("^vmbr[0-9]+$", try(tostring(entity_config.bridge), "")))
  ]

  int_allowed_feature_list = ["nesting", "keyctl", "fuse", "mknod", "mount"]

  # Object conversion in the container submodule drops unknown attributes
  # silently, so a typo such as `nestng` would vanish without this check. VMs
  # are read RAW: general_settings.features is a legitimate container default.
  int_bad_features_list = concat(
    [
      for entity_name, entity_config in local.int_container_dict :
      entity_name
      if entity_config.features != null
      && (
        !can(keys(entity_config.features))
        || length(setsubtract(try(keys(entity_config.features), []), local.int_allowed_feature_list)) > 0
      )
    ],
    [
      for entity_name, entity_config in try(local.int_raw_config.virtual_machines, {}) :
      entity_name
      if try(entity_config.features, null) != null
    ]
  )

  int_privileged_features_list = [
    for entity_name, entity_config in local.int_container_dict :
    entity_name
    if try(tobool(entity_config.unprivileged), true) == false
    && (
      try(tobool(entity_config.features.keyctl), false)
      || try(tobool(entity_config.features.mknod), false)
      || try(tobool(entity_config.features.nesting), false)
    )
  ]
}

resource "terraform_data" "validate" {
  input = {
    vm_count        = length(local.int_vm_dict)
    container_count = length(local.int_container_dict)
  }

  lifecycle {
    precondition {
      condition     = length(local.int_assigned_vmid_list) == length(distinct(local.int_assigned_vmid_list))
      error_message = <<-EOM
      ***********************************************************************
      <vm_id>: duplicate guest id detected. Virtual machines and containers
      share a single id space in Proxmox, so an id may appear at most once
      across both collections.
      Assigned ids: ${jsonencode(local.int_assigned_vmid_list)}
      ***********************************************************************
      EOM
    }

    precondition {
      condition     = length(local.int_static_ipv4_list) == length(distinct(local.int_static_ipv4_list))
      error_message = <<-EOM
      ***********************************************************************
      <ipv4.address>: duplicate static address detected. Proxmox accepts this
      without error and the guests then conflict on the network.
      Static addresses: ${jsonencode(local.int_static_ipv4_list)}
      ***********************************************************************
      EOM
    }

    precondition {
      condition     = !local.int_guest_name_collision
      error_message = <<-EOM
      ***********************************************************************
      <name>: the same name appears under both virtual_machines and
      containers. Guest names must be unique across both collections.
      ***********************************************************************
      EOM
    }

    precondition {
      condition     = length(local.int_vms_missing_template_list) == 0
      error_message = <<-EOM
      ***********************************************************************
      <template_id>: virtual machines are cloned from a template and must
      resolve a template_id from general_settings or their own settings.
      Missing on: ${jsonencode(local.int_vms_missing_template_list)}
      ***********************************************************************
      EOM
    }

    precondition {
      condition     = length(local.int_containers_missing_template_list) == 0
      error_message = <<-EOM
      ***********************************************************************
      <template_file_id>: containers must reference an OS template file id,
      for example "local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst".
      Missing on: ${jsonencode(local.int_containers_missing_template_list)}
      ***********************************************************************
      EOM
    }

    precondition {
      condition     = length(local.int_bad_static_ipv4_list) == 0
      error_message = <<-EOM
      ***********************************************************************
      <ipv4>: a static address needs a CIDR suffix (10.0.10.11/24) and a
      gateway. Proxmox accepts a bare address and then misconfigures the
      guest silently.
      Offending guests: ${jsonencode(local.int_bad_static_ipv4_list)}
      ***********************************************************************
      EOM
    }

    precondition {
      condition     = length(local.int_unknown_cloud_init_list) == 0
      error_message = <<-EOM
      ***********************************************************************
      <cloud_init>: guest references a cloud_init key that is not defined in
      the cloud_init section, which would yield a null file id.
      Defined keys: ${jsonencode(keys(local.int_cloud_init_dict))}
      Offending guests: ${jsonencode(local.int_unknown_cloud_init_list)}
      ***********************************************************************
      EOM
    }

    precondition {
      condition     = length(local.int_offnode_cloud_init_list) == 0
      error_message = <<-EOM
      ***********************************************************************
      <cloud_init>: snippets are uploaded to a single node, the one resolved
      from general_settings.node ("${coalesce(local.int_base_settings.node, "<unset>")}"), and a guest may only
      reference a snippet that exists on its own node. Give the guest the same
      node, or drop its cloud_init and use the inline username/ssh_keys path.
      Offending guests: ${jsonencode(local.int_offnode_cloud_init_list)}
      ***********************************************************************
      EOM
    }

    precondition {
      condition     = length(local.int_containers_declaring_cloud_init_list) == 0
      error_message = <<-EOM
      ***********************************************************************
      <cloud_init>: cloud-init snippets are attached as virtual machine
      user-data and have no container equivalent, so this setting is not
      supported on a container. Containers take ssh_keys, nameservers,
      searchdomain and ipv4 directly instead.
      Offending containers: ${jsonencode(local.int_containers_declaring_cloud_init_list)}
      ***********************************************************************
      EOM
    }

    precondition {
      condition     = length(local.int_bad_bridge_list) == 0
      error_message = <<-EOM
      ***********************************************************************
      <bridge>: must match ^vmbr[0-9]+$ after the def_bridge ->
      general_settings -> entity cascade. A bridge set in general_settings or
      on an entity bypasses the def_bridge variable validation entirely and
      would otherwise reach the Proxmox API unchecked.
      Offending guests: ${jsonencode(local.int_bad_bridge_list)}
      ***********************************************************************
      EOM
    }

    precondition {
      condition     = length(local.int_bad_features_list) == 0
      error_message = <<-EOM
      ***********************************************************************
      <features>: must be a map whose keys are among
      ${jsonencode(local.int_allowed_feature_list)}, and it is accepted on
      containers only (virtual machines do not take features).
      Offending guests: ${jsonencode(local.int_bad_features_list)}
      ***********************************************************************
      EOM
    }

    precondition {
      condition     = length(local.int_privileged_features_list) == 0
      error_message = <<-EOM
      ***********************************************************************
      <features>: keyctl and mknod apply to unprivileged containers only,
      and nesting on a privileged container exposes the host's procfs and
      sysfs to the guest. Set unprivileged: true or drop the flag.
      Offending containers: ${jsonencode(local.int_privileged_features_list)}
      ***********************************************************************
      EOM
    }
  }
}
