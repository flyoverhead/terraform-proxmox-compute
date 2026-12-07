# Plan: features passthrough for LXC containers

Tier: feature. Spec: `spec.md` in this folder.

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans (inline) or
> superpowers:subagent-driven-development. Steps use checkbox (`- [ ]`) syntax.

**Goal:** a `features` map in `terraform.yml` that reaches the provider's container `features`
block through the existing cascade, with plan-time rejection of unknown keys, VM-declared features
and `keyctl`/`mknod` on privileged containers.

**Architecture:** `locals.tf` adds `features = null` to the defaults and nulls it on VMs. The
`container` submodule takes a typed object and emits a dynamic `features` block. `validate.tf`
gains two preconditions. A root output `container_features_configured` makes the emitted block
testable offline.

**Tech stack:** Terraform 1.17.3 (module floor `>=1.8`), `bpg/proxmox` 0.111.1, `terraform test`
in plan mode against a bogus endpoint.

Paths below are relative to `modules/proxmox/compute/` unless they start with `docs/` or are a
repository-root file.

## Global constraints

- Additive interface only. A container without `features` must plan exactly as today.
- No data sources. Tests stay offline.
- Fixtures use YAML block mappings. The PT baseline yamllint forbids flow mappings; flow sequences
  (`[nfs, cifs]`) are allowed, as in `inheritance.yml`.
- Allowed feature keys, exactly: `nesting`, `keyctl`, `fuse`, `mknod`, `mount`.
- Comments: only a non-obvious why, one line where possible.
- Example guest ids stay in 9900–9999, names `tfverify-`.

## Review focus

Input classes the spec implies but its test table does not pin, and where each is pinned:

1. `features: {}` (empty map). The block is emitted with every flag at its default, and the plan
   is clean. Task 1, run `empty_features_map_emits_block`.
2. A bare `features:` key (YAML null). It resolves to null: no block, and it clears an inherited
   `general_settings.features` (shallow merge), the same class as the null-nameservers bug. Task 1, run `bare_features_key_emits_no_block`.
3. `features` as a list or string (`features: [nesting]`). The precondition must report it rather
   than crash in `keys()`. Task 2, run `features_not_a_map_rejected`.
4. `unprivileged: false` in `general_settings` with `keyctl: true` on the entity. The check must
   read resolved values. Task 2, fixture `privileged_keyctl.yml` sets privilege at the general
   level.
5. `keyctl: false` on a privileged container must be allowed: only `true` is rejected. Task 2,
   run `keyctl_false_on_privileged_allowed`.

## Tasks

### Task 1: cascade, submodule block, test output

**Files:** modify `locals.tf`, `main.tf` (`module "container"`), `outputs.tf`,
`modules/container/{variables,main,outputs}.tf`. Create `tests/features.tftest.hcl`,
`tests/testdata/features.yml`.

**Produces:**
- Submodule input `features`: `object({nesting = optional(bool), keyctl = optional(bool), fuse =
  optional(bool), mknod = optional(bool), mount = optional(list(string))})`, default `null`.
- Submodule output `features_configured` (bool):
  `length(try(proxmox_virtual_environment_container.this.features, [])) > 0`, read back from the
  resource like `modules/vm` `dns_configured`.
- Root output `container_features_configured`: `{ for name, ct in module.container : name =>
  ct.features_configured }`.

- [ ] **Step 1: Write the fixture and the failing tests.**
  - `features.yml`:
    - `general_settings.features` = block mapping `nesting: true`.
    - `ct-inherits`: no `features`.
    - `ct-override`: `features` with `fuse: true` and `mount: [nfs, cifs]`.
    - `ct-empty`: `features: {}`. This one exception is allowed: an empty flow mapping is
      permitted by yamllint's `forbid: non-empty`. If the baseline rejects it, use a bare key
      plus a comment.
    - `ct-bare`: bare `features:`.
    - A VM `vm-plain`: no `features`, `template_id: 9000`.
    - Distinct `vm_id`s 9901–9905 and `template_file_id` as in `fanout.yml`.
  - Runs in `tests/features.tftest.hcl` (provider block copied from `fanout.tftest.hcl`):
    - `features_absent_emits_no_block` (`config_file = tests/testdata/fanout.yml`):
      `output.container_features_configured["tfverify-ct-01"] == false` and
      `output.resolved_containers["tfverify-ct-01"].features == null`.
    - `features_cascade_from_general_settings`:
      `output.resolved_containers["ct-inherits"].features.nesting == true`.
    - `entity_features_replace_general_settings`:
      `output.resolved_containers["ct-override"].features.fuse == true`,
      `!contains(keys(output.resolved_containers["ct-override"].features), "nesting")` and
      `output.resolved_containers["ct-override"].features.mount == ["nfs", "cifs"]`.
    - `features_block_emitted_when_set`: `container_features_configured` is `true` for
      `ct-inherits` and `ct-override`.
    - `empty_features_map_emits_block`: `container_features_configured["ct-empty"] == true`.
    - `bare_features_key_emits_no_block`: `resolved_containers["ct-bare"].features == null` and
      `container_features_configured["ct-bare"] == false`.
    - `vm_ignores_general_features`: `resolved_virtual_machines["vm-plain"].features == null`.
- [ ] **Step 2: Run the new tests and check they fail.** Run `terraform test
  -filter=tests/features.tftest.hcl`. Expected: fail on the unknown output
  `container_features_configured` / attribute `features`.
- [ ] **Step 3: Implement.**
  - `locals.tf`: add `features = null` under container defaults in `int_def_settings`, and
    `features = null` in the `int_vm_dict` overlay, next to the existing `cloud_init = null`
    pattern on containers.
  - `main.tf`: pass `features = each.value.features`.
  - Submodule:
    - Add the input and the `dynamic "features"` block. `for_each = var.features == null ? [] :
      [var.features]`, with each attribute passed through unchanged; null takes the provider
      default `false`.
    - Add the output and the root output.
- [ ] **Step 4: Run all tests.** Run `terraform test`. Expected: `31 passed, 0 failed` (24 + 7).

**Done when:** all 31 runs pass, and `fanout.yml` (no features) still plans with no `features`
block.

### Task 2: validation preconditions

**Files:** modify `validate.tf` and `tests/validation.tftest.hcl`. Create
`tests/testdata/{bad_features_key,features_not_a_map,vm_features,privileged_keyctl,privileged_keyctl_false}.yml`.

**Consumes:** `local.int_container_dict[*].features` and `.unprivileged` from Task 1;
`local.int_raw_config.virtual_machines`.

- [ ] **Step 1: Write the fixtures and the failing runs.** Each fixture holds the minimum to trip
  exactly one check:
  - `bad_features_key.yml`: a container with `features` `nestng: true`.
  - `features_not_a_map.yml`: a container with `features: [nesting]`.
  - `vm_features.yml`: a VM with `features` `nesting: true`.
  - `privileged_keyctl.yml`: `general_settings.unprivileged: false`, and a container with
    `features` `keyctl: true`.
  - `privileged_keyctl_false.yml`: the same, with `keyctl: false` and `mknod: false`.

  Runs:
  - `unknown_feature_key_rejected`, `features_not_a_map_rejected`, `vm_declaring_features_rejected`
    and `keyctl_on_privileged_rejected`, each with `expect_failures = [terraform_data.validate]`.
  - `keyctl_false_on_privileged_allowed`, asserting `length(output.containers) == 1`.
- [ ] **Step 2: Run the new runs and check they fail.** Run `terraform test
  -filter=tests/validation.tftest.hcl`. Expected:
  - The four rejection runs fail, because no precondition fires.
  - `features_not_a_map` may instead fail on type conversion in the submodule. That is still a
    failure of the run as specified.
- [ ] **Step 3: Implement in `validate.tf`.**
  - `int_bad_features_list`: names of containers whose resolved `features` is non-null and either
    `!can(keys(f))` or `length(setsubtract(keys(f), ["nesting","keyctl","fuse","mknod","mount"])) > 0`.
    It also includes VMs whose RAW config has `features` non-null. Read raw VM config, because
    `general_settings.features` legitimately targets containers.
  - `int_privileged_features_list`: containers with `unprivileged == false` and
    `try(f.keyctl, false) == true || try(f.mknod, false) == true`.
  - Two preconditions in the existing `***` heredoc style:
    - `<features>`: lists the allowed keys and the offenders, and says VMs do not take
      `features`.
    - `<features>`: says `keyctl`/`mknod` need an unprivileged container, and lists the
      offenders.
- [ ] **Step 4: Run all tests.** Run `terraform test`. Expected: `36 passed, 0 failed`.

**Done when:** 36/36 pass and the `privileged_keyctl` failure message names the container.

### Task 3: documentation, example, changelogs

**Files:**
- Module: `README.md`, `CHANGELOG.md`, `examples/minimal/terraform.yml`.
- Repository root: `README.md`, `CHANGELOG.md`.

**Decision (mine):** add `features` → `nesting: true` to the minimal example's container. It is
the Debian 12 / systemd 252 case the gap describes, `nesting` is the one flag an API token may
set, and it makes the manual live check below runnable as written.

- [ ] **Step 1: Update the module README.**
  - Add `features` to the `terraform.yml` schema block.
  - Add a "Container features" section covering: the key table, the shallow-merge replacement,
    the token/`root@pam` limit (unverified live), turning flags off with explicit `false`, VM
    rejection, and that type errors on known keys surface at the submodule input.
  - Add both preconditions to the list.
  - Delete the "No `features` passthrough" limitation.
  - Regenerate the inputs/outputs table by hand. `terraform-docs` is not installed. Run
    `command -v terraform-docs` first, and use it if present.
- [ ] **Step 2: Update the root README.**
  - Tests badge and text: 24 → 36.
  - Preconditions: "nine" → "twelve". 10 existed already, so the old "nine" was stale.
  - Version badge: 0.2.0.
  - Remove the "no `features` passthrough" line under Gotchas and add a token-limit gotcha.
- [ ] **Step 3: Update the CHANGELOGs.**
  - Module `CHANGELOG.md`: add `## [0.2.0] - 2026-12-07` with Added, the feature and the two
    preconditions.
  - Root `CHANGELOG.md`: rename `## [Unreleased]` to `## 2026-08-28`, the date of the initial
    module release. Your rules ban "Unreleased". Add `## 2026-12-07` above it.
- [ ] **Step 4: Validate the example.** Run `terraform -chdir=examples/minimal init
  -backend=false && terraform -chdir=examples/minimal validate`. Expected: `Success!`.

**Done when:** the two READMEs and the code agree on keys, counts and version, and no
"Unreleased" remains: `grep -rn Unreleased CHANGELOG.md modules/` is empty.

## Verification

Run from the repository root:

```bash
cd modules/proxmox/compute
terraform fmt -check -recursive                                  # no output, exit 0
terraform init -backend=false && terraform validate              # Success!
terraform test                                                   # 39 passed, 0 failed (36 planned + 3 from final review, see Deviations)
for e in minimal complete advanced discovery; do terraform -chdir=examples/$e init -backend=false >/dev/null && terraform -chdir=examples/$e validate; done
cd - && git add -A && ~/.pre-commit/hooks/pre-commit             # PT baseline lint on changed files
```

Known limit of the last gate: the PT container cannot resolve `bpg/proxmox`, so
`terraform_validate`, `terraform_tflint` and `terraform_docs` may fail there for that reason. In
that case the local `terraform validate` above is the gate of record, and the report says so.

**Manual live check (user, once Proxmox is back; unproven until run):**

```bash
cd modules/proxmox/compute/examples/minimal
terraform apply                         # nesting via API token should succeed
terraform plan -detailed-exitcode       # exit 0 = idempotent with a partial features block
terraform destroy
```

Optionally, set `keyctl: true` on the container and re-apply under the token. A permission error
mentioning `root@pam` confirms the documented limit.

**Commits:** none until you ask. On your yes: one squashed `feat(container): add features
passthrough for LXC containers` commit with `git commit -s`, including `docs/changes/2026-12-07-lxc-features/`.

## Deviations

- 2026-12-07: final review: the privileged check normalises quoted booleans with `tobool()`
  (`keyctl: "true"`, `unprivileged: "false"` bypassed it). Two runs added:
  `quoted_keyctl_on_privileged_rejected` and `mknod_on_quoted_privileged_rejected`; 38 in total.
- 2026-12-07: final review: docs corrected.
  - The `mount` values are `nfs`/`cifs` only (provider validation).
  - Token support for `nesting` is caveated: unprivileged containers only, update path sends all
    flags, unverified.
  - A bare `features:` key clears the inherited value.
  - The `keyctl` schema example is marked `root@pam` only.
- 2026-12-07: final review: `tests/manual/testdata/apply_minimal.yml` gains `features.nesting`,
  so the opt-in apply harness proves re-plan idempotency of a partial block.
- 2026-12-07: final review (user-approved): the privileged precondition also rejects
  `nesting: true`, because it exposes host procfs/sysfs on a privileged container. Run
  `nesting_on_privileged_rejected` added; 39 in total. The spec was updated to match.
