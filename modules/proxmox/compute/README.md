# Proxmox compute

Provisions QEMU virtual machines cloned from templates, LXC containers, a
resource pool, and cloud-init snippets from a single `terraform.yml`.

## Prerequisites

- Terraform `>= 1.8`.
- Provider `bpg/proxmox ~> 0.111.0`. The caller declares and configures this
  provider (see [Provider injection](#provider-injection-and-no-data-sources)
  below) — pin it in the caller's `required_providers` block.
- Proxmox VE 9.x. The module has been exercised end-to-end, including a
  destroy/apply/re-plan idempotency cycle, against a live 9.2.11 cluster.
  Proxmox VE 8.x is expected to work — the resources and attributes this
  module uses are unchanged — but it is not actively tested here. Proxmox
  VE 7.x is unsupported.
- An API token whose **Privilege Separation is disabled**, or one that
  carries an explicit ACL granting it the permissions this module needs
  (creating pools, VMs, containers, and — if cloud-init snippets are used —
  uploading files). A privilege-separated token with no ACL does not error:
  it silently returns **empty results** (no nodes, no datastores, no guests),
  which reads like a misconfigured endpoint rather than a permissions
  problem. If discovery or plan comes back suspiciously empty, check the
  token's privilege separation setting first.

## Configuration cascade

Every setting resolves through three levels, once, in `locals.tf`:

```
def_* variable defaults  ->  general_settings  ->  per-entity settings
```

The submodules under `modules/` receive fully-resolved values and contain no
defaulting logic of their own.

Two values are **normalised** during resolution, which is not the same as
defaulting them:

- `tags` are sorted. Proxmox always returns tags in sorted order, so an
  unsorted list in `terraform.yml` would produce a diff on every plan that no
  apply could ever converge.
- `cloud_init` is cleared on containers — see below.

**The cascade is built with `merge()`, and `merge()` is shallow.** Each level
overlays the previous one key-by-key; it does not recurse into map-typed
values. This matters most for `ipv4`, `{address, gateway}`: if an entity sets
`ipv4`, its entire object **replaces** whatever `ipv4` was set at
`general_settings` — it does not combine the two, e.g. taking `gateway` from
`general_settings` and only `address` from the entity. Set the whole `ipv4`
object wherever you set any part of it. The same rule applies to any other
object-typed key an entity overrides.

### The `terraform.yml` schema

Every key below is read by `locals.tf`'s cascade; anything not shown here is
ignored. This corrects the design spec, which omitted `description` and
`os_type` — both are real, resolvable keys.

```yaml
general_settings:
  # placement
  node: pve-01
  pool: tf-managed
  datastore: local-lvm
  snippet_datastore: local          # must have the 'snippets' content type enabled
  bridge: vmbr0
  tags: [terraform]
  description: Managed by Terraform

  # VM defaults
  template_id: 9000
  cores: 2
  cpu_type: x86-64-v2-AES
  memory: 2048
  disk_size: 20                     # omit to keep the clone's template disk — see below
  disk_interface: scsi0
  agent: false                      # the default; see "The agent trap" below before setting this true
  stop_on_destroy: true

  # container defaults
  os_type: unmanaged                 # e.g. debian, ubuntu; provider default is unmanaged
  unprivileged: true
  start_on_boot: true
  interface_name: eth0
  features:                          # optional; omitted = no features block — see "Container features"
    nesting: true

  # cloud-init / initialization defaults
  username: ansible                 # VMs only; ignored for containers, see the asymmetry table
  ssh_keys: []
  nameservers: [10.0.0.1]
  searchdomain: lab.local

cloud_init:                          # optional, may be omitted entirely;
                                     # requires SSH access to the node
  base:
    template: templates/cloud-config.yaml.tftpl   # resolved relative to path.root — see below
    vars:
      packages: [qemu-guest-agent, curl]

virtual_machines:
  web-01:
    vm_id: 9901                      # optional; omit to let Proxmox assign
    cores: 4
    memory: 8192
    ipv4: { address: 10.0.10.11/24, gateway: 10.0.10.1 }
    cloud_init: base                 # key into cloud_init above
    tags: [terraform, web]
  db-01:
    template_id: 9001
    disk_size: 100
    ipv4: { address: dhcp }

containers:
  dns-01:
    vm_id: 9951
    template_file_id: local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst
    os_type: debian
    interface_name: eth0             # provider requires network_interface.name
    cores: 1
    memory: 512
    unprivileged: true
    ipv4: { address: 10.0.10.53/24, gateway: 10.0.10.1 }
  docker-01:
    template_file_id: local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst
    features:                        # replaces general_settings.features outright
      nesting: true
      keyctl: true                   # root@pam only; an API token cannot set it
```

## Virtual machine and container asymmetry

The two guest types are not symmetric, and the differences are surfaced rather
than hidden:

| Setting | Virtual machines | Containers |
|---|---|---|
| `username` | applied to the cloud-init user account | **ignored** — the container resource configures `root` only and has no `username` argument |
| `ssh_keys` | authorised on the named user, or on the image's default user when no `username` is set | authorised on `root` |
| `cloud_init` | attached as user-data | **rejected** — see below |
| `disk_size` | omitting it keeps the template's disk | omitting it takes the provider's rootfs default |
| `features` | **rejected** when set on the VM; a `general_settings` value is dropped | passed to the container's `features` block — see "Container features" |
| `cpu_type`, `disk_interface`, `agent`, `stop_on_destroy` | applied | not applicable |
| `unprivileged`, `start_on_boot`, `os_type`, `interface_name` | not applicable | applied |

`ssh_keys` reaches a virtual machine whether or not `username` is set: the
provider's `initialization.user_account.username` is optional, so a keys-only
account block is valid and the keys land on the image's default user.

**State it plainly, because silently ignoring a configured `username` on a
container would be a trap:** the container resource's
`initialization.user_account` block has only `keys` and `password` in the
provider's own schema (verified against `bpg/proxmox` 0.111.1) — there is no
`username` argument at all, on any provider version this module supports. So
`general_settings.username` (or a per-container `username`) has nowhere to go
on a container and is dropped; `ssh_keys` still reaches the container, but
lands on `root`, never on a named account. If a caller sets `username` on a
container expecting a non-root login, that expectation is simply wrong for
this resource type — there is no configuration that grants it.

## Container features

`features` is a map passed straight to the provider's container `features`
block. It is unset by default, and then no block is emitted at all, so
containers that never set it plan exactly as before.

| Key | Type | Effect |
|---|---|---|
| `nesting` | bool | Nested namespaces; what systemd 252+ asks for (`Systemd 252 detected. You may need to enable nesting.`). Unprivileged containers only: it exposes host procfs/sysfs to the guest |
| `keyctl` | bool | The `keyctl()` system call, for example Docker in a container. Unprivileged containers only |
| `fuse` | bool | FUSE mounts |
| `mknod` | bool | The `mknod()` system call. Unprivileged containers only; experimental in Proxmox |
| `mount` | list(string) | Allowed mount types: `nfs` and/or `cifs`; the provider rejects anything else |

A key left out takes the provider default: `false`, or no mount types.

- **The merge is shallow, as everywhere else.** A container's own `features`
  replaces `general_settings.features` outright; set every flag the container
  needs on the container itself. A bare `features:` key on a container
  decodes to null and opts that container out of `general_settings.features`.
- **API tokens are expected to set `nesting` only, and only on unprivileged
  containers.** Proxmox lets only `root@pam` change the other feature flags,
  and possibly any flag on a privileged container. Under the token auth this
  module documents, `keyctl`, `fuse`, `mknod` and `mount` are expected to fail
  at apply with a permission error. A further caveat: the provider sends only
  the flags that are `true` when it creates a container, but every flag
  (`nesting=1,keyctl=0,…`) when it updates one, so changing `features` on an
  existing container may hit the same permission error even for `nesting`.
  The module cannot see which auth the provider uses, so none of this is
  checked at plan time. None of it is verified against a live cluster yet.
- **Turn flags off explicitly.** Once a flag is applied, set it to `false`
  and apply before deleting the `features` key; whether removing the block
  alone resets the flags on Proxmox is not verified.
- **Changes are expected to take effect at the next container start.** The
  provider updates the container config in place; Proxmox applies feature
  flags when the container starts. Not yet verified against a live cluster.
- Unknown keys, a non-map value, `features` on a virtual machine, and
  `nesting`/`keyctl`/`mknod: true` on a privileged container are rejected at
  plan time.
  A wrong type on a known key (`nesting: "yes"`) fails during type conversion,
  and that error names the container submodule's `features` input rather than
  `terraform.yml`.

## The `agent` trap

`agent` — the module's built-in default is **`false`** (`locals.tf`'s
`int_def_settings.agent`; unlike `cores`, `memory`, `cpu_type`, `bridge` and
`disk_size`, this default is not exposed as its own `def_*` variable, so it
can only be overridden in `general_settings` or per-entity) — controls
whether the provider waits for the QEMU guest agent to report the VM's IP
addresses before the apply is considered complete. Setting `agent: true`
**requires the clone's source template to have qemu-guest-agent installed
and running.** If it does not, nothing errors: the provider blocks for its
full **15-minute** agent timeout waiting for addresses that will never
arrive, then gives up. This is a silent stall, not a failure message — it
cost 15 minutes of live cluster debugging to diagnose during Phase 3, which
is why the module now defaults to `agent: false` rather than assuming every
caller's template runs the agent.

Set `agent: true` only when the clone template genuinely runs
qemu-guest-agent. The direct consequence of leaving the default `agent:
false` (or of the agent being installed but not actually reporting): the
VM's `ipv4_addresses` output will be empty, because that value is read from
the guest agent and nothing else. This is expected, not a bug — see "Output
caveats" below.

## Cloud-init snippets are virtual-machine-only, and single-node

Snippets are uploaded as files and attached to a VM as `user_data_file_id`.
Two consequences the module enforces with preconditions rather than absorbing
silently:

- **A container may not declare `cloud_init`.** There is no container
  equivalent, so accepting it would silently ignore a stated intent. A
  `cloud_init` set in `general_settings` is a shared default aimed at the VMs;
  it is allowed, and dropped from each container's resolved settings so it does
  not linger as dead configuration.
- **A guest referencing `cloud_init` must resolve the same `node` as
  `general_settings.node`.** Snippets upload to that one node. On non-shared
  snippet storage a guest on a different node would reference a volume id that
  does not exist there, and would boot with no user-data or be rejected by the
  API. The module holds no data sources and so cannot detect shared storage;
  it therefore fails loudly instead of guessing. Give the guest the same node,
  or use the inline `username`/`ssh_keys` path.

Snippet upload also needs SSH access to the node: the Proxmox API has no
snippet-upload endpoint, so the provider falls back to SSH, and under API-token
authentication the provider's `ssh.username` is mandatory. Without SSH
configured on the provider, snippets are unavailable entirely — callers who
cannot configure SSH must use the inline `username` + `ssh_keys` + `ipv4`
path instead (this is what `examples/minimal` does).

### Path resolution

Both of the module's file-reading paths are resolved relative to the
**caller's** working directory (`path.root`), never the module's own
directory:

- `cloud_init.<key>.template` is read with
  `templatefile("${path.root}/${each.value.template}", ...)` in `main.tf`.
- `var.config_file` is read with `file(var.config_file)` in `locals.tf`,
  which Terraform also resolves relative to `path.root` when the path is
  relative.

Both conventions agree, which was verified experimentally rather than
assumed. In practice this means a `terraform.yml` or a cloud-init template
referenced from a root module should be written as a path relative to that
root module — see how each `examples/*/main.tf` passes
`config_file = "${path.module}/terraform.yml"`.

## Disk size and cloning

`def_disk_size` defaults to `null`, not a fixed number. A VM is created by
**cloning** a template, and a clone starts out with its template's disk
already attached — emitting a `disk` block on it at all resizes that disk
in place. `null` means *no size is imposed*: the module emits no `disk`
block, and the clone simply keeps whatever disk its template had. Only set
a size when you deliberately want to resize it, and only to a size
**greater than or equal to** the template's own disk size — Proxmox cannot
shrink a disk, and asking it to will fail the apply. Getting this wrong in
the other direction — always emitting a sized disk block "to be explicit" —
risks a second disk, a mismatched interface, or an apply failure on every
clone; the null default avoids all three by construction.

## Validation

`validate.tf` holds the checks that the variable-level `validation` blocks
structurally cannot perform. A value set in `general_settings` or on an entity
never passes through a `def_*` variable, so only a precondition on the
**resolved** value covers all three cascade levels. Currently checked:
duplicate `vm_id` across both guest types, duplicate static IPv4, a name shared
by a VM and a container, a missing `template_id`/`template_file_id`, a static
address without a CIDR suffix or gateway, a dangling `cloud_init` reference,
the two cloud-init rules above, the resolved `bridge` against
`^vmbr[0-9]+$`, an unknown or misplaced `features` key, and `nesting`/`keyctl`/`mknod`
on a privileged container.

`node`, `datastore`, `disk_interface` and `cpu_type` are deliberately **not**
pattern-checked: they are cluster-specific strings with no knowable valid form,
so any regex would reject legitimate values. The provider reports those.

## Output caveats

- VM `ipv4_addresses` comes from the QEMU guest agent, so it is populated only
  where the agent is enabled and running. Best-effort by nature — see
  "The `agent` trap" above for why it is routinely empty.
- Container `ipv4_config` merely **echoes the configured value** — with
  `{address: dhcp}` it is the literal string `"dhcp"`, not an address.
  `ipv4_address` alongside it is the provider's own **discovered** address
  map read back per network device, e.g. `{eth0 = "10.0.10.57"}` — unlike
  VMs, containers need no guest agent for this, so a DHCP lease is directly
  observable.
- `resolved_virtual_machines` and `resolved_containers` are not resource
  attributes at all — they are the fully-resolved `def_* -> general_settings
  -> entity` cascade (`local.int_vm_dict` / `local.int_container_dict`),
  exposed purely so a caller, or a `terraform test` assertion, can inspect or
  assert against the settings a guest actually resolved to without having to
  reverse-engineer them from provider-side attributes.

## Provider injection and no data sources

This module contains **no `provider` block**. The caller declares and
configures the `proxmox` provider (endpoint, authentication, and — if
cloud-init snippets are used — the `ssh` block) and passes it in; every
example under `examples/` shows this. This is deliberate dependency
injection, not an oversight: a provider block embedded in the module would
make the module's authentication the caller's problem to work around instead
of to supply.

For the same architectural reason, the module contains **no data sources**.
A data source reads live cluster state at plan time; embedding one here
would mean `terraform plan` — including every plan-mode `terraform test` run
in `tests/` — reaches out to a real API. The plan-mode tests must be able to
run offline against a fixture provider, so all cluster-state reads (node
lists, datastore occupancy, existing guest ids) live in `examples/discovery`
instead, which is read-only by design and never a dependency of this module.

## Examples

| Example | Purpose |
|---|---|
| [`examples/discovery`](examples/discovery) | Read-only Phase 0: nodes, datastores, guest-id occupancy, templates. Creates nothing |
| [`examples/minimal`](examples/minimal) | One VM, one container, DHCP, no SSH needed |
| [`examples/complete`](examples/complete) | Cloud-init snippet shared by two VMs, plus a container |
| [`examples/advanced`](examples/advanced) | Two snippets, static addressing, per-entity overrides |

Each example creates its own pool (`tf-verify-minimal`, `-complete`,
`-advanced`) so they never collide on a shared pool id.

## Verifying against a real cluster

The plan-mode tests in `tests/` and the `terraform validate`/`terraform
tflint` checks prove the module's logic in isolation, but they cannot prove
it against an actual Proxmox API. This module's behaviour — including
idempotency — has been proven against a live Proxmox VE 9.2.11 cluster,
using the following procedure, safe to repeat:

1. **Discovery first, read-only.** Run `examples/discovery`. It holds only
   data sources, so it needs no apply — `terraform plan -out=plan.tfplan`
   followed by `terraform show -json plan.tfplan` is enough to inventory
   nodes, datastores, and which ids in the reserved range below are already
   occupied, before creating anything.
2. **Plan** one of the other examples (or your own `terraform.yml`) and read
   it before applying.
3. **Apply, then prove idempotency**, in this order:
   `terraform destroy` (clean slate) -> `terraform apply` -> `terraform plan
   -detailed-exitcode`. Exit code `0` on that last plan means "No changes.
   Your infrastructure matches the configuration." — true idempotency, not
   just an apply that didn't error. (Exit code `2` means there is drift;
   `1` means an error.)

Three conventions make stray resources from an interrupted run easy to find
and remove by hand:

- **The reserved guest-id range, 9900-9999.** Every example and test in this
  module uses ids inside it, specifically so a `grep`/manual search for
  guests in that range on the cluster's UI or API finds everything this
  module could have created and nothing else.
- **The `tfverify-` guest-name prefix.**
- **`tf-verify-*` resource pools** (`tf-verify-minimal`, `tf-verify-complete`,
  `tf-verify-advanced`, `tf-verify-manual`) — one per example/test, so a pool
  left behind names exactly which run it came from.

If a leftover guest or pool is ever found matching these markers with no
corresponding Terraform state, it is safe to delete directly on the cluster.

### Repeating it as a regression test

[`tests/manual/apply_minimal.tftest.hcl`](tests/manual/apply_minimal.tftest.hcl)
encodes the apply -> idempotency behaviour above as a `terraform test` run,
using guest ids 9906/9956 so it can never collide with the examples' guests.
It is **opt-in**: it lives in `tests/manual/`, a subdirectory. Terraform's
built-in test discovery (a bare `terraform test`) only scans `*.tftest.hcl`
files directly inside `tests/` — it is non-recursive — so this placement is
what excludes it from the default run, not any special naming or exclusion
list. It also requires live credentials that cannot be committed. Read the comment block at the top
of that file for exactly how to invoke it — in short,
`terraform test -test-directory=tests/manual -var-file=<your untracked tfvars>`
— and be aware before running it that **it creates and destroys real
guests**.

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
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_container"></a> [container](#module\_container) | ./modules/container | n/a |
| <a name="module_vm"></a> [vm](#module\_vm) | ./modules/vm | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [proxmox_virtual_environment_file.cloud_init](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_file) | resource |
| [proxmox_virtual_environment_pool.this](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_pool) | resource |
| [terraform_data.validate](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_config_file"></a> [config\_file](#input\_config\_file) | The configuration yaml file path or filename. | `string` | `"terraform.yml"` | no |
| <a name="input_def_bridge"></a> [def\_bridge](#input\_def\_bridge) | Default network bridge attached to a guest. | `string` | `"vmbr0"` | no |
| <a name="input_def_cores"></a> [def\_cores](#input\_def\_cores) | Default number of CPU cores assigned to a guest when set in neither general\_settings nor the entity. | `number` | `2` | no |
| <a name="input_def_cpu_type"></a> [def\_cpu\_type](#input\_def\_cpu\_type) | Default QEMU CPU type for virtual machines. | `string` | `"x86-64-v2-AES"` | no |
| <a name="input_def_disk_size"></a> [def\_disk\_size](#input\_def\_disk\_size) | Default disk size in GiB assigned to a guest. Null, the default, means no size is imposed: a cloned virtual machine keeps its template's disk and a container takes the provider's own rootfs default. Set a number only to override deliberately — Proxmox cannot shrink a disk, so a default here can turn into an apply failure or an unwanted second disk on a clone. | `number` | `null` | no |
| <a name="input_def_memory"></a> [def\_memory](#input\_def\_memory) | Default dedicated memory in MiB assigned to a guest. | `number` | `2048` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cloud_init_file_ids"></a> [cloud\_init\_file\_ids](#output\_cloud\_init\_file\_ids) | Cloud-init snippet file ids keyed by cloud\_init section key. |
| <a name="output_container_features_configured"></a> [container\_features\_configured](#output\_container\_features\_configured) | Per-container flag for whether a features block is emitted, keyed by entity name. Exposed for testing that unset features leave existing containers untouched. |
| <a name="output_containers"></a> [containers](#output\_containers) | Provisioned containers keyed by entity name. |
| <a name="output_pool_id"></a> [pool\_id](#output\_pool\_id) | Resource pool created for these guests, or null when no pool is configured. |
| <a name="output_resolved_containers"></a> [resolved\_containers](#output\_resolved\_containers) | Container settings after the def\_* -> general\_settings -> entity cascade. Exposed for inspection and testing; not a resource attribute. |
| <a name="output_resolved_virtual_machines"></a> [resolved\_virtual\_machines](#output\_resolved\_virtual\_machines) | Virtual machine settings after the def\_* -> general\_settings -> entity cascade. Exposed for inspection and testing; not a resource attribute. |
| <a name="output_virtual_machines"></a> [virtual\_machines](#output\_virtual\_machines) | Provisioned virtual machines keyed by entity name. |
| <a name="output_vm_dns_configured"></a> [vm\_dns\_configured](#output\_vm\_dns\_configured) | Per-virtual-machine flag for whether a dns block is emitted, keyed by entity name. Exposed for regression testing of the empty-dns idempotency bug. |
| <a name="output_vm_ssh_keys_applied"></a> [vm\_ssh\_keys\_applied](#output\_vm\_ssh\_keys\_applied) | Per-virtual-machine SSH public keys that actually reach the cloud-init user\_account block, keyed by entity name. Exposed for inspection and regression testing; public keys are not secrets. |
<!-- END_TF_DOCS -->
