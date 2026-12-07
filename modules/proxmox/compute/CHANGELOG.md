# Changelog

All notable changes to this module are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-12-07

### Added

- Container `features` setting in `terraform.yml`, valid in
  `general_settings` and per container, passed to the provider's
  `features` block: `nesting`, `keyctl`, `fuse`, `mknod` (bool) and
  `mount` (list of mount types). Unset by default, in which case no block is
  emitted and existing containers plan unchanged. Shallow merge: a
  container's own map replaces the `general_settings` one.
- `container` submodule input `features` (typed object, default `null`) and
  output `features_configured`.
- Root output `container_features_configured`, for testing that unset
  features emit no block.
- Two preconditions in `validate.tf` (twelve in total): unknown or
  misplaced `features` keys (including any `features` declared on a virtual
  machine), and `nesting`/`keyctl`/`mknod` set to `true` on a privileged
  container.
- 15 plan-mode `terraform test` runs (39 in total), in
  `tests/features.tftest.hcl` and `tests/validation.tftest.hcl`.
- `examples/minimal` enables `nesting` on its Debian 12 container.

### Not verified

- No live apply: the test cluster was unavailable. Re-plan idempotency with
  a partial `features` block rests on the provider's v0.111.1 read path
  (schema defaults of `false`), and the `root@pam` requirement for flags
  other than `nesting` under API-token auth is documented, not observed.

## [0.1.0] - 2026-08-28

### Added

- Configuration-driven compute module for Proxmox VE, provisioning QEMU
  virtual machines, LXC containers, a resource pool, and cloud-init
  snippets from a single `terraform.yml`.
- QEMU virtual machines cloned from templates, via the `vm` submodule.
- LXC containers, via the `container` submodule.
- Resource pool and cloud-init snippet file support, including the
  single-node snippet-storage constraint and the SSH prerequisite for
  snippet upload under API-token authentication.
- Three-level settings cascade: `def_*` defaults, `general_settings`,
  entity, resolved once in `locals.tf` before any submodule sees it.
- Seven cross-entity preconditions in `validate.tf` covering duplicate
  guest ids, duplicate static IPv4 addresses, name collisions, missing
  templates, malformed static addresses, dangling/off-node cloud-init
  references, and containers declaring cloud-init.
- Read-only discovery example (`examples/discovery`) for cluster inventory
  ahead of any apply.
- `minimal`, `complete`, and `advanced` examples covering DHCP-only,
  single cloud-init snippet, and multi-snippet/static-addressing
  configurations respectively.
- 24 plan-mode `terraform test` run blocks across `tests/inheritance.tftest.hcl`,
  `tests/validation.tftest.hcl`, and `tests/fanout.tftest.hcl`.
- An opt-in, apply-mode regression test,
  `tests/manual/apply_minimal.tftest.hcl`, excluded from the default test
  discovery path (Terraform's `terraform test` discovery is non-recursive
  and only scans `*.tftest.hcl` files directly under `tests/`) because it
  requires live credentials and creates real guests.

### Fixed

- A bare `nameservers:` key in `terraform.yml` (no value) decodes to `null`
  via `yamldecode()`. Both the `vm` and `container` submodules' dns gates
  used a bare `length(var.nameservers)`, which aborted with "argument must
  not be null" pointing at the submodule rather than the caller's
  `terraform.yml`. Both gates are now null-safe
  (`try(length(var.nameservers), 0) > 0`).

### Verified

- Idempotency proven against a live Proxmox VE 9.2.11 cluster: a
  destroy -> apply -> re-plan cycle returned exit code 0, "No changes.
  Your infrastructure matches the configuration." Teardown was confirmed
  clean on the cluster itself — no guests left in the reserved 9900-9999
  id range, no leftover resource pools, no orphaned volumes.
