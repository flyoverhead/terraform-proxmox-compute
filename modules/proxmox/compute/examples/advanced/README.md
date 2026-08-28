# Advanced example

Two snippets, a statically addressed VM alongside a DHCP one, and a
container with per-entity CPU and memory overrides.

> [!IMPORTANT]
> **`terraform.yml` in this example is filled with values from one specific
> test cluster**: node `pve-01`, datastore `local-lvm`, snippet datastore
> `local`, VM template id `9000`, container template
> `local:vztmpl/debian-12-standard_12.12-1_amd64.tar.zst`, search domain
> `example.lab`, and a static address `10.0.10.90/24` with gateway
> `10.0.10.1`. You **must** review and change every one of these for your
> own cluster before applying — applying as-is against a different cluster
> will fail, or worse, target the wrong resources. The one remaining
> placeholder is `ssh_keys: [CHANGEME-your-ssh-public-key]`, which you must
> fill with your own SSH public key. Use the
> [`examples/discovery`](../discovery) example to obtain your own values.

## Why this example needs SSH

Same requirement as the complete example: cloud-init snippets upload over
SSH because the Proxmox API has no snippet-upload endpoint, and under
API-token authentication `ssh.username` is mandatory since the token
carries no OS user identity of its own. `versions.tf` ships the provider's
`ssh` block already wired from the `ssh_username` and `ssh_agent`
variables — set `ssh_username` in `terraform.tfvars`.

The `snippet_datastore` in `terraform.yml` must list `snippets` among its
content types — check the discovery example's `datastores` output.

## Static addressing

`terraform.yml` already hardcodes a static address, `10.0.10.90/24` with
gateway `10.0.10.1`, from the test cluster's bridge subnet. This is very
unlikely to be a free address or even a valid subnet on your own network —
change it to a free address in your bridge's subnet and that subnet's
gateway before applying. `validate.tf` in the root module rejects a static
address lacking a `/prefix` or a gateway.

## Usage

Review and adjust the values in `terraform.yml` for your cluster (see
above), then create `terraform.tfvars` (gitignored):

```hcl
endpoint     = "https://pve-01.example.com:8006/"
api_token    = "terraform@pve!provider=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
insecure     = true
ssh_username = "root"
```

```bash
terraform init
terraform plan
```

Guest ids: 9904, 9905, 9953 — inside the reserved 9900-9999 range.

## Pool name

This example creates the pool `tf-verify-advanced`. Each example uses a distinct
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
| <a name="input_ssh_agent"></a> [ssh\_agent](#input\_ssh\_agent) | Use the local SSH agent for authentication to the node instead of a private key file. | `bool` | `true` | no |
| <a name="input_ssh_username"></a> [ssh\_username](#input\_ssh\_username) | SSH username the provider uses to reach the node for cloud-init snippet upload. The Proxmox API has no snippet-upload endpoint, so the provider falls back to SSH for this; under API-token authentication ssh.username is mandatory (the token carries no OS user identity of its own). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_containers"></a> [containers](#output\_containers) | Provisioned containers. |
| <a name="output_virtual_machines"></a> [virtual\_machines](#output\_virtual\_machines) | Provisioned virtual machines. |
<!-- END_TF_DOCS -->
