data "proxmox_virtual_environment_nodes" "available" {}

data "proxmox_datastores" "per_node" {
  for_each = toset(data.proxmox_virtual_environment_nodes.available.names)

  node_name = each.key
}

# Virtual machines and containers share one guest-id space in Proxmox, so the
# reserved-range check must read both. Neither long-form data source is marked
# deprecated in bpg/proxmox 0.111.1, so no short-prefix exception applies here.
data "proxmox_virtual_environment_vms" "all" {}

data "proxmox_virtual_environment_containers" "all" {}
