provider "proxmox" {
  endpoint  = "https://127.0.0.1:8006/"
  api_token = "test@pam!test=00000000-0000-0000-0000-000000000000"
  insecure  = true
}

variables {
  config_file = "tests/testdata/features.yml"
}

run "features_absent_emits_no_block" {
  command = plan

  variables {
    config_file = "tests/testdata/fanout.yml"
  }

  assert {
    condition     = output.resolved_containers["tfverify-ct-01"].features == null
    error_message = "a container with no features anywhere must resolve features to null"
  }

  assert {
    condition     = output.container_features_configured["tfverify-ct-01"] == false
    error_message = "no features block may be emitted when features is unset, or existing containers would diff"
  }
}

run "features_cascade_from_general_settings" {
  command = plan

  assert {
    condition     = output.resolved_containers["ct-inherits"].features.nesting == true
    error_message = "a container must inherit general_settings.features"
  }
}

run "entity_features_replace_general_settings" {
  command = plan

  assert {
    condition     = output.resolved_containers["ct-override"].features.fuse == true
    error_message = "entity-level features must apply"
  }

  assert {
    condition     = !contains(keys(output.resolved_containers["ct-override"].features), "nesting")
    error_message = "the merge is shallow: an entity features map replaces general_settings.features, it does not merge into it"
  }

  assert {
    condition     = output.resolved_containers["ct-override"].features.mount == ["nfs", "cifs"]
    error_message = "mount types must pass through unchanged"
  }
}

run "features_block_emitted_when_set" {
  command = plan

  assert {
    condition     = output.container_features_configured["ct-inherits"] && output.container_features_configured["ct-override"]
    error_message = "a features block must be emitted for every container that resolves features"
  }
}

run "empty_features_map_emits_block" {
  command = plan

  assert {
    condition     = output.container_features_configured["ct-empty"] == true
    error_message = "features: {} must emit a block with every flag at its provider default"
  }
}

run "bare_features_key_emits_no_block" {
  command = plan

  assert {
    condition     = output.resolved_containers["ct-bare"].features == null
    error_message = "fixture precondition: a bare features: key must resolve to null"
  }

  assert {
    condition     = output.container_features_configured["ct-bare"] == false
    error_message = "a null features value must emit no block"
  }
}

run "vm_ignores_general_features" {
  command = plan

  assert {
    condition     = output.resolved_virtual_machines["vm-plain"].features == null
    error_message = "general_settings.features targets containers and must be dropped from VMs"
  }
}
