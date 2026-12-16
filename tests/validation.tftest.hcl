mock_provider "oci" {
  mock_data "oci_core_services" {
    defaults = {
      services = [
        {
          id          = "ocid1.service.oc1.phx.mockall"
          cidr_block  = "all-phx-services-in-oracle-services-network"
          name        = "All PHX Services In Oracle Services Network"
          description = "All PHX Services In Oracle Services Network"
        }
      ]
    }
  }

  mock_data "oci_identity_availability_domains" {
    defaults = {
      availability_domains = [
        {
          id             = "ocid1.availabilitydomain.oc1..mockad1"
          name           = "AbCd:US-PHOENIX-1-AD-1"
          compartment_id = "ocid1.compartment.oc1..mockcompartment"
        }
      ]
    }
  }

  mock_data "oci_core_images" {
    defaults = {
      images = [
        {
          id                       = "ocid1.image.oc1.phx.mockol9arm"
          display_name             = "Oracle-Linux-9.5-aarch64-2025.01.01-0"
          operating_system         = "Oracle Linux"
          operating_system_version = "9"
        }
      ]
    }
  }
}

variables {
  compartment_ocid = "ocid1.compartment.oc1..mockcompartment"
  tenancy_ocid     = "ocid1.tenancy.oc1..mocktenancy"
  hermes_image     = "docker.io/nousresearch/hermes-agent:v1.0.0"
}

run "reject_omitted_bastion_allowlist_by_default" {
  command = plan

  expect_failures = [
    var.bastion_client_cidr_block_allow_list,
  ]
}

run "reject_empty_bastion_allowlist_when_creating_bastion" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = []
  }

  expect_failures = [
    var.bastion_client_cidr_block_allow_list,
  ]
}

run "reject_invalid_bastion_allowlist_cidr" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["not-a-cidr"]
  }

  expect_failures = [
    var.bastion_client_cidr_block_allow_list,
  ]
}

run "reject_invalid_bastion_max_session_ttl" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    bastion_max_session_ttl_in_seconds   = 600
  }

  expect_failures = [
    var.bastion_max_session_ttl_in_seconds,
  ]
}

run "reject_existing_subnet_without_existing_vcn" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    existing_subnet_id                   = "ocid1.subnet.oc1.phx.existing"
  }

  expect_failures = [
    var.existing_subnet_id,
  ]
}

run "reject_blank_existing_vcn_id" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    existing_vcn_id                      = "   "
  }

  expect_failures = [
    var.existing_vcn_id,
  ]
}

run "reject_blank_existing_bastion_id" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    existing_bastion_id                  = "   "
  }

  expect_failures = [
    var.existing_bastion_id,
  ]
}

run "reject_blank_compartment_ocid" {
  command = plan

  variables {
    compartment_ocid                     = "   "
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
  }

  expect_failures = [
    var.compartment_ocid,
  ]
}

run "reject_invalid_vcn_cidr_block" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    vcn_cidr_block                       = "not-a-cidr"
  }

  expect_failures = [
    var.vcn_cidr_block,
  ]
}

run "reject_invalid_private_subnet_cidr_block" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    private_subnet_cidr_block            = "2001:db8::/64"
  }

  expect_failures = [
    var.private_subnet_cidr_block,
  ]
}

run "reject_invalid_name_prefix" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    name_prefix                          = "1Invalid_Prefix"
  }

  expect_failures = [
    var.name_prefix,
  ]
}

run "reject_invalid_vcn_flow_logs_retention_duration" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    enable_vcn_flow_logs                 = true
    vcn_flow_logs_retention_duration     = 45
  }

  expect_failures = [
    var.vcn_flow_logs_retention_duration,
  ]
}

run "reject_ocpus_below_minimum" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    ocpus                                = 0
  }

  expect_failures = [
    var.ocpus,
  ]
}

run "reject_ocpus_above_always_free_cap" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    ocpus                                = 5
  }

  expect_failures = [
    var.ocpus,
  ]
}

run "reject_non_integer_ocpus" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    ocpus                                = 2.5
  }

  expect_failures = [
    var.ocpus,
  ]
}

run "reject_memory_below_minimum" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    memory_in_gbs                        = 0
  }

  expect_failures = [
    var.memory_in_gbs,
  ]
}

run "reject_memory_above_always_free_cap" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    memory_in_gbs                        = 25
  }

  expect_failures = [
    var.memory_in_gbs,
  ]
}

run "reject_memory_below_ocpus_ratio" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    ocpus                                = 4
    memory_in_gbs                        = 2
  }

  expect_failures = [
    var.memory_in_gbs,
  ]
}

run "reject_non_integer_memory" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    memory_in_gbs                        = 12.5
  }

  expect_failures = [
    var.memory_in_gbs,
  ]
}

run "reject_boot_volume_below_minimum" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    boot_volume_size_in_gbs              = 49
  }

  expect_failures = [
    var.boot_volume_size_in_gbs,
  ]
}

run "reject_non_integer_boot_volume" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    boot_volume_size_in_gbs              = 50.5
  }

  expect_failures = [
    var.boot_volume_size_in_gbs,
  ]
}

run "reject_data_volume_below_minimum" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    data_volume_size_in_gbs              = 49
  }

  expect_failures = [
    var.data_volume_size_in_gbs,
  ]
}

run "reject_non_integer_data_volume" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    data_volume_size_in_gbs              = 50.5
  }

  expect_failures = [
    var.data_volume_size_in_gbs,
  ]
}

run "reject_combined_storage_above_always_free_cap" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    boot_volume_size_in_gbs              = 50
    data_volume_size_in_gbs              = 151
  }

  expect_failures = [
    var.data_volume_size_in_gbs,
  ]
}

run "reject_combined_storage_above_cap_with_larger_boot_volume" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    boot_volume_size_in_gbs              = 100
    data_volume_size_in_gbs              = 101
  }

  expect_failures = [
    var.data_volume_size_in_gbs,
  ]
}

run "reject_backup_retention_count_below_minimum" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    backup_retention_count               = 0
  }

  expect_failures = [
    var.backup_retention_count,
  ]
}

run "reject_backup_retention_count_above_always_free_cap" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    backup_retention_count               = 5
  }

  expect_failures = [
    var.backup_retention_count,
  ]
}

run "reject_non_integer_backup_retention_count" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    backup_retention_count               = 2.5
  }

  expect_failures = [
    var.backup_retention_count,
  ]
}

run "reject_budget_alert_email_without_tenancy_ocid" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    tenancy_ocid                         = null
    create_dynamic_group                 = false
    budget_alert_email                   = "alerts@example.com"
  }

  expect_failures = [
    var.budget_alert_email,
  ]
}

run "reject_invalid_budget_alert_email" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    tenancy_ocid                         = "ocid1.tenancy.oc1..mocktenancy"
    budget_alert_email                   = "not-an-email"
  }

  expect_failures = [
    var.budget_alert_email,
  ]
}

run "reject_blank_tenancy_ocid" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    tenancy_ocid                         = "   "
  }

  expect_failures = [
    var.tenancy_ocid,
  ]
}

run "reject_blank_availability_domain" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    availability_domain                  = "   "
  }

  expect_failures = [
    var.availability_domain,
  ]
}

run "reject_blank_ssh_public_key" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    ssh_public_key                       = "   "
  }

  expect_failures = [
    var.ssh_public_key,
  ]
}

run "reject_blank_kms_key_id" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    kms_key_id                           = "   "
  }

  expect_failures = [
    var.kms_key_id,
  ]
}

run "reject_create_dynamic_group_without_tenancy_ocid" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    tenancy_ocid                         = null
    create_dynamic_group                 = true
  }

  expect_failures = [
    var.create_dynamic_group,
  ]
}

run "reject_existing_vault_without_secret_allowlist" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    existing_vault_id                    = "ocid1.vault.oc1.phx.existing"
    vault_secret_names                   = []
  }

  expect_failures = [
    var.vault_secret_names,
  ]
}

run "reject_blank_existing_vault_id" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    existing_vault_id                    = "   "
    vault_secret_names                   = ["OPENAI_API_KEY"]
  }

  expect_failures = [
    var.existing_vault_id,
  ]
}

run "reject_blank_vault_secret_name" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    vault_secret_names                   = ["OPENAI_API_KEY", "   "]
  }

  expect_failures = [
    var.vault_secret_names,
  ]
}

run "reject_untrimmed_vault_secret_name" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    vault_secret_names                   = [" OPENAI_API_KEY "]
  }

  expect_failures = [
    var.vault_secret_names,
  ]
}

run "reject_invalid_vault_secret_name_characters" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    vault_secret_names                   = ["BAD'SECRET"]
  }

  expect_failures = [
    var.vault_secret_names,
  ]
}

run "reject_hyphenated_vault_secret_name" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    vault_secret_names                   = ["openrouter-api-key"]
  }

  expect_failures = [
    var.vault_secret_names,
  ]
}

run "reject_digit_prefixed_vault_secret_name" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    vault_secret_names                   = ["123_KEY"]
  }

  expect_failures = [
    var.vault_secret_names,
  ]
}

run "reject_dotted_vault_secret_name" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    vault_secret_names                   = ["api.key"]
  }

  expect_failures = [
    var.vault_secret_names,
  ]
}

run "reject_blank_existing_dynamic_group_name" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    tenancy_ocid                         = null
    create_dynamic_group                 = false
    existing_dynamic_group_name          = "   "
  }

  expect_failures = [
    var.existing_dynamic_group_name,
  ]
}

run "reject_existing_dynamic_group_name_when_creating_dynamic_group" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    create_dynamic_group                 = true
    existing_dynamic_group_name          = "shared-hermes-dg"
  }

  expect_failures = [
    var.existing_dynamic_group_name,
  ]
}

run "reject_empty_hermes_image" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    hermes_image                         = ""
  }

  expect_failures = [
    var.hermes_image,
  ]
}

run "reject_whitespace_hermes_image" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    hermes_image                         = "   "
  }

  expect_failures = [
    var.hermes_image,
  ]
}

run "reject_latest_hermes_image_tag" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    hermes_image                         = "docker.io/nousresearch/hermes-agent:latest"
  }

  expect_failures = [
    var.hermes_image,
  ]
}

run "reject_uppercase_latest_hermes_image_tag" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    hermes_image                         = "docker.io/nousresearch/hermes-agent:LATEST"
  }

  expect_failures = [
    var.hermes_image,
  ]
}

run "reject_untagged_hermes_image" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    hermes_image                         = "docker.io/nousresearch/hermes-agent"
  }

  expect_failures = [
    var.hermes_image,
  ]
}

run "reject_untagged_hermes_image_with_registry_port" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    hermes_image                         = "localhost:5000/nousresearch/hermes-agent"
  }

  expect_failures = [
    var.hermes_image,
  ]
}

run "reject_hermes_image_with_whitespace" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    hermes_image                         = "docker.io/nousresearch/hermes-agent:v1.0.0 extra"
  }

  expect_failures = [
    var.hermes_image,
  ]
}

run "reject_container_pids_limit_below_minimum" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    container_pids_limit                 = 255
  }

  expect_failures = [
    var.container_pids_limit,
  ]
}

run "reject_negative_container_pids_limit" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    container_pids_limit                 = -1
  }

  expect_failures = [
    var.container_pids_limit,
  ]
}

run "reject_container_pids_limit_above_maximum" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    container_pids_limit                 = 8193
  }

  expect_failures = [
    var.container_pids_limit,
  ]
}

run "reject_non_integer_container_pids_limit" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    container_pids_limit                 = 1024.5
  }

  expect_failures = [
    var.container_pids_limit,
  ]
}

run "reject_empty_host_image_id" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    host_image_id                        = ""
  }

  expect_failures = [
    var.host_image_id,
  ]
}

run "reject_whitespace_host_image_id" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    host_image_id                        = "   "
  }

  expect_failures = [
    var.host_image_id,
  ]
}

run "reject_untrimmed_host_image_id" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    host_image_id                        = " ocid1.image.oc1.phx.mockol9arm "
  }

  expect_failures = [
    var.host_image_id,
  ]
}

run "reject_non_image_ocid_host_image_id" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    host_image_id                        = "ocid1.instance.oc1.phx.mockhermes"
  }

  expect_failures = [
    var.host_image_id,
  ]
}

run "reject_prefix_only_host_image_id" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    host_image_id                        = "ocid1.image."
  }

  expect_failures = [
    var.host_image_id,
  ]
}

run "reject_container_image_in_host_image_id" {
  command = plan

  variables {
    bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
    host_image_id                        = "docker.io/nousresearch/hermes-agent:v1.0.4"
  }

  expect_failures = [
    var.host_image_id,
  ]
}
