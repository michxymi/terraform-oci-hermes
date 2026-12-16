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

  mock_data "oci_core_subnet" {
    defaults = {
      id         = "ocid1.subnet.oc1.phx.existing"
      cidr_block = "10.20.1.0/24"
      vcn_id     = "ocid1.vcn.oc1.phx.existing"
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

  mock_resource "oci_core_instance" {
    defaults = {
      id         = "ocid1.instance.oc1.phx.mockhermes"
      private_ip = "10.0.1.10"
    }
  }

  mock_resource "oci_bastion_bastion" {
    defaults = {
      id = "ocid1.bastion.oc1.phx.mockmanaged"
    }
  }

  mock_resource "oci_core_volume" {
    defaults = {
      kms_key_id = null
    }
  }
}

mock_provider "oci" {
  alias = "lifecycle"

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

  mock_data "oci_core_subnet" {
    defaults = {
      id         = "ocid1.subnet.oc1.phx.existing"
      cidr_block = "10.20.1.0/24"
      vcn_id     = "ocid1.vcn.oc1.phx.existing"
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

  mock_resource "oci_core_instance" {
    defaults = {
      private_ip = "10.0.1.10"
    }
  }

  mock_resource "oci_bastion_bastion" {
    defaults = {
      id = "ocid1.bastion.oc1.phx.mockmanaged"
    }
  }

  mock_resource "oci_core_volume" {
    defaults = {
      kms_key_id = null
    }
  }
}

variables {
  compartment_ocid                     = "ocid1.compartment.oc1..mockcompartment"
  tenancy_ocid                         = "ocid1.tenancy.oc1..mocktenancy"
  bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
  hermes_image                         = "docker.io/nousresearch/hermes-agent:v1.0.0"
}

run "default_hermes_host_compute" {
  command = apply

  assert {
    condition     = oci_core_instance.hermes.compartment_id == "ocid1.compartment.oc1..mockcompartment"
    error_message = "Hermes Host must be provisioned in the Target Compartment."
  }

  assert {
    condition     = oci_core_instance.hermes.availability_domain == "AbCd:US-PHOENIX-1-AD-1"
    error_message = "Hermes Host must default to the first availability domain in the Target Compartment."
  }

  assert {
    condition     = oci_core_instance.hermes.shape == "VM.Standard.A1.Flex"
    error_message = "Hermes Host must use the VM.Standard.A1.Flex ARM64 shape."
  }

  assert {
    condition = (
      oci_core_instance.hermes.shape_config[0].ocpus == 2 &&
      oci_core_instance.hermes.shape_config[0].memory_in_gbs == 12
    )
    error_message = "Hermes Host must default to half PAYG Always Free compute sizing (2 OCPUs, 12 GB RAM)."
  }

  assert {
    condition = (
      length(data.oci_core_images.oracle_linux_9) == 1 &&
      data.oci_core_images.oracle_linux_9[0].state == "AVAILABLE" &&
      anytrue([
        for f in data.oci_core_images.oracle_linux_9[0].filter : (
          f.name == "display_name" &&
          f.regex == true &&
          length(f.values) == 1 &&
          can(regex(f.values[0], "Oracle-Linux-9.5-aarch64-2025.01.01-0")) &&
          !can(regex(f.values[0], "Oracle-Linux-9.5-aarch64-Minimal-2025.01.01-0")) &&
          !can(regex(f.values[0], "Oracle-Linux-9.5-aarch64-2025.01.01-0-OKE-1.31.1-740")) &&
          !can(regex(f.values[0], "Oracle-Linux-9.5-aarch64-STIG-2025.01.01-0"))
        )
      ])
    )
    error_message = "Oracle Linux 9 ARM64 image lookup must execute when host_image_id is null and filter for AVAILABLE standard Oracle-Linux-9.x-aarch64 platform images while excluding Minimal, OKE, and STIG variants."
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].source_type == "image" &&
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockol9arm" &&
      oci_core_instance.hermes.source_details[0].boot_volume_size_in_gbs == "50" &&
      oci_core_instance.hermes.source_details[0].kms_key_id == null &&
      oci_core_instance.hermes.preserve_boot_volume == false
    )
    error_message = "Hermes Host must boot from the Oracle Linux 9 ARM64 image on an ephemeral 50 GB Boot Volume using Oracle-managed encryption by default."
  }

  assert {
    condition = (
      oci_core_instance.hermes.create_vnic_details[0].subnet_id == oci_core_subnet.private[0].id &&
      oci_core_instance.hermes.create_vnic_details[0].assign_public_ip == "false" &&
      oci_core_instance.hermes.create_vnic_details[0].nsg_ids == toset([oci_core_network_security_group.hermes.id])
    )
    error_message = "Hermes Host VNIC must reside in the private subnet with public IP disabled and the Hermes Host NSG attached."
  }

  assert {
    condition = (
      oci_core_instance.hermes.agent_config[0].are_all_plugins_disabled == false &&
      oci_core_instance.hermes.agent_config[0].is_management_disabled == false &&
      oci_core_instance.hermes.agent_config[0].is_monitoring_disabled == false &&
      anytrue([
        for p in oci_core_instance.hermes.agent_config[0].plugins_config :
        p.name == "Bastion" && p.desired_state == "ENABLED"
      ]) &&
      anytrue([
        for p in oci_core_instance.hermes.agent_config[0].plugins_config :
        p.name == "Compute Instance Monitoring" && p.desired_state == "ENABLED"
      ])
    )
    error_message = "Hermes Host must enable Oracle Cloud Agent Bastion and Compute Instance Monitoring plugins."
  }

  assert {
    condition     = !contains(keys(coalesce(oci_core_instance.hermes.metadata, {})), "ssh_authorized_keys")
    error_message = "Hermes Host must not configure static ssh_authorized_keys in metadata by default."
  }

  assert {
    condition = (
      output.instance_id == "ocid1.instance.oc1.phx.mockhermes" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockol9arm" &&
      output.instance_private_ip == "10.0.1.10" &&
      output.availability_domain == "AbCd:US-PHOENIX-1-AD-1"
    )
    error_message = "Compute outputs must expose Hermes Host instance ID, active image OCID, private IP, and availability domain."
  }
}

run "default_data_volume_and_always_free_backup_policy" {
  command = apply

  assert {
    condition = (
      oci_core_volume.data.compartment_id == "ocid1.compartment.oc1..mockcompartment" &&
      oci_core_volume.data.availability_domain == "AbCd:US-PHOENIX-1-AD-1" &&
      oci_core_volume.data.size_in_gbs == "50" &&
      oci_core_volume.data.kms_key_id == null
    )
    error_message = "Data Volume must default to 50 GB in the Hermes Host availability domain with Oracle-managed encryption."
  }

  assert {
    condition = (
      oci_core_volume_attachment.data.attachment_type == "paravirtualized" &&
      oci_core_volume_attachment.data.instance_id == oci_core_instance.hermes.id &&
      oci_core_volume_attachment.data.volume_id == oci_core_volume.data.id &&
      oci_core_volume_attachment.data.device == "/dev/oracleoci/oraclevdb" &&
      oci_core_volume_attachment.data.is_pv_encryption_in_transit_enabled == true
    )
    error_message = "Data Volume must attach paravirtualized to the Hermes Host at /dev/oracleoci/oraclevdb with in-transit encryption enabled."
  }

  assert {
    condition = (
      oci_core_volume_backup_policy.data.compartment_id == "ocid1.compartment.oc1..mockcompartment" &&
      length(oci_core_volume_backup_policy.data.schedules) == 1 &&
      one(oci_core_volume_backup_policy.data.schedules).backup_type == "INCREMENTAL" &&
      one(oci_core_volume_backup_policy.data.schedules).period == "ONE_WEEK" &&
      one(oci_core_volume_backup_policy.data.schedules).retention_seconds == 1209600 &&
      one(oci_core_volume_backup_policy.data.schedules).time_zone == "UTC"
    )
    error_message = "Custom Data Volume backup policy must default to 2 weekly incremental backups (1209600s / 14-day retention) in UTC."
  }

  assert {
    condition = (
      oci_core_volume_backup_policy_assignment.data.asset_id == oci_core_volume.data.id &&
      oci_core_volume_backup_policy_assignment.data.policy_id == oci_core_volume_backup_policy.data.id
    )
    error_message = "Custom backup policy must be assigned exclusively to the persistent Data Volume."
  }

  assert {
    condition = (
      output.data_volume_id == oci_core_volume.data.id &&
      output.data_volume_backup_policy_id == oci_core_volume_backup_policy.data.id
    )
    error_message = "Outputs must expose Data Volume and custom backup policy OCIDs."
  }
}

run "budget_disabled_by_default" {
  command = apply

  assert {
    condition = (
      length(oci_budget_budget.this) == 0 &&
      length(oci_budget_alert_rule.this) == 0 &&
      length(oci_budget_alert_rule.forecast) == 0 &&
      output.budget_id == null &&
      output.budget_alert_rule_id == null &&
      output.budget_forecast_alert_rule_id == null
    )
    error_message = "OCI Budget and both actual/forecast alert rules must be disabled by default when budget_alert_email is null."
  }
}

run "optional_ssh_key_explicit_ad_and_kms_override_on_boot_volume" {
  command = apply

  variables {
    availability_domain     = "EfGh:US-PHOENIX-1-AD-2"
    ocpus                   = 4
    memory_in_gbs           = 24
    boot_volume_size_in_gbs = 60
    ssh_public_key          = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockKeyForTesting hermes@test"
    kms_key_id              = "ocid1.key.oc1.phx.mockcmk"
  }

  assert {
    condition = (
      oci_core_instance.hermes.availability_domain == "EfGh:US-PHOENIX-1-AD-2" &&
      output.availability_domain == "EfGh:US-PHOENIX-1-AD-2"
    )
    error_message = "Explicit availability_domain override must be applied to the Hermes Host and exported."
  }

  assert {
    condition = (
      oci_core_instance.hermes.shape_config[0].ocpus == 4 &&
      oci_core_instance.hermes.shape_config[0].memory_in_gbs == 24 &&
      oci_core_instance.hermes.source_details[0].boot_volume_size_in_gbs == "60"
    )
    error_message = "Hermes Host must support full PAYG Always Free compute sizing (4 OCPUs, 24 GB RAM) and custom Boot Volume size."
  }

  assert {
    condition     = oci_core_instance.hermes.source_details[0].kms_key_id == "ocid1.key.oc1.phx.mockcmk"
    error_message = "Boot Volume must apply optional customer-managed KMS key override when kms_key_id is set."
  }

  assert {
    condition     = oci_core_instance.hermes.metadata["ssh_authorized_keys"] == "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockKeyForTesting hermes@test"
    error_message = "Instance metadata must include ssh_authorized_keys when ssh_public_key is explicitly supplied."
  }
}

run "full_payg_sizing_custom_backup_retention_and_kms_override" {
  command = apply

  variables {
    ocpus                   = 4
    memory_in_gbs           = 24
    boot_volume_size_in_gbs = 50
    data_volume_size_in_gbs = 150
    backup_retention_count  = 4
    kms_key_id              = "ocid1.key.oc1.phx.mockcmk"
  }

  assert {
    condition = (
      oci_core_instance.hermes.shape_config[0].ocpus == 4 &&
      oci_core_instance.hermes.shape_config[0].memory_in_gbs == 24 &&
      oci_core_instance.hermes.source_details[0].boot_volume_size_in_gbs == "50" &&
      oci_core_volume.data.size_in_gbs == "150"
    )
    error_message = "Module must support full PAYG Always Free sizing (4 OCPUs, 24 GB RAM, 50 GB Boot + 150 GB Data = 200 GB)."
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].kms_key_id == "ocid1.key.oc1.phx.mockcmk" &&
      oci_core_volume.data.kms_key_id == "ocid1.key.oc1.phx.mockcmk"
    )
    error_message = "Optional kms_key_id must apply customer-managed encryption to both Boot and Data Volumes."
  }

  assert {
    condition     = one(oci_core_volume_backup_policy.data.schedules).retention_seconds == 2419200
    error_message = "Setting backup_retention_count = 4 must configure 28-day retention (2419200 seconds)."
  }
}

run "optional_budget_alert_targets_compartment" {
  command = apply

  variables {
    tenancy_ocid       = "ocid1.tenancy.oc1..mocktenancy"
    budget_alert_email = "alerts@example.com"
  }

  assert {
    condition = (
      length(oci_budget_budget.this) == 1 &&
      oci_budget_budget.this[0].compartment_id == "ocid1.tenancy.oc1..mocktenancy" &&
      oci_budget_budget.this[0].amount == 1 &&
      oci_budget_budget.this[0].reset_period == "MONTHLY" &&
      oci_budget_budget.this[0].target_type == "COMPARTMENT" &&
      oci_budget_budget.this[0].targets == tolist(["ocid1.compartment.oc1..mockcompartment"])
    )
    error_message = "Enabling budget_alert_email must create a $1 monthly COMPARTMENT budget in the tenancy root targeting the Target Compartment."
  }

  assert {
    condition = (
      length(oci_budget_alert_rule.this) == 1 &&
      oci_budget_alert_rule.this[0].budget_id == oci_budget_budget.this[0].id &&
      oci_budget_alert_rule.this[0].type == "ACTUAL" &&
      oci_budget_alert_rule.this[0].threshold == 1 &&
      oci_budget_alert_rule.this[0].threshold_type == "ABSOLUTE" &&
      oci_budget_alert_rule.this[0].recipients == "alerts@example.com"
    )
    error_message = "Enabling budget_alert_email must create an ACTUAL ABSOLUTE $1 alert rule notifying the configured email."
  }

  assert {
    condition = (
      length(oci_budget_alert_rule.forecast) == 1 &&
      oci_budget_alert_rule.forecast[0].budget_id == oci_budget_budget.this[0].id &&
      oci_budget_alert_rule.forecast[0].type == "FORECAST" &&
      oci_budget_alert_rule.forecast[0].threshold == 1 &&
      oci_budget_alert_rule.forecast[0].threshold_type == "ABSOLUTE" &&
      oci_budget_alert_rule.forecast[0].recipients == "alerts@example.com" &&
      oci_budget_alert_rule.forecast[0].display_name == "hermes-always-free-forecast-alert" &&
      strcontains(lower(oci_budget_alert_rule.forecast[0].description), "forecast") &&
      strcontains(lower(oci_budget_alert_rule.forecast[0].message), "forecast") &&
      strcontains(oci_budget_alert_rule.forecast[0].message, "ocid1.compartment.oc1..mockcompartment")
    )
    error_message = "Enabling budget_alert_email must create a companion FORECAST ABSOLUTE $1 alert rule notifying the configured email with clear forecast metadata."
  }

  assert {
    condition = (
      output.budget_id == oci_budget_budget.this[0].id &&
      output.budget_alert_rule_id != null &&
      output.budget_alert_rule_id == oci_budget_alert_rule.this[0].id &&
      output.budget_forecast_alert_rule_id != null &&
      output.budget_forecast_alert_rule_id == oci_budget_alert_rule.forecast[0].id
    )
    error_message = "Outputs must export the created OCI Budget, actual-spend alert rule, and forecast-spend alert rule OCIDs when enabled."
  }
}

run "bastion_helper_command_outputs_managed_bastion" {
  command = apply

  assert {
    condition     = output.bastion_managed_ssh_command == "oci bastion session create-managed-ssh --bastion-id ocid1.bastion.oc1.phx.mockmanaged --target-resource-id ocid1.instance.oc1.phx.mockhermes --target-os-username opc --ssh-public-key-file ~/.ssh/id_ed25519.pub --session-ttl 3600"
    error_message = "bastion_managed_ssh_command must emit a ready-to-run Managed SSH OCI CLI command targeting the Hermes Host via the active Bastion."
  }

  assert {
    condition     = output.bastion_port_forwarding_command == "oci bastion session create-port-forwarding --bastion-id ocid1.bastion.oc1.phx.mockmanaged --target-private-ip 10.0.1.10 --target-port 8642 --ssh-public-key-file ~/.ssh/id_ed25519.pub --session-ttl 3600"
    error_message = "bastion_port_forwarding_command must emit a ready-to-run port-forwarding OCI CLI command targeting private IP port 8642."
  }
}

run "bastion_helper_command_outputs_existing_bastion" {
  command = apply

  variables {
    existing_bastion_id                  = "ocid1.bastion.oc1.phx.existing"
    bastion_client_cidr_block_allow_list = []
  }

  assert {
    condition     = output.bastion_managed_ssh_command == "oci bastion session create-managed-ssh --bastion-id ocid1.bastion.oc1.phx.existing --target-resource-id ocid1.instance.oc1.phx.mockhermes --target-os-username opc --ssh-public-key-file ~/.ssh/id_ed25519.pub --session-ttl 3600"
    error_message = "bastion_managed_ssh_command must reference existing_bastion_id when reusing an existing Bastion."
  }

  assert {
    condition     = output.bastion_port_forwarding_command == "oci bastion session create-port-forwarding --bastion-id ocid1.bastion.oc1.phx.existing --target-private-ip 10.0.1.10 --target-port 8642 --ssh-public-key-file ~/.ssh/id_ed25519.pub --session-ttl 3600"
    error_message = "bastion_port_forwarding_command must reference existing_bastion_id when reusing an existing Bastion."
  }
}

run "bastion_helper_command_outputs_clamp_session_ttl" {
  command = apply

  variables {
    bastion_max_session_ttl_in_seconds = 1800
  }

  assert {
    condition     = output.bastion_managed_ssh_command == "oci bastion session create-managed-ssh --bastion-id ocid1.bastion.oc1.phx.mockmanaged --target-resource-id ocid1.instance.oc1.phx.mockhermes --target-os-username opc --ssh-public-key-file ~/.ssh/id_ed25519.pub --session-ttl 1800"
    error_message = "bastion_managed_ssh_command must clamp --session-ttl to bastion_max_session_ttl_in_seconds when below 3600."
  }

  assert {
    condition     = output.bastion_port_forwarding_command == "oci bastion session create-port-forwarding --bastion-id ocid1.bastion.oc1.phx.mockmanaged --target-private-ip 10.0.1.10 --target-port 8642 --ssh-public-key-file ~/.ssh/id_ed25519.pub --session-ttl 1800"
    error_message = "bastion_port_forwarding_command must clamp --session-ttl to bastion_max_session_ttl_in_seconds when below 3600."
  }
}

run "host_image_lifecycle_ignores_upstream_image_drift" {
  command = apply

  providers = {
    oci = oci.lifecycle
  }

  variables {
    freeform_tags = {
      update = "routine"
    }
  }

  override_data {
    target = data.oci_core_images.oracle_linux_9
    values = {
      images = [
        {
          id                       = "ocid1.image.oc1.phx.mockol9arm_newer"
          display_name             = "Oracle-Linux-9.6-aarch64-2025.06.01-0"
          operating_system         = "Oracle Linux"
          operating_system_version = "9"
        }
      ]
    }
  }

  assert {
    condition     = data.oci_core_images.oracle_linux_9[0].images[0].id == "ocid1.image.oc1.phx.mockol9arm_newer"
    error_message = "Test setup must return a newer Oracle Linux 9 ARM64 image OCID from oci_core_images."
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockol9arm" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockol9arm" &&
      output.instance_id == run.bastion_helper_command_outputs_clamp_session_ttl.instance_id
    )
    error_message = "Routine apply after Oracle publishes a newer OL9 platform image must leave the running Hermes Host untouched when host_image_id is null."
  }

  assert {
    condition     = oci_core_instance.hermes.freeform_tags["update"] == "routine"
    error_message = "Routine non-image updates (such as freeform_tags) must still apply cleanly without replacing the Hermes Host."
  }
}

run "explicit_host_image_id_skips_platform_image_lookup" {
  command = apply

  providers = {
    oci = oci.lifecycle
  }

  variables {
    host_image_id = "ocid1.image.oc1.phx.mockpinned"
  }

  assert {
    condition     = length(data.oci_core_images.oracle_linux_9) == 0
    error_message = "Platform image lookup must be skipped (count == 0) when host_image_id is explicitly set."
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockpinned" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockpinned" &&
      output.instance_id != run.host_image_lifecycle_ignores_upstream_image_drift.instance_id
    )
    error_message = "Transitioning host_image_id from null to an explicit OCID must replace the Hermes Host onto the pinned image and export it via instance_image_id."
  }
}

run "host_image_lifecycle_pin_transition_a_to_b" {
  command = apply

  providers = {
    oci = oci.lifecycle
  }

  variables {
    host_image_id = "ocid1.image.oc1.phx.mockpinned_b"
  }

  assert {
    condition     = length(data.oci_core_images.oracle_linux_9) == 0
    error_message = "Platform image lookup must remain skipped (count == 0) when transitioning between explicit host_image_id pins."
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockpinned_b" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockpinned_b" &&
      output.instance_id != run.explicit_host_image_id_skips_platform_image_lookup.instance_id
    )
    error_message = "Transitioning host_image_id from pin A to pin B must declaratively replace the Hermes Host onto image B."
  }
}

run "host_image_lifecycle_unchanged_pin_does_not_replace" {
  command = apply

  providers = {
    oci = oci.lifecycle
  }

  variables {
    host_image_id = "ocid1.image.oc1.phx.mockpinned_b"
    freeform_tags = {
      update = "pinned-routine"
    }
  }

  assert {
    condition = (
      length(data.oci_core_images.oracle_linux_9) == 0 &&
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockpinned_b" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockpinned_b" &&
      output.instance_id == run.host_image_lifecycle_pin_transition_a_to_b.instance_id &&
      oci_core_instance.hermes.freeform_tags["update"] == "pinned-routine"
    )
    error_message = "Keeping host_image_id unchanged must not replace the Hermes Host during routine updates."
  }
}

run "host_image_lifecycle_unpin_b_to_null_replaces_onto_latest" {
  command = apply

  providers = {
    oci = oci.lifecycle
  }

  override_data {
    target = data.oci_core_images.oracle_linux_9
    values = {
      images = [
        {
          id                       = "ocid1.image.oc1.phx.mockol9arm_newer"
          display_name             = "Oracle-Linux-9.6-aarch64-2025.06.01-0"
          operating_system         = "Oracle Linux"
          operating_system_version = "9"
        }
      ]
    }
  }

  assert {
    condition     = length(data.oci_core_images.oracle_linux_9) == 1
    error_message = "Transitioning host_image_id back to null must re-enable the Oracle Linux 9 ARM64 platform image lookup."
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockol9arm_newer" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockol9arm_newer" &&
      output.instance_id != run.host_image_lifecycle_unchanged_pin_does_not_replace.instance_id
    )
    error_message = "Transitioning host_image_id from an explicit pin back to null must declaratively replace the Hermes Host onto the latest platform image."
  }
}

run "host_image_lifecycle_sibling_boot_attributes_remain_tracked" {
  command = apply

  providers = {
    oci = oci.lifecycle
  }

  variables {
    boot_volume_size_in_gbs = 65
    kms_key_id              = "ocid1.key.oc1.phx.mockcmk_boot"
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].boot_volume_size_in_gbs == "65" &&
      oci_core_instance.hermes.source_details[0].kms_key_id == "ocid1.key.oc1.phx.mockcmk_boot"
    )
    error_message = "Sibling source_details attributes (boot_volume_size_in_gbs and kms_key_id) must remain tracked normally despite ignore_changes on source_id."
  }
}
