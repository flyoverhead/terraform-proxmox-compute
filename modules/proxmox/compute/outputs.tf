output "resolved_virtual_machines" {
  description = "Virtual machine settings after the def_* -> general_settings -> entity cascade. Exposed for inspection and testing; not a resource attribute."
  value       = local.int_vm_dict
}

output "resolved_containers" {
  description = "Container settings after the def_* -> general_settings -> entity cascade. Exposed for inspection and testing; not a resource attribute."
  value       = local.int_container_dict
}

output "virtual_machines" {
  description = "Provisioned virtual machines keyed by entity name."
  value = {
    for entity_name, vm in module.vm : entity_name => {
      vm_id          = vm.vm_id
      name           = vm.name
      node_name      = vm.node_name
      ipv4_addresses = vm.ipv4_addresses
    }
  }
}

output "containers" {
  description = "Provisioned containers keyed by entity name."
  value = {
    for entity_name, ct in module.container : entity_name => {
      vm_id       = ct.vm_id
      hostname    = ct.hostname
      node_name   = ct.node_name
      ipv4_config = ct.ipv4_config
      # The observed address per device. ipv4_config above is the CONFIGURED
      # value, so with {address: dhcp} it echoes the literal "dhcp"; this is
      # the address the container actually holds.
      ipv4_address = ct.ipv4_address
    }
  }
}

output "pool_id" {
  description = "Resource pool created for these guests, or null when no pool is configured."
  value       = length(proxmox_virtual_environment_pool.this) == 0 ? null : proxmox_virtual_environment_pool.this[0].pool_id
}

output "cloud_init_file_ids" {
  description = "Cloud-init snippet file ids keyed by cloud_init section key."
  value       = { for key, file in proxmox_virtual_environment_file.cloud_init : key => file.id }
}

output "vm_ssh_keys_applied" {
  description = "Per-virtual-machine SSH public keys that actually reach the cloud-init user_account block, keyed by entity name. Exposed for inspection and regression testing; public keys are not secrets."
  value       = { for entity_name, vm in module.vm : entity_name => vm.ssh_keys_applied }
}

output "vm_dns_configured" {
  description = "Per-virtual-machine flag for whether a dns block is emitted, keyed by entity name. Exposed for regression testing of the empty-dns idempotency bug."
  value       = { for entity_name, vm in module.vm : entity_name => vm.dns_configured }
}

output "container_features_configured" {
  description = "Per-container flag for whether a features block is emitted, keyed by entity name. Exposed for testing that unset features leave existing containers untouched."
  value       = { for entity_name, ct in module.container : entity_name => ct.features_configured }
}
