output "vm_id" {
  description = "Assigned guest id."
  value       = proxmox_virtual_environment_container.this.vm_id
}

output "hostname" {
  description = "Container hostname."
  value       = var.name
}

output "node_name" {
  description = "Proxmox node hosting the container."
  value       = proxmox_virtual_environment_container.this.node_name
}

output "ipv4_config" {
  description = "The configured IPv4 settings. Containers have no guest agent, so this echoes configuration rather than an observed address."
  value       = var.ipv4
}

output "ipv4_address" {
  description = "Addresses the provider reads back from the container per network device, keyed by device name. Populated after creation; unlike a VM this needs no guest agent, so a DHCP lease is observable here."
  value       = proxmox_virtual_environment_container.this.ipv4
}

output "features_configured" {
  description = "Whether a features block is emitted. Read back from the resource, so it reports what reaches the plan."
  value       = length(try(proxmox_virtual_environment_container.this.features, [])) > 0
}
