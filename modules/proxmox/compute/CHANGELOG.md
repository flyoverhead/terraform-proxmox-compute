# Changelog

Changes to `modules/proxmox/compute` that affect its callers, newest first.

## 2026-08-28

### Added

- Configuration-driven compute module for Proxmox VE: QEMU virtual machines cloned from
  templates (`vm` submodule), LXC containers (`container` submodule), a resource pool and
  cloud-init snippet files, all from a single `terraform.yml`. Idempotency verified against
  Proxmox VE 9.2.11: destroy, apply and re-plan report no changes. — @flyoverhead
  **Action:** none
- Three-level settings cascade: `def_*` defaults, then `general_settings`, then the entity,
  resolved once in `locals.tf`. `merge()` is shallow: a nested map set at a lower level
  replaces the whole map. — @flyoverhead
  **Action:** none
- Seven cross-entity preconditions in `validate.tf`: duplicate guest ids, duplicate static
  IPv4 addresses, name collisions, missing templates, malformed static addresses,
  dangling or off-node cloud-init references, and containers declaring cloud-init. A plan
  fails on the first one hit. — @flyoverhead
  **Action:** none
- Cloud-init snippets need SSH access to the node under API-token authentication and
  snippet storage on a single node. — @flyoverhead
  **Action:** before using `cloud_init`, configure the provider's `ssh` block (`ssh.username`
  is mandatory under API-token auth); without SSH, use the inline `username` + `ssh_keys` +
  `ipv4` path as `examples/minimal` does.
- A bare `nameservers:` key (no value) in `terraform.yml` means no nameservers, for both
  VMs and containers. — @flyoverhead
  **Action:** none
- Examples: read-only `discovery` (cluster inventory before any apply), `minimal`
  (DHCP only), `complete` (one cloud-init snippet) and `advanced` (several snippets, static
  addressing). — @flyoverhead
  **Action:** none
