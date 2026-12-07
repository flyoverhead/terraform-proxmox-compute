# Spec: features passthrough for LXC containers

Intent: `intent.md` in this folder.

## Approach

Add one container setting, `features`, a map that flows through the existing cascade like `ipv4`.
The container submodule takes it as a typed object and emits the provider's `features` block only
when the setting is non-null. `validate.tf` rejects unknown keys and `nesting`/`keyctl`/`mknod` on
privileged containers.

Rejected:

- Five flat keys (`nesting`, `keyctl`, …) in the cascade. They would crowd the settings namespace,
  and a `mount` key would be ambiguous next to future disk mount points.
- Deep merge of `features` across levels. The module's cascade is deliberately shallow (README,
  "How settings resolve"). One exception for one key would surprise callers more than it helps.
- A `def_features` module variable. No other map-typed setting has one, and the default must stay
  "omit the block". `general_settings.features` already covers a fleet-wide value.

## Interfaces

**`terraform.yml`**: a new optional key, valid in `general_settings` and on any container.

```yaml
general_settings:
  features:
    nesting: true

containers:
  docker-01:
    features:            # replaces general_settings.features outright (shallow merge)
      nesting: true
      keyctl: true
      mount: [nfs, cifs]
```

| Key | Type | Meaning |
|---|---|---|
| `nesting` | bool | Allow nested namespaces; what systemd 252+ wants |
| `keyctl` | bool | Allow `keyctl()`; unprivileged containers only (for example Docker) |
| `fuse` | bool | Allow FUSE mounts |
| `mknod` | bool | Allow `mknod()`; unprivileged only; experimental in Proxmox |
| `mount` | list(string) | Allowed mount types; the provider accepts only `nfs` and `cifs` |

An unset key takes the provider default (`false`, or no mount types). An unset `features` emits
no block at all, which is today's behaviour.

**Public-interface changes (flagged):**

- New `terraform.yml` key `features` (additive; no default changes).
- New submodule input `modules/container` `features`:
  `object({nesting = optional(bool), keyctl = optional(bool), fuse = optional(bool),
  mknod = optional(bool), mount = optional(list(string))})`, default `null`.
- New root output `container_features_configured`: per container, whether a `features` block is
  emitted. It exists for tests, mirroring `vm_dns_configured`.
- `resolved_containers` gains a `features` attribute (null by default).
- VMs: `features` is added to the shared defaults map as `null` and appears in
  `resolved_virtual_machines`, but no VM resource reads it. A `features` key on a VM is rejected,
  the same way `cloud_init` on a container is rejected.

**Security property (flagged):** `nesting`, `keyctl`, `fuse`, `mknod` and `mount` widen what a
container can do on its host. The module still enables none of them by default. It passes through
exactly what the caller writes, and rejects `keyctl`/`mknod` (unprivileged-only in Proxmox) and
`nesting` (exposes host procfs/sysfs) on a privileged container. `nesting` was added after the
final review, with the user's approval on 2026-12-07.

**Validation** (two new preconditions in `validate.tf`; 10 exist today, so 12 in total):

1. `<features>` unknown key or bad shape. This covers a resolved `features` that is not a map, a
   key outside the five above, and a VM that declares `features` on itself (inheriting it from
   `general_settings` is fine). Terraform's object conversion drops unknown attributes silently, so without
   this check a typo such as `nestng: true` would be lost without a word.
   - Shape errors on known keys (for example `nesting: "yes"`) fail during submodule type
     conversion. The error names the submodule input, not `terraform.yml`. That is accepted and
     documented.
   - **VM rule, open for review:** `general_settings.features` is legitimately a container
     default. VMs therefore read `features` from the RAW VM config (same pattern as
     `int_containers_declaring_cloud_init_list`), and the inherited value is dropped from VMs in
     `locals.tf`.
2. `<features>` `nesting: true`, `keyctl: true` or `mknod: true` on a container that resolves
   `unprivileged: false`.

## Behaviour

- **No `features` anywhere.** No block is emitted. The plan is byte-identical to today, so existing
  containers show no diff.
- **Partial block** (for example only `nesting: true`). Unset bools are passed as null, and the
  SDK applies `Default: false`. On read, the provider writes every flag back with its value, or
  its default where the API omits it. State then matches config, so the plan stays idempotent.
  This comes from reading provider source v0.111.1 (`containerRead` / schema defaults); no live
  test was possible.
- **Removing `features` after it was applied.** The read path keeps the block in state while any
  flag is non-default, so the next plan shows the block removed. Whether the provider sends a
  reset on block removal is not verified. The documented way to turn flags off is to set them
  `false` explicitly.
- **Token auth.** Proxmox lets only `root@pam` change feature flags other than `nesting`. Under an
  API token, `keyctl`, `fuse`, `mknod` and `mount` are expected to fail at apply with a permission
  error. The module cannot detect the auth type, so this is documented, not validated. Unverified
  live.
- **Changing features on an existing container.** The provider updates the config in place
  (no `ForceNew` on the block). Proxmox applies the flags at the next container start. This is not
  verified live.

## Rollback

- Before release: revert the commit.
- After release, callers can stay on 0.1.x. Within 0.2.x:
  - A caller that never sets `features` sees no change and needs no action.
  - A caller that set it turns flags off with explicit `false` values, applies, and then deletes
    the key.

## Testing

Offline `terraform test`, plan mode, same bogus-endpoint provider. The current 24 runs stay green.
New runs:

| Run | Fixture | Asserts |
|---|---|---|
| `features_absent_emits_no_block` | `fanout.yml` (unchanged) | `container_features_configured[ct] == false`; resolved `features == null` |
| `features_cascade_from_general_settings` | `features.yml` | a container inherits `general_settings.features` |
| `entity_features_replace_general_settings` | `features.yml` | an entity map replaces the general map (shallow); an unset key is absent, not merged |
| `features_block_emitted_when_set` | `features.yml` | `container_features_configured[ct] == true` |
| `vm_ignores_general_features` | `features.yml` | resolved VM `features == null` |
| `unknown_feature_key_rejected` | `bad_features_key.yml` | `expect_failures = [terraform_data.validate]` |
| `vm_declaring_features_rejected` | `vm_features.yml` | `expect_failures` |
| `keyctl_on_privileged_rejected` | `privileged_keyctl.yml` | `expect_failures` |
| `nesting_on_privileged_rejected` | `privileged_nesting.yml` | `expect_failures` (added after final review) |

Expected count: 32 runs; plan.md adds 4 runs for its Review focus inputs, so 36. Gates: `terraform fmt -check -recursive`, `terraform validate` on the
module and on each example, `terraform test`, and the PT pre-commit hook on commit. Live
verification is a manual step recorded in `plan.md` and stays unproven until the user runs it.

## Out of scope

- Changing the default to `nesting: true`.
- Deep-merging `features` across cascade levels.
- Detecting token versus `root@pam` auth.
- Other container settings that are still missing (mount points, device passthrough, `hookscript`).
- A live apply. The cluster is down.
