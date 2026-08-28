provider "proxmox" {
  endpoint  = "https://127.0.0.1:8006/"
  api_token = "test@pam!test=00000000-0000-0000-0000-000000000000"
  insecure  = true
}

variables {
  config_file = "tests/testdata/inheritance.yml"
}

run "entity_overrides_general_settings" {
  command = plan

  assert {
    condition     = output.resolved_virtual_machines["overridden"].cores == 4
    error_message = "entity-level cores (4) must win over general_settings (8)"
  }
}

run "general_settings_overrides_def_defaults" {
  command = plan

  assert {
    condition     = output.resolved_virtual_machines["inherits-general"].cores == 8
    error_message = "general_settings cores (8) must win over def_cores (2)"
  }
}

run "def_defaults_apply_when_unset_anywhere" {
  command = plan

  assert {
    condition     = output.resolved_virtual_machines["inherits-general"].bridge == "vmbr0"
    error_message = "def_bridge (vmbr0) must apply when set in neither general_settings nor entity"
  }
}

run "containers_share_the_cascade" {
  command = plan

  assert {
    condition     = output.resolved_containers["ct-inherits"].memory == 4096
    error_message = "containers must inherit general_settings memory (4096)"
  }
}

run "entity_name_is_injected" {
  command = plan

  assert {
    condition     = output.resolved_virtual_machines["overridden"].name == "overridden"
    error_message = "the map key must be injected as the entity name"
  }
}

# def_disk_size defaults to null so a cloned VM keeps its template disk. The
# dynamic "disk" block in modules/vm is then omitted entirely; emitting it
# unconditionally risked a second disk, a wrong interface, or an apply failure
# (Proxmox cannot shrink a disk).
run "disk_size_defaults_to_null_so_a_clone_keeps_its_template_disk" {
  command = plan

  assert {
    condition     = output.resolved_virtual_machines["inherits-general"].disk_size == null
    error_message = "def_disk_size must default to null, leaving the template's disk untouched"
  }

  assert {
    condition     = output.resolved_containers["ct-inherits"].disk_size == null
    error_message = "a container with no explicit disk_size must resolve null and take the provider's rootfs default"
  }
}

run "tags_are_sorted_so_an_unsorted_config_cannot_cause_perpetual_drift" {
  command = plan

  assert {
    condition     = output.resolved_virtual_machines["overridden"].tags == tolist(["alpha", "zeta"])
    error_message = "an unsorted tags list in terraform.yml must be sorted during resolution"
  }
}
