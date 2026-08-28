provider "proxmox" {
  endpoint  = "https://127.0.0.1:8006/"
  api_token = "test@pam!test=00000000-0000-0000-0000-000000000000"
  insecure  = true
}

run "duplicate_vm_id_across_vms_and_containers_is_rejected" {
  command = plan

  variables {
    config_file = "tests/testdata/dup_vmid.yml"
  }

  expect_failures = [terraform_data.validate]
}

run "duplicate_static_ipv4_is_rejected" {
  command = plan

  variables {
    config_file = "tests/testdata/dup_ipv4.yml"
  }

  expect_failures = [terraform_data.validate]
}

run "vm_and_container_sharing_a_name_is_rejected" {
  command = plan

  variables {
    config_file = "tests/testdata/name_collision.yml"
  }

  expect_failures = [terraform_data.validate]
}

run "vm_without_template_id_is_rejected" {
  command = plan

  variables {
    config_file = "tests/testdata/missing_template.yml"
  }

  expect_failures = [terraform_data.validate]
}

run "static_ipv4_without_cidr_suffix_is_rejected" {
  command = plan

  variables {
    config_file = "tests/testdata/bad_ipv4.yml"
  }

  expect_failures = [terraform_data.validate]
}

run "valid_config_passes_all_preconditions" {
  command = plan

  variables {
    config_file = "tests/testdata/inheritance.yml"
  }

  assert {
    condition     = length(output.resolved_virtual_machines) == 2
    error_message = "the valid fixture must plan cleanly with both VMs resolved"
  }
}

run "cloud_init_on_a_guest_off_the_snippet_node_is_rejected" {
  command = plan

  variables {
    config_file = "tests/testdata/cloud_init_offnode.yml"
  }

  expect_failures = [terraform_data.validate]
}

run "cloud_init_on_a_container_is_rejected" {
  command = plan

  variables {
    config_file = "tests/testdata/container_cloud_init.yml"
  }

  expect_failures = [terraform_data.validate]
}

run "resolved_bridge_not_matching_vmbr_pattern_is_rejected" {
  command = plan

  variables {
    config_file = "tests/testdata/bad_bridge.yml"
  }

  expect_failures = [terraform_data.validate]
}

run "cloud_init_on_the_snippet_node_passes_and_containers_ignore_it" {
  command = plan

  variables {
    config_file = "tests/testdata/cloud_init_ok.yml"
  }

  assert {
    condition     = length(proxmox_virtual_environment_file.cloud_init) == 1
    error_message = "the snippet declared in the cloud_init section must be planned"
  }

  assert {
    condition     = output.resolved_virtual_machines["vm-here"].cloud_init == "base"
    error_message = "a general_settings cloud_init must reach the VM"
  }

  assert {
    condition     = output.resolved_containers["ct-here"].cloud_init == null
    error_message = "a general_settings cloud_init must be dropped for containers rather than carried as dead data"
  }
}
