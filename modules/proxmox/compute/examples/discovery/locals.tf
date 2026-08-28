locals {
  # The safety rail from the design spec: the examples pin every vm_id into
  # 9900-9999, so nothing in that range may already be occupied.
  reserved_vmid_min = 9900
  reserved_vmid_max = 9999

  guest_list = concat(
    [
      for vm in data.proxmox_virtual_environment_vms.all.vms :
      { vm_id = vm.vm_id, name = vm.name, node_name = vm.node_name, kind = vm.template ? "vm-template" : "vm" }
    ],
    [
      for ct in data.proxmox_virtual_environment_containers.all.containers :
      { vm_id = ct.vm_id, name = ct.name, node_name = ct.node_name, kind = ct.template ? "container-template" : "container" }
    ],
  )

  reserved_range_occupants = {
    for guest in local.guest_list :
    tostring(guest.vm_id) => guest
    if guest.vm_id >= local.reserved_vmid_min && guest.vm_id <= local.reserved_vmid_max
  }
}
