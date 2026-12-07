# `terraform-proxmox-compute`

[![Version](https://img.shields.io/badge/version-0.2.0-blue)](modules/proxmox/compute/CHANGELOG.md)
[![Terraform](https://img.shields.io/badge/terraform-%E2%89%A51.8-844FBA?logo=terraform&logoColor=white)](https://developer.hashicorp.com/terraform)
[![Provider](https://img.shields.io/badge/bpg%2Fproxmox-~%3E%200.111.0-844FBA)](https://registry.terraform.io/providers/bpg/proxmox/latest)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-Proxmox%20VE%209.x-E57000?logo=proxmox&logoColor=white)](#-supported-platforms)
[![Tests](https://img.shields.io/badge/tests-39%20passing-brightgreen)](#-testing)

Configuration-driven Terraform module for Proxmox VE: QEMU virtual machines cloned from templates, LXC containers, a resource pool, and cloud-init snippets — all described in a single `terraform.yml` rather than scattered across HCL. Settings cascade from module defaults through cluster-wide settings down to each guest, and twelve cross-entity preconditions reject broken configurations before a single API call is made.

Idempotency is **proven**, not assumed: a destroy → apply → re-plan cycle against a live Proxmox VE 9.2.11 cluster returns no changes.

## 🚀 Quick Start

### Requirements

- `terraform >=1.8`

- Provider `bpg/proxmox ~> 0.111.0` (declared by the module; no manual install)

- Proxmox VE 9.x — see [Supported platforms](#-supported-platforms)

- An **API token whose Privilege Separation is disabled**, or one holding an explicit ACL. A privilege-separated token returns *empty results rather than errors*, which is a genuinely confusing failure to diagnose

- A cloud-init-enabled **VM template** to clone, and a **container template** (`vztmpl`) — this module clones templates, it does not build them

- **SSH access to the node**, only if you use cloud-init snippets. The Proxmox API has no snippet-upload endpoint, so the provider falls back to SSH, and under token auth `ssh.username` becomes mandatory

### Usage

```hcl
module "compute" {
  source      = "github.com/flyoverhead/terraform-proxmox-compute//modules/proxmox/compute"
  config_file = "${path.module}/terraform.yml"
}
```

The provider is **injected by you**, never by the module:

```hcl
provider "proxmox" {
  endpoint  = var.endpoint          # https://pve-01.example.lab:8006/
  api_token = var.api_token         # user@realm!tokenid=uuid
  insecure  = true                  # self-signed cluster certificate

  ssh {                             # only needed for cloud-init snippets
    agent    = true
    username = "root"
  }
}
```

### Example configuration

```yaml
---
general_settings:
  node: pve-01
  pool: homelab
  datastore: local-lvm
  bridge: vmbr0
  tags: [terraform]
  template_id: 9000
  cores: 2
  memory: 2048

virtual_machines:
  web-01:
    vm_id: 9901
    cores: 4
    memory: 8192
    ipv4: {address: 10.0.10.11/24, gateway: 10.0.10.1}

containers:
  dns-01:
    vm_id: 9951
    template_file_id: local:vztmpl/debian-12-standard_12.12-1_amd64.tar.zst
    os_type: debian
    disk_size: 8
    ipv4: {address: dhcp}
```

Start from [`examples/minimal`](modules/proxmox/compute/examples/minimal) — one VM, one container, DHCP, no snippets, so it needs only an API token.

## ⚙️ How settings resolve

Three levels, resolved once before any resource is built:

```
def_* module defaults  →  general_settings  →  per-entity settings
```

An entity overrides the cluster-wide setting, which overrides the module default. The merge is **shallow**, so an entity supplying `ipv4` replaces that object outright rather than merging halves of it. Submodules receive fully-resolved values and contain no defaulting logic of their own, which is what makes them independently testable.

## 📦 Contents

| Path | Description |
| :--- | :--- |
| [`modules/proxmox/compute`](modules/proxmox/compute) | The module. Full input/output reference in its [README](modules/proxmox/compute/README.md) |
| [`modules/proxmox/compute/modules/vm`](modules/proxmox/compute/modules/vm) | `proxmox_virtual_environment_vm`, clone-from-template |
| [`modules/proxmox/compute/modules/container`](modules/proxmox/compute/modules/container) | `proxmox_virtual_environment_container` |
| [`examples/discovery`](modules/proxmox/compute/examples/discovery) | Read-only cluster inventory: online nodes, datastore content types, free guest ids, templates. Creates nothing — run this first |
| [`examples/minimal`](modules/proxmox/compute/examples/minimal) | One VM, one container, DHCP, API token only |
| [`examples/complete`](modules/proxmox/compute/examples/complete) | Shared cloud-init snippet, per-entity overrides, SSH required |
| [`examples/advanced`](modules/proxmox/compute/examples/advanced) | Two snippets, static and DHCP addressing side by side |

## 🖥 Supported platforms

| Platform | Status |
| :--- | :--- |
| Proxmox VE 9.x | Tested against 9.2.11 |
| Proxmox VE 8.x | Should work; not actively tested upstream |
| Proxmox VE 7.x | Unsupported by the provider |

## ⚠️ Gotchas

Six things deserve your attention before a first apply. The first five were found the hard way.

- **`agent: true` on a template without qemu-guest-agent stalls for 15 minutes, silently.** The provider blocks waiting for IP addresses that never arrive, then gives up — there is no error to read while it hangs. The default is therefore `false`. Enable it only when the clone template genuinely runs the agent. The trade-off: with the agent off, VM `ipv4_addresses` is empty, because that output comes from the agent.

- **A privilege-separated API token sees nothing, and says nothing.** `/access/permissions` returns `{}` and every inventory call returns an empty list rather than a permission error, so a healthy cluster looks bare. Disable Privilege Separation on the token or grant it an explicit ACL.

- **`disk_size` defaults to null, so a clone keeps its template's disk.** This is deliberate: emitting a disk block on a clone risks a second disk, a wrong interface, or an apply failure, since Proxmox cannot shrink a disk. If you set a size it must be at least the template's.

- **`ssh_keys` land on `root` for containers, not on `username`.** The provider's container `user_account` block is root-only — it has `keys` and `password` and no `username` field. `general_settings.username` therefore applies to VMs only, and is ignored for containers rather than silently misapplied.

- **Cloud-init snippets need SSH and a `snippets`-enabled datastore.** The Proxmox API cannot upload snippets, so the provider shells out over SSH; under API-token auth `ssh.username` is mandatory. Without both, use the inline `user_account` path — which is what the minimal example does.

- **Container `features` other than `nesting` need `root@pam`, not an API token.** Proxmox reserves `keyctl`, `fuse`, `mknod` and `mount` for `root@pam`, so under token auth those flags are expected to fail at apply; `nesting` — the one Debian 12's systemd 252 asks for — is expected to work with a token on an unprivileged container, though changing it later may not (the provider then sends every flag). The module cannot see the provider's auth, so this is not caught at plan time. Not yet verified live.

## 🧪 Testing

```bash
cd modules/proxmox/compute
terraform init -backend=false
terraform test                    # 39 plan-mode run blocks, no cluster needed
```

The suite runs entirely offline against a bogus endpoint — the module declares no data sources, precisely so its tests stay runnable without a cluster. It covers the settings cascade, all twelve validation preconditions, the submodule fan-out, and regressions for two bugs that only a live apply could have found.

One test is **opt-in** because it creates real guests:

```bash
terraform test -test-directory=tests/manual -var-file=/path/to/your.tfvars
```

Terraform's test discovery is non-recursive, so `tests/manual/` is never picked up by a bare `terraform test`.

### Verifying against a real cluster

```bash
cd modules/proxmox/compute/examples/discovery
terraform init && terraform plan -out=tfplan     # read-only; creates nothing
terraform show -json tfplan | jq '.planned_values.outputs'

cd ../minimal
terraform apply
terraform plan -detailed-exitcode                # exit 0 = idempotent
terraform destroy
```

Examples pin guest ids into **9900–9999**, prefix names `tfverify-`, and use `tf-verify-*` pools, so anything left behind by an interrupted run is unambiguously identifiable.

## 📖 Documentation

Module inputs, outputs, the full `terraform.yml` schema, and the complete list of validation preconditions live in the [module README](modules/proxmox/compute/README.md).

## 📄 License

MIT — see [LICENSE](LICENSE).
