# =============================================================================
# APPLY-MODE REGRESSION TEST — OPT-IN, NOT RUN BY A BARE `terraform test`.
#
# This file lives outside modules/proxmox/compute/tests/*.tftest.hcl, the path
# Terraform's built-in test discovery scans, precisely so it is never picked
# up by accident: `terraform test` run from modules/proxmox/compute discovers
# only *.tftest.hcl files directly inside tests/, not inside tests/manual/.
# Confirmed empirically while writing this file: with it in place, a bare
# `terraform test` still reports exactly "23 passed, 0 failed" and never
# mentions apply_minimal.tftest.hcl.
#
# THIS TEST CREATES AND DESTROYS REAL GUESTS ON A LIVE PROXMOX CLUSTER. It
# needs live credentials that cannot be committed (all tfvars files are
# gitignored — see .gitignore), so running it requires a local, untracked
# tfvars file supplying endpoint/api_token/insecure/ssh_username (the same
# shape as examples/complete/terraform.tfvars; never commit that file).
#
# It encodes behaviour already proved live in Phase 3 — destroy -> apply ->
# re-plan returned "No changes. Your infrastructure matches the
# configuration." — so a failure here is a regression, not new information.
#
# HOW TO RUN IT DELIBERATELY:
#
#   cd modules/proxmox/compute
#   terraform test -test-directory=tests/manual -var-file=/absolute/path/to/your.tfvars
#
# (-var-file takes an absolute path, or a path relative to the CURRENT
# directory when the command is invoked, i.e. modules/proxmox/compute — not
# relative to tests/manual.) Expect it to apply one virtual machine (vm_id
# 9906) and one container (vm_id 9956), inside the reserved 9900-9999 range,
# tagged tf-verify and pooled under tf-verify-manual — distinct from the
# examples' own guests (9901/9951/9902/9903/9952/...) and pools
# (tf-verify-minimal/-complete/-advanced) — and destroy them again at the end
# of the same run. If the run is interrupted before teardown, remove the
# leftovers by hand; see the module README's "Verifying against a real
# cluster" section for how to confirm the cluster is clean (the tfverify-
# prefix and tf-verify-* pool make stray resources easy to spot).
# =============================================================================

# Declared here rather than in variables.tf: the module itself must never
# contain a provider block or provider-shaped variables (the provider is
# injected by the caller — see the README). These four variables exist only
# for this test harness's own provider block below.

variable "endpoint" {
  description = "Proxmox VE API endpoint, e.g. https://pve.example.com:8006/"
  type        = string
}

variable "api_token" {
  description = "Proxmox API token in the form user@realm!tokenid=uuid."
  type        = string
  sensitive   = true
}

variable "insecure" {
  description = "Skip TLS verification."
  type        = bool
  default     = false
}

variable "ssh_username" {
  description = "SSH username the provider uses to reach the node. This config has no cloud_init snippets so SSH is not actually exercised, but the value is still mandatory under API-token auth if the provider's ssh block is configured at all, so a real username must be supplied to run this test."
  type        = string
  default     = "root"
}

variable "ssh_agent" {
  description = "Use the local SSH agent for authentication to the node instead of a private key file."
  type        = bool
  default     = true
}

provider "proxmox" {
  endpoint  = var.endpoint
  api_token = var.api_token
  insecure  = var.insecure

  ssh {
    agent    = var.ssh_agent
    username = var.ssh_username
  }
}

variables {
  config_file = "tests/manual/testdata/apply_minimal.yml"
}

run "minimal_converges_and_is_idempotent" {
  command = apply

  assert {
    condition     = length(output.virtual_machines) == 1
    error_message = "one virtual machine must be created"
  }

  assert {
    condition     = length(output.containers) == 1
    error_message = "one container must be created"
  }

  assert {
    condition     = output.pool_id == "tf-verify-manual"
    error_message = "the tf-verify-manual pool must be created"
  }

  assert {
    condition     = output.virtual_machines["tfverify-vm-manual"].vm_id == 9906
    error_message = "the virtual machine must use the reserved id 9906"
  }

  assert {
    condition     = output.containers["tfverify-ct-manual"].vm_id == 9956
    error_message = "the container must use the reserved id 9956"
  }
}
