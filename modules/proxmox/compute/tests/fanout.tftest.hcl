provider "proxmox" {
  endpoint  = "https://127.0.0.1:8006/"
  api_token = "test@pam!test=00000000-0000-0000-0000-000000000000"
  insecure  = true
}

variables {
  config_file = "tests/testdata/fanout.yml"
}

run "one_vm_and_one_container_are_planned" {
  command = plan

  assert {
    condition     = length(output.virtual_machines) == 1
    error_message = "exactly one vm submodule instance must be planned"
  }

  assert {
    condition     = length(output.containers) == 1
    error_message = "exactly one container submodule instance must be planned"
  }
}

run "pool_is_created_when_configured" {
  command = plan

  assert {
    condition     = length(proxmox_virtual_environment_pool.this) == 1
    error_message = "a pool must be created when general_settings.pool is set"
  }
}

run "no_snippets_when_cloud_init_absent" {
  command = plan

  assert {
    condition     = length(proxmox_virtual_environment_file.cloud_init) == 0
    error_message = "no snippet files may be created when the cloud_init section is absent"
  }
}

# Regression guard for the user_account gating bug: fanout.yml sets ssh_keys in
# general_settings and NO username, which is the default. Gating the
# user_account block on username alone dropped the keys silently.
run "ssh_keys_survive_without_a_username" {
  command = plan

  assert {
    condition     = output.resolved_virtual_machines["tfverify-vm-01"].username == null
    error_message = "fixture precondition: this VM must resolve a null username, otherwise the test proves nothing"
  }

  assert {
    condition     = length(output.vm_ssh_keys_applied["tfverify-vm-01"]) == 1
    error_message = "general_settings.ssh_keys must reach the guest even when no username is set"
  }
}

# Regression guard for the empty-dns idempotency bug: fanout.yml leaves
# nameservers/searchdomain unset on tfverify-vm-01, so they resolve to the
# def_* defaults ([] and null). An unconditional dns block plans clean here
# but never converges after a real apply, because Proxmox stores nothing for
# an empty list and the next refresh reads back no block at all. This test
# only covers the plan-time symptom (no dns block should be declared); the
# apply-time drift itself requires a live apply-then-replan cycle and cannot
# be reproduced in plan-only tests.
run "no_dns_block_when_nameservers_and_searchdomain_are_unset" {
  command = plan

  assert {
    condition     = length(output.resolved_virtual_machines["tfverify-vm-01"].nameservers) == 0 && output.resolved_virtual_machines["tfverify-vm-01"].searchdomain == null
    error_message = "fixture precondition: this VM must resolve empty nameservers and a null searchdomain, otherwise the test proves nothing"
  }

  assert {
    condition     = output.vm_dns_configured["tfverify-vm-01"] == false
    error_message = "no dns block may be emitted when neither nameservers nor searchdomain are set"
  }
}

# The container resource exposes a computed ipv4 map, so the operator gets the
# observed address and not just the configured literal "dhcp".
run "container_output_exposes_the_discovered_address" {
  command = plan

  assert {
    condition     = contains(keys(output.containers["tfverify-ct-01"]), "ipv4_address")
    error_message = "the containers output must surface the provider's computed ipv4 attribute as ipv4_address"
  }
}

# Regression guard for a null-nameservers crash: a bare `nameservers:` key in
# terraform.yml (no value) decodes via yamldecode() to null, not []. Both
# submodules' dns gates used a bare length(var.nameservers), which aborts
# with "argument must not be null" the instant that reaches the submodule,
# pointing at modules/vm/main.tf or modules/container/main.tf with no trace
# back to the caller's terraform.yml. Same class of bug as the empty-dns
# idempotency fix above; this fixture proves both submodules plan cleanly
# instead of crashing.
run "null_nameservers_plans_cleanly_for_vm_and_container" {
  command = plan

  variables {
    config_file = "tests/testdata/null_nameservers.yml"
  }

  assert {
    condition     = output.resolved_virtual_machines["tfverify-vm-01"].nameservers == null
    error_message = "fixture precondition: a bare `nameservers:` key must resolve to null, otherwise the test proves nothing"
  }

  assert {
    condition     = output.vm_dns_configured["tfverify-vm-01"] == false
    error_message = "no dns block may be emitted for a VM when nameservers is null and searchdomain is unset"
  }

  assert {
    condition     = length(output.virtual_machines) == 1 && length(output.containers) == 1
    error_message = "both the VM and the container must plan cleanly with a null nameservers value"
  }
}
