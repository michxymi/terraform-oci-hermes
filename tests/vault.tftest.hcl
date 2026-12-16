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

  mock_resource "oci_core_instance" {
    defaults = {
      id         = "ocid1.instance.oc1.phx.mockhermes"
      private_ip = "10.0.1.10"
    }
  }

  mock_resource "oci_kms_vault" {
    defaults = {
      id                  = "ocid1.vault.oc1.phx.mockmanaged"
      management_endpoint = "https://mockmanaged-management.kms.us-phoenix-1.oraclecloud.com"
    }
  }

  mock_resource "oci_kms_key" {
    defaults = {
      id = "ocid1.key.oc1.phx.mockmaster"
    }
  }

  mock_resource "oci_identity_dynamic_group" {
    defaults = {
      id = "ocid1.dynamicgroup.oc1..mockdg"
    }
  }

  mock_resource "oci_identity_policy" {
    defaults = {
      id = "ocid1.policy.oc1..mockvaultpolicy"
    }
  }
}

variables {
  compartment_ocid                     = "ocid1.compartment.oc1..mockcompartment"
  tenancy_ocid                         = "ocid1.tenancy.oc1..mocktenancy"
  bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
  hermes_image                         = "docker.io/nousresearch/hermes-agent:v1.0.0"
}

run "default_standard_vault_and_software_master_key" {
  command = apply

  assert {
    condition = (
      length(oci_kms_vault.this) == 1 &&
      oci_kms_vault.this[0].compartment_id == "ocid1.compartment.oc1..mockcompartment" &&
      oci_kms_vault.this[0].vault_type == "DEFAULT"
    )
    error_message = "Default configuration must provision an Always Free Standard OCI Vault (DEFAULT type) in the Target Compartment."
  }

  assert {
    condition = (
      length(oci_kms_key.master) == 1 &&
      oci_kms_key.master[0].compartment_id == "ocid1.compartment.oc1..mockcompartment" &&
      oci_kms_key.master[0].management_endpoint == "https://mockmanaged-management.kms.us-phoenix-1.oraclecloud.com" &&
      oci_kms_key.master[0].protection_mode == "SOFTWARE" &&
      oci_kms_key.master[0].key_shape[0].algorithm == "AES" &&
      oci_kms_key.master[0].key_shape[0].length == 32
    )
    error_message = "Default configuration must provision a software-protected AES-256 master encryption key in the managed Vault."
  }

  assert {
    condition = (
      output.vault_id == "ocid1.vault.oc1.phx.mockmanaged" &&
      output.vault_master_key_id == "ocid1.key.oc1.phx.mockmaster"
    )
    error_message = "Outputs must expose the managed Vault OCID and software master encryption key OCID."
  }
}

run "default_dynamic_group_and_least_privilege_iam_policy" {
  command = apply

  assert {
    condition = (
      length(oci_identity_dynamic_group.hermes) == 1 &&
      oci_identity_dynamic_group.hermes[0].compartment_id == "ocid1.tenancy.oc1..mocktenancy" &&
      oci_identity_dynamic_group.hermes[0].name == "hermes-host-dg" &&
      oci_identity_dynamic_group.hermes[0].matching_rule == "ALL {instance.id = 'ocid1.instance.oc1.phx.mockhermes'}"
    )
    error_message = "Default configuration must provision an Instance Principal Dynamic Group in the tenancy root matching the Hermes Host instance OCID."
  }

  assert {
    condition = (
      length(oci_identity_policy.vault_secret_read) == 1 &&
      oci_identity_policy.vault_secret_read[0].compartment_id == "ocid1.compartment.oc1..mockcompartment" &&
      length(oci_identity_policy.vault_secret_read[0].statements) == 2 &&
      contains(
        oci_identity_policy.vault_secret_read[0].statements,
        "Allow dynamic-group hermes-host-dg to inspect secrets in compartment id ocid1.compartment.oc1..mockcompartment where target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged'"
      ) &&
      contains(
        oci_identity_policy.vault_secret_read[0].statements,
        "Allow dynamic-group hermes-host-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged'"
      )
    )
    error_message = "Default IAM policy must grant strictly inspect secrets and read secret-bundles scoped to the Target Compartment and active Vault OCID."
  }

  assert {
    condition = alltrue([
      for stmt in oci_identity_policy.vault_secret_read[0].statements : (
        !can(regex("(?i)\\b(manage|use|write|create|update|delete|backup)\\b", stmt))
      )
    ])
    error_message = "Vault IAM policy must never grant write, manage, use, delete, or backup permissions."
  }

  assert {
    condition = (
      output.dynamic_group_id == "ocid1.dynamicgroup.oc1..mockdg" &&
      output.dynamic_group_name == "hermes-host-dg" &&
      output.vault_iam_policy_id == "ocid1.policy.oc1..mockvaultpolicy"
    )
    error_message = "Outputs must expose the Dynamic Group OCID, Dynamic Group name, and Vault IAM policy OCID."
  }
}

run "existing_vault_reuse_with_secret_allowlist" {
  command = apply

  variables {
    existing_vault_id  = "ocid1.vault.oc1.phx.existing"
    vault_secret_names = ["OPENAI_API_KEY", "TELEGRAM_BOT_TOKEN"]
  }

  assert {
    condition = (
      length(oci_kms_vault.this) == 0 &&
      length(oci_kms_key.master) == 0
    )
    error_message = "Supplying existing_vault_id must skip creating a managed OCI Vault and master encryption key."
  }

  assert {
    condition = (
      output.vault_id == "ocid1.vault.oc1.phx.existing" &&
      output.vault_master_key_id == null
    )
    error_message = "Outputs must export existing_vault_id and emit null for vault_master_key_id when reusing an existing Vault."
  }

  assert {
    condition = (
      length(oci_identity_policy.vault_secret_read) == 1 &&
      length(oci_identity_policy.vault_secret_read[0].statements) == 3 &&
      contains(
        oci_identity_policy.vault_secret_read[0].statements,
        "Allow dynamic-group hermes-host-dg to inspect secrets in compartment id ocid1.compartment.oc1..mockcompartment where target.vault.id = 'ocid1.vault.oc1.phx.existing'"
      ) &&
      contains(
        oci_identity_policy.vault_secret_read[0].statements,
        "Allow dynamic-group hermes-host-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where all {target.vault.id = 'ocid1.vault.oc1.phx.existing', target.secret.name = 'OPENAI_API_KEY'}"
      ) &&
      contains(
        oci_identity_policy.vault_secret_read[0].statements,
        "Allow dynamic-group hermes-host-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where all {target.vault.id = 'ocid1.vault.oc1.phx.existing', target.secret.name = 'TELEGRAM_BOT_TOKEN'}"
      )
    )
    error_message = "When vault_secret_names is supplied, IAM read secret-bundles statements must be scoped strictly to each allowlisted secret name in the active Vault."
  }
}

run "cloudflare_tunnel_enabled_dedicated_allowlist_includes_token_read" {
  command = apply

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
    vault_secret_names       = ["OPENAI_API_KEY", "TELEGRAM_BOT_TOKEN", "OPENAI_API_KEY"]
  }

  assert {
    condition = (
      length(oci_identity_policy.vault_secret_read) == 1 &&
      length(oci_identity_policy.vault_secret_read[0].statements) == 4 &&
      jsonencode(oci_identity_policy.vault_secret_read[0].statements) == jsonencode([
        "Allow dynamic-group hermes-host-dg to inspect secrets in compartment id ocid1.compartment.oc1..mockcompartment where target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged'",
        "Allow dynamic-group hermes-host-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where all {target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged', target.secret.name = 'OPENAI_API_KEY'}",
        "Allow dynamic-group hermes-host-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where all {target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged', target.secret.name = 'TELEGRAM_BOT_TOKEN'}",
        "Allow dynamic-group hermes-host-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where all {target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged', target.secret.name = 'CLOUDFLARE_TUNNEL_TOKEN'}",
      ])
    )
    error_message = "Enabled Cloudflare Tunnel with an allowlisted dedicated Vault must include one inspect statement, one read secret-bundles statement per distinct Agent Secret, and one targeted read statement for the Tunnel Token."
  }
}

run "cloudflare_tunnel_enabled_shared_vault_custom_token_statement" {
  command = apply

  variables {
    existing_vault_id                   = "ocid1.vault.oc1.phx.existing"
    vault_secret_names                  = ["OPENAI_API_KEY"]
    enable_cloudflare_tunnel            = true
    cloudflared_image                   = "docker.io/cloudflare/cloudflared:2025.1.0"
    cloudflare_tunnel_token_secret_name = "CF_TUNNEL_TOKEN"
  }

  assert {
    condition = (
      length(oci_identity_policy.vault_secret_read) == 1 &&
      length(oci_identity_policy.vault_secret_read[0].statements) == 3 &&
      jsonencode(oci_identity_policy.vault_secret_read[0].statements) == jsonencode([
        "Allow dynamic-group hermes-host-dg to inspect secrets in compartment id ocid1.compartment.oc1..mockcompartment where target.vault.id = 'ocid1.vault.oc1.phx.existing'",
        "Allow dynamic-group hermes-host-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where all {target.vault.id = 'ocid1.vault.oc1.phx.existing', target.secret.name = 'OPENAI_API_KEY'}",
        "Allow dynamic-group hermes-host-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where all {target.vault.id = 'ocid1.vault.oc1.phx.existing', target.secret.name = 'CF_TUNNEL_TOKEN'}",
      ])
    )
    error_message = "Enabled Cloudflare Tunnel with a shared existing_vault_id and allowlist must add one least-privilege read secret-bundles statement for the configured Tunnel Token secret name scoped to the existing Vault."
  }
}

run "cloudflare_tunnel_enabled_max_allowlist_within_oci_statement_limit" {
  command = apply

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
    vault_secret_names       = [for i in range(1, 49) : format("AGENT_SECRET_%02d", i)]
  }

  assert {
    condition = (
      length(oci_identity_policy.vault_secret_read[0].statements) == 50 &&
      length(distinct(oci_identity_policy.vault_secret_read[0].statements)) == 50 &&
      length(oci_identity_policy.vault_secret_read[0].statements) <= 50 &&
      endswith(
        oci_identity_policy.vault_secret_read[0].statements[49],
        "target.secret.name = 'CLOUDFLARE_TUNNEL_TOKEN'}"
      )
    )
    error_message = "Enabled Cloudflare Tunnel with the maximum 48 distinct Agent Secrets must generate exactly 50 distinct IAM statements within OCI's 50-statement policy limit, including the Tunnel Token read statement."
  }
}

run "cloudflare_tunnel_enabled_unrestricted_vault_keeps_vault_wide_read" {
  command = apply

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
  }

  assert {
    condition = (
      length(oci_identity_policy.vault_secret_read) == 1 &&
      length(oci_identity_policy.vault_secret_read[0].statements) == 2 &&
      jsonencode(oci_identity_policy.vault_secret_read[0].statements) == jsonencode([
        "Allow dynamic-group hermes-host-dg to inspect secrets in compartment id ocid1.compartment.oc1..mockcompartment where target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged'",
        "Allow dynamic-group hermes-host-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged'",
      ])
    )
    error_message = "Enabled Cloudflare Tunnel with an unrestricted dedicated Vault (empty vault_secret_names) must keep the existing vault-wide inspect/read statements unchanged without adding a duplicate Tunnel Token statement."
  }
}

run "cloudflare_tunnel_disabled_allowlist_policy_unchanged" {
  command = apply

  variables {
    vault_secret_names = ["OPENAI_API_KEY", "TELEGRAM_BOT_TOKEN", "OPENAI_API_KEY"]
  }

  assert {
    condition = (
      length(oci_identity_policy.vault_secret_read[0].statements) == 3 &&
      jsonencode(oci_identity_policy.vault_secret_read[0].statements) == jsonencode([
        "Allow dynamic-group hermes-host-dg to inspect secrets in compartment id ocid1.compartment.oc1..mockcompartment where target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged'",
        "Allow dynamic-group hermes-host-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where all {target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged', target.secret.name = 'OPENAI_API_KEY'}",
        "Allow dynamic-group hermes-host-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where all {target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged', target.secret.name = 'TELEGRAM_BOT_TOKEN'}",
      ])
    )
    error_message = "Disabled Cloudflare Tunnel must keep allowlisted Vault IAM policy statements byte-for-byte unchanged with no Tunnel Token statement."
  }
}

run "disabled_dynamic_group_without_tenancy_skips_iam" {
  command = apply

  variables {
    tenancy_ocid         = null
    create_dynamic_group = false
  }

  assert {
    condition = (
      length(oci_kms_vault.this) == 1 &&
      length(oci_kms_key.master) == 1 &&
      length(oci_identity_dynamic_group.hermes) == 0 &&
      length(oci_identity_policy.vault_secret_read) == 0
    )
    error_message = "Disabling create_dynamic_group without existing_dynamic_group_name must skip both Dynamic Group and IAM policy creation while still provisioning the Vault and master key."
  }

  assert {
    condition = (
      output.vault_id == "ocid1.vault.oc1.phx.mockmanaged" &&
      output.vault_master_key_id == "ocid1.key.oc1.phx.mockmaster" &&
      output.dynamic_group_id == null &&
      output.dynamic_group_name == null &&
      output.vault_iam_policy_id == null
    )
    error_message = "Outputs must emit null for Dynamic Group and Vault IAM policy identifiers when create_dynamic_group is false and no existing dynamic group name is supplied."
  }
}

run "disabled_dynamic_group_with_existing_group_creates_policy" {
  command = apply

  variables {
    tenancy_ocid                = null
    create_dynamic_group        = false
    existing_dynamic_group_name = "shared-hermes-dg"
  }

  assert {
    condition = (
      length(oci_identity_dynamic_group.hermes) == 0 &&
      length(oci_identity_policy.vault_secret_read) == 1 &&
      oci_identity_policy.vault_secret_read[0].compartment_id == "ocid1.compartment.oc1..mockcompartment" &&
      contains(
        oci_identity_policy.vault_secret_read[0].statements,
        "Allow dynamic-group shared-hermes-dg to inspect secrets in compartment id ocid1.compartment.oc1..mockcompartment where target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged'"
      ) &&
      contains(
        oci_identity_policy.vault_secret_read[0].statements,
        "Allow dynamic-group shared-hermes-dg to read secret-bundles in compartment id ocid1.compartment.oc1..mockcompartment where target.vault.id = 'ocid1.vault.oc1.phx.mockmanaged'"
      )
    )
    error_message = "When create_dynamic_group is false and existing_dynamic_group_name is set, the module must skip Dynamic Group creation and bind the least-privilege IAM policy to the existing Dynamic Group."
  }

  assert {
    condition = (
      output.dynamic_group_id == null &&
      output.dynamic_group_name == "shared-hermes-dg" &&
      output.vault_iam_policy_id == "ocid1.policy.oc1..mockvaultpolicy"
    )
    error_message = "Outputs must emit null dynamic_group_id while exposing existing_dynamic_group_name and the created Vault IAM policy OCID."
  }
}
