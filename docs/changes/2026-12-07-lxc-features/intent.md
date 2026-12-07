# Intent: features passthrough for LXC containers

## Problem

Containers built by this module cannot enable LXC features. The `bpg/proxmox` container resource
has a `features` block, but the module exposes no path to it. Debian 12 and newer templates ship
systemd 252+, and Proxmox warns `Systemd 252 detected. You may need to enable nesting.` The caller
has no way to act on that warning. Workloads that need `keyctl` (Docker in an unprivileged
container), `fuse` (sshfs, rclone, AppImage) or specific mount types (`nfs`, `cifs`) cannot run
either. The module README lists this as a known gap ("No `features` passthrough for containers").

## Outcome

- A caller can set container features in `terraform.yml` at `general_settings` level, per
  container, or both, through the existing `def_*` → `general_settings` → entity cascade.
- At minimum `nesting`, `keyctl`, `fuse` and `mount` are settable. They reach the provider's
  `features` block unchanged.
- A container that sets no features plans exactly as it does today. Existing containers show no
  diff after the upgrade.
- The README gap entry is replaced with documentation of the new setting and its caveats.
- Offline `terraform test` covers the cascade and the passthrough.

## Affected

- Module `modules/proxmox/compute`: `terraform.yml` schema, `locals.tf` cascade, `main.tf` wiring.
- Submodule `modules/container`: a new input and the `features` block on
  `proxmox_virtual_environment_container`.
- Possibly `validate.tf`, if invalid combinations are rejected before any API call.
- Module README, both CHANGELOGs, `tests/`, and possibly one example.
- Callers of the module: the change is additive, so no existing caller needs to change.

## Constraints

- Provider pin `bpg/proxmox ~> 0.111.0` (lock 0.111.1). Its `features` block has `nesting`,
  `keyctl`, `fuse`, `mknod` (bool) and `mount` (list of string), with at most one block.
- Proxmox VE 9.x, tested against 9.2.11.
- **Permissions (to verify live).** Proxmox's container permission check allows only `root@pam` to
  change feature flags other than `nesting`. The module's documented auth is an API token. With a
  token, `nesting` should apply, and `keyctl`, `fuse`, `mount` and `mknod` should fail at apply with
  a 403, which plan-mode tests cannot catch.
- `keyctl` and `mknod` only apply to unprivileged containers. The module default is
  `unprivileged: true`.
- Idempotency proven so far must hold: destroy → apply → re-plan returns no changes, with and
  without features set.
- Tests must stay offline: no data sources, a bogus endpoint.
- Additive interface change, so a minor version bump (0.1.0 → 0.2.0).

## Open questions

Resolved at the intent gate (2026-12-07):

- `mknod` is exposed too, documented as experimental in Proxmox.
- Plan-time rejection applies where the module can see the problem: `keyctl` or `mknod` on a
  privileged container. The token/`root@pam` limit is documented only, because the module cannot
  see the auth type.
- No default change: features stay off (block omitted) unless configured.
- The cluster is down, so no live apply is possible for this change. Live verification is
  recorded as a manual step for the user and marked unproven.

## Links

- Module README, "No `features` passthrough for containers" (`modules/proxmox/compute/README.md`).
- Provider schema: `bpg/proxmox` 0.111.1, `proxmox_virtual_environment_container.features`.
