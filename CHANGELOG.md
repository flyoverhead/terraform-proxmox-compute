# Changelog

All notable changes to this project are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## 2026-12-07

### Added

- `modules/proxmox/compute` (v0.2.0): container `features` passthrough
  (`nesting`, `keyctl`, `fuse`, `mknod`, `mount`) through the settings
  cascade, with plan-time rejection of unknown keys, `features` on virtual
  machines, and `nesting`/`keyctl`/`mknod` on privileged containers. See
  [`modules/proxmox/compute/CHANGELOG.md`](modules/proxmox/compute/CHANGELOG.md).
  Change artifacts: [`docs/changes/2026-12-07-lxc-features/`](docs/changes/2026-12-07-lxc-features/).

## 2026-08-28

### Added

- Initial repository scaffolding and PT linter configuration.
- `modules/proxmox/compute` (v0.1.0): a configuration-driven Terraform module
  for Proxmox VE that provisions QEMU virtual machines, LXC containers, a
  resource pool, and cloud-init snippets from a single `terraform.yml`, via
  a three-level `def_*` -> `general_settings` -> entity settings cascade.
  See [`modules/proxmox/compute/CHANGELOG.md`](modules/proxmox/compute/CHANGELOG.md)
  for the full history, including:
  - `vm` and `container` submodules, with no defaulting logic of their own.
  - Seven cross-entity validation preconditions (duplicate guest ids,
    duplicate static IPv4, name collisions, missing templates, malformed
    static addresses, and the cloud-init/off-node and container/cloud-init
    rules).
  - Discovery, minimal, complete, and advanced examples.
  - 24 plan-mode `terraform test` run blocks, plus an opt-in apply-mode
    regression test (`tests/manual/apply_minimal.tftest.hcl`) requiring live
    credentials.
  - A module README documenting the settings cascade (and that `merge()` is
    shallow), the full `terraform.yml` schema, the container/VM
    `user_account` asymmetry, the guest-agent stall trap, the null
    `disk_size` default, cloud-init's SSH and single-node requirements,
    caller-relative path resolution, output caveats, and the procedure for
    verifying against a real cluster.
  - Idempotency verified against a live Proxmox VE 9.2.11 cluster: a
    destroy -> apply -> re-plan cycle exited 0 with no changes, and teardown
    was confirmed clean on the cluster itself.
