output "nodes" {
  description = "Cluster nodes with their online status, so an offline node is not proposed as a target."
  value = {
    for index, node_name in data.proxmox_virtual_environment_nodes.available.names :
    node_name => {
      online = data.proxmox_virtual_environment_nodes.available.online[index]
      cpu    = data.proxmox_virtual_environment_nodes.available.cpu_count[index]
      memory = data.proxmox_virtual_environment_nodes.available.memory_available[index]
    }
  }
}

output "datastores" {
  description = "Datastores per node with the content types each accepts. A snippet datastore must list 'snippets'; a VM disk datastore must list 'images'; a container template datastore must list 'vztmpl'."
  value = {
    for node_name, per_node in data.proxmox_datastores.per_node :
    node_name => {
      for store in per_node.datastores :
      store.id => {
        content_types = store.content_types
        active        = store.active
        space_total   = store.space_total
      }
    }
  }
}

output "guest_ids_in_use" {
  description = "Every guest id already taken on the cluster, virtual machines and containers together, since Proxmox gives both a single id space. Sorted ascending."
  value       = sort([for guest in local.guest_list : tostring(guest.vm_id)])
}

output "reserved_vmid_range" {
  description = "Occupancy of the reserved 9900-9999 range the examples pin their guest ids into. free must be true before any example is applied; occupants names the guests standing in the way."
  value = {
    from      = local.reserved_vmid_min
    to        = local.reserved_vmid_max
    free      = length(local.reserved_range_occupants) == 0
    occupants = local.reserved_range_occupants
  }
}

output "templates" {
  description = "Guests flagged as templates, keyed by guest id. A VM template here is a candidate for general_settings.template_id; container templates are tarballs in a vztmpl datastore instead, so look to the datastores output for those."
  value = {
    for guest in local.guest_list :
    tostring(guest.vm_id) => { name = guest.name, node_name = guest.node_name, kind = guest.kind }
    if endswith(guest.kind, "template")
  }
}
