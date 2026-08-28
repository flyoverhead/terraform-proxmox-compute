# Discovery example — Phase 0

Read-only. Creates nothing. Run this first to learn what the cluster
actually offers, then confirm the target node, disk datastore, snippet
datastore, clone template, and free `vm_id` range before any apply.

This is the only place in the repository where data sources are used —
the compute module itself never contains one, so its plan-mode tests can
run without a live cluster. This example is a caller, so a
`provider "proxmox"` block and data sources are both correct here.

## Usage

Create `terraform.tfvars` yourself (it is gitignored):

```hcl
endpoint  = "https://pve-01.example.com:8006/"
api_token = "terraform@pve!provider=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
insecure  = true
```

Then:

```bash
terraform init
terraform apply   # only reads data sources; creates no resources
terraform output datastores
terraform output reserved_vmid_range
terraform output templates
```

## What to look for

- A node reporting `online = true` in the `nodes` output.
- A datastore whose `content_types` include `images` for VM disks.
- A datastore whose `content_types` include `snippets` for cloud-init.
  Without one, cloud-init snippets are unavailable and VMs must use the
  inline `user_account` path.
- A datastore whose `content_types` include `vztmpl` for container templates.
- `reserved_vmid_range.free = true`. The examples pin every `vm_id` into
  **9900-9999**, so anything already sitting in that range must be cleared or
  the example ids changed. `reserved_vmid_range.occupants` names the guests in
  the way, keyed by id.
- A VM template in the `templates` output to use as
  `general_settings.template_id`. Container templates are tarballs rather than
  guests, so they appear in the `datastores` output under a `vztmpl` store
  instead.
- `guest_ids_in_use` lists every id already taken across the whole cluster.
  Virtual machines and containers share one id space in Proxmox, so this
  output reads both.

## Note on data source naming

The provider's `proxmox_virtual_environment_datastores` data source is
deprecated in favor of `proxmox_datastores` (identical schema, same
`node_name` argument, same nested `datastores` list with `content_types`
per store) and scheduled for removal in v1.0. `terraform validate` prints a
`Deprecated` warning for the long-form name, so this example uses
`proxmox_datastores` instead to keep static validation clean. That
short-prefix use is a narrow, authorised exception scoped to data sources in
this example only.

The exception does **not** stretch further than it must:
`proxmox_virtual_environment_nodes`, `proxmox_virtual_environment_vms` and
`proxmox_virtual_environment_containers` carry no deprecation flag in
`bpg/proxmox` 0.111.1, so they stay in long form here.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.8 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.111.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_proxmox"></a> [proxmox](#provider\_proxmox) | 0.111.1 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [proxmox_datastores.per_node](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/data-sources/datastores) | data source |
| [proxmox_virtual_environment_containers.all](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/data-sources/virtual_environment_containers) | data source |
| [proxmox_virtual_environment_nodes.available](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/data-sources/virtual_environment_nodes) | data source |
| [proxmox_virtual_environment_vms.all](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/data-sources/virtual_environment_vms) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_api_token"></a> [api\_token](#input\_api\_token) | Proxmox API token in the form user@realm!tokenid=uuid. | `string` | n/a | yes |
| <a name="input_endpoint"></a> [endpoint](#input\_endpoint) | Proxmox VE API endpoint, for example https://pve-01.example.com:8006/ | `string` | n/a | yes |
| <a name="input_insecure"></a> [insecure](#input\_insecure) | Skip TLS verification. Set true for self-signed cluster certificates. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_datastores"></a> [datastores](#output\_datastores) | Datastores per node with the content types each accepts. A snippet datastore must list 'snippets'; a VM disk datastore must list 'images'; a container template datastore must list 'vztmpl'. |
| <a name="output_guest_ids_in_use"></a> [guest\_ids\_in\_use](#output\_guest\_ids\_in\_use) | Every guest id already taken on the cluster, virtual machines and containers together, since Proxmox gives both a single id space. Sorted ascending. |
| <a name="output_nodes"></a> [nodes](#output\_nodes) | Cluster nodes with their online status, so an offline node is not proposed as a target. |
| <a name="output_reserved_vmid_range"></a> [reserved\_vmid\_range](#output\_reserved\_vmid\_range) | Occupancy of the reserved 9900-9999 range the examples pin their guest ids into. free must be true before any example is applied; occupants names the guests standing in the way. |
| <a name="output_templates"></a> [templates](#output\_templates) | Guests flagged as templates, keyed by guest id. A VM template here is a candidate for general\_settings.template\_id; container templates are tarballs in a vztmpl datastore instead, so look to the datastores output for those. |
<!-- END_TF_DOCS -->
