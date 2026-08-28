output "vm_id" {
  description = "Assigned guest id."
  value       = proxmox_virtual_environment_vm.this.vm_id
}

output "name" {
  description = "Virtual machine name."
  value       = proxmox_virtual_environment_vm.this.name
}

output "node_name" {
  description = "Proxmox node hosting the virtual machine."
  value       = proxmox_virtual_environment_vm.this.node_name
}

output "ipv4_addresses" {
  description = "Addresses reported by the QEMU guest agent. Empty when the agent is disabled or not yet running; best-effort by nature."
  value       = proxmox_virtual_environment_vm.this.ipv4_addresses
}

output "ssh_keys_applied" {
  description = "SSH public keys the provider will write into the guest's cloud-init user_account block. Read back from the resource rather than echoed from the input, so it reports what actually reaches the guest. Empty when no user_account block is emitted."
  value       = try(proxmox_virtual_environment_vm.this.initialization[0].user_account[0].keys, [])
}

output "dns_configured" {
  description = "Whether initialization emits a dns block. Read back from the resource rather than echoed from the input, so it reports what actually reaches the plan. False when neither nameservers nor searchdomain resolve to a value, guarding against the empty-dns idempotency bug: an unconditional dns block with servers = [] plans clean but never converges, since Proxmox stores nothing for an empty list and the next refresh reads back no block at all."
  value       = length(try(proxmox_virtual_environment_vm.this.initialization[0].dns, [])) > 0
}
