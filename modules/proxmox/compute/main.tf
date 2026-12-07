resource "proxmox_virtual_environment_pool" "this" {
  count = local.int_base_settings.pool == null ? 0 : 1

  pool_id = local.int_base_settings.pool
  comment = "Managed by Terraform"
}

# Snippet upload goes over SSH: the Proxmox API does not support it. The
# provider therefore requires an ssh block, and with API token auth
# ssh.username is mandatory. Callers using cloud_init must provide both.
resource "proxmox_virtual_environment_file" "cloud_init" {
  for_each = local.int_cloud_init_dict

  content_type = "snippets"
  datastore_id = local.int_base_settings.snippet_datastore
  node_name    = local.int_base_settings.node

  source_raw {
    # File name is derived from the stable map key, so re-rendering
    # identical content yields an identical file id and no drift.
    file_name = "${each.key}-cloud-config.yaml"
    data      = templatefile("${path.root}/${each.value.template}", try(each.value.vars, {}))
  }
}

module "vm" {
  source = "./modules/vm"

  for_each = local.int_vm_dict

  name        = each.value.name
  node        = each.value.node
  vm_id       = each.value.vm_id
  pool_id     = local.int_base_settings.pool == null ? null : proxmox_virtual_environment_pool.this[0].pool_id
  tags        = each.value.tags
  description = each.value.description

  template_id    = each.value.template_id
  cores          = each.value.cores
  cpu_type       = each.value.cpu_type
  memory         = each.value.memory
  datastore      = each.value.datastore
  disk_size      = each.value.disk_size
  disk_interface = each.value.disk_interface

  agent           = each.value.agent
  stop_on_destroy = each.value.stop_on_destroy
  bridge          = each.value.bridge

  username     = each.value.username
  ssh_keys     = each.value.ssh_keys
  nameservers  = each.value.nameservers
  searchdomain = each.value.searchdomain
  ipv4         = each.value.ipv4

  cloud_init_file_id = (
    each.value.cloud_init == null
    ? null
    : proxmox_virtual_environment_file.cloud_init[each.value.cloud_init].id
  )

  depends_on = [terraform_data.validate]
}

module "container" {
  source = "./modules/container"

  for_each = local.int_container_dict

  name        = each.value.name
  node        = each.value.node
  vm_id       = each.value.vm_id
  pool_id     = local.int_base_settings.pool == null ? null : proxmox_virtual_environment_pool.this[0].pool_id
  tags        = each.value.tags
  description = each.value.description

  template_file_id = each.value.template_file_id
  os_type          = each.value.os_type
  cores            = each.value.cores
  memory           = each.value.memory
  datastore        = each.value.datastore
  disk_size        = each.value.disk_size

  unprivileged   = each.value.unprivileged
  start_on_boot  = each.value.start_on_boot
  bridge         = each.value.bridge
  interface_name = each.value.interface_name
  features       = each.value.features

  ssh_keys     = each.value.ssh_keys
  nameservers  = each.value.nameservers
  searchdomain = each.value.searchdomain
  ipv4         = each.value.ipv4

  depends_on = [terraform_data.validate]
}
