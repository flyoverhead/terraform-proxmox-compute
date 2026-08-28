# Changelog

All notable changes to this module are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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
