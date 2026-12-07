# Minimal example

One VM cloned from a template, one Debian container with `nesting` enabled
(systemd 252 asks for it; token support for this is expected but not yet
verified live), both on DHCP. No
cloud-init snippets, so this example needs only an API token — no SSH
access to the node.

> [!IMPORTANT]
> **`terraform.yml` in this example is filled with values from one specific
> test cluster**: node `pve-01`, datastore `local-lvm`, snippet datastore
> `local`, VM template id `9000`, container template
> `local:vztmpl/debian-12-standard_12.12-1_amd64.tar.zst`, search domain
> `example.lab`. You **must** review and change every one of these for your own
> cluster before applying — applying as-is against a different cluster will
> fail, or worse, target the wrong resources. Use the
> [`examples/discovery`](../discovery) example to obtain your own values.

## Usage

Review and adjust the values in `terraform.yml` for your cluster (see
above), then create `terraform.tfvars` (gitignored):

```hcl
endpoint  = "https://pve-01.example.com:8006/"
api_token = "terraform@pve!provider=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
insecure  = true
```

```bash
terraform init
terraform plan
```

Guest ids are pinned to 9901 and 9951, inside the reserved 9900-9999 range.

## Pool name

This example creates the pool `tf-verify-minimal`. Each example uses a distinct
pool on purpose: a shared `tf-verify` pool means applying one example while
another still holds state fails with "pool already exists", and a partially
failed destroy then blocks every later apply. The `tf-verify` prefix keeps the
identifiability rail — any leftover is still unambiguously ours.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.8 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.111.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_compute"></a> [compute](#module\_compute) | ../.. | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_api_token"></a> [api\_token](#input\_api\_token) | Proxmox API token in the form user@realm!tokenid=uuid. | `string` | n/a | yes |
| <a name="input_endpoint"></a> [endpoint](#input\_endpoint) | Proxmox VE API endpoint. | `string` | n/a | yes |
| <a name="input_insecure"></a> [insecure](#input\_insecure) | Skip TLS verification. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_containers"></a> [containers](#output\_containers) | Provisioned containers. |
| <a name="output_virtual_machines"></a> [virtual\_machines](#output\_virtual\_machines) | Provisioned virtual machines. |
<!-- END_TF_DOCS -->
