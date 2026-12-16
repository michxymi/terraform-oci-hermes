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

  mock_resource "oci_core_vcn" {
    defaults = {
      id = "ocid1.vcn.oc1.phx.mockexample"
    }
  }

  mock_resource "oci_core_subnet" {
    defaults = {
      id = "ocid1.subnet.oc1.phx.mockexample"
    }
  }

  mock_resource "oci_bastion_bastion" {
    defaults = {
      id = "ocid1.bastion.oc1.phx.mockexample"
    }
  }

  mock_resource "oci_core_instance" {
    defaults = {
      id         = "ocid1.instance.oc1.phx.mockexample"
      private_ip = "10.0.1.25"
    }
  }

  mock_resource "oci_core_volume" {
    defaults = {
      id         = "ocid1.volume.oc1.phx.mockexample"
      kms_key_id = null
    }
  }

  mock_resource "oci_core_volume_backup_policy" {
    defaults = {
      id = "ocid1.volumebackuppolicy.oc1.phx.mockexample"
    }
  }

  mock_resource "oci_kms_vault" {
    defaults = {
      id                  = "ocid1.vault.oc1.phx.mockexample"
      management_endpoint = "https://mockexample-management.kms.us-phoenix-1.oraclecloud.com"
    }
  }

  mock_resource "oci_kms_key" {
    defaults = {
      id = "ocid1.key.oc1.phx.mockexample"
    }
  }

  mock_resource "oci_identity_dynamic_group" {
    defaults = {
      id = "ocid1.dynamicgroup.oc1..mockexample"
    }
  }

  mock_resource "oci_identity_policy" {
    defaults = {
      id = "ocid1.policy.oc1..mockexample"
    }
  }

  mock_resource "oci_budget_budget" {
    defaults = {
      id = "ocid1.budget.oc1..mockexample"
    }
  }

  mock_resource "oci_logging_log" {
    defaults = {
      id = "ocid1.log.oc1.phx.mockexample"
    }
  }
}

variables {
  region                               = "us-phoenix-1"
  compartment_ocid                     = "ocid1.compartment.oc1..mockcompartment"
  tenancy_ocid                         = "ocid1.tenancy.oc1..mocktenancy"
  bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
  hermes_image                         = "docker.io/nousresearch/hermes-agent:v1.0.0"
}

run "complete_example_default_half_allowance" {
  command = apply

  assert {
    condition     = output.vcn_id == "ocid1.vcn.oc1.phx.mockexample"
    error_message = "Complete example must expose the managed VCN OCID."
  }

  assert {
    condition     = output.private_subnet_id == "ocid1.subnet.oc1.phx.mockexample"
    error_message = "Complete example must expose the managed private subnet OCID."
  }

  assert {
    condition     = output.bastion_id == "ocid1.bastion.oc1.phx.mockexample"
    error_message = "Complete example must expose the managed OCI Bastion OCID."
  }

  assert {
    condition     = output.instance_id == "ocid1.instance.oc1.phx.mockexample"
    error_message = "Complete example must expose the Hermes Host instance OCID."
  }

  assert {
    condition     = output.instance_private_ip == "10.0.1.25"
    error_message = "Complete example must expose the Hermes Host private IP address."
  }

  assert {
    condition     = output.data_volume_id == "ocid1.volume.oc1.phx.mockexample"
    error_message = "Complete example must expose the persistent Data Volume OCID."
  }

  assert {
    condition     = output.data_volume_backup_policy_id == "ocid1.volumebackuppolicy.oc1.phx.mockexample"
    error_message = "Complete example must expose the Data Volume backup policy OCID."
  }

  assert {
    condition     = output.vault_id == "ocid1.vault.oc1.phx.mockexample"
    error_message = "Complete example must expose the OCI Vault OCID."
  }

  assert {
    condition     = output.vault_master_key_id == "ocid1.key.oc1.phx.mockexample"
    error_message = "Complete example must expose the OCI Vault master encryption key OCID."
  }

  assert {
    condition     = output.dynamic_group_name == "hermes-host-dg"
    error_message = "Complete example must expose the Instance Principal Dynamic Group name."
  }

  assert {
    condition     = output.vault_iam_policy_id == "ocid1.policy.oc1..mockexample"
    error_message = "Complete example must expose the least-privilege Vault IAM policy OCID."
  }

  assert {
    condition     = output.budget_id == null
    error_message = "Complete example must leave optional OCI Budget disabled when budget_alert_email is null."
  }

  assert {
    condition     = output.bastion_managed_ssh_command == "oci bastion session create-managed-ssh --bastion-id ocid1.bastion.oc1.phx.mockexample --target-resource-id ocid1.instance.oc1.phx.mockexample --target-os-username opc --ssh-public-key-file ~/.ssh/id_ed25519.pub --session-ttl 3600"
    error_message = "Complete example must expose the ready-to-run OCI Bastion Managed SSH command."
  }

  assert {
    condition     = output.bastion_port_forwarding_command == "oci bastion session create-port-forwarding --bastion-id ocid1.bastion.oc1.phx.mockexample --target-private-ip 10.0.1.25 --target-port 8642 --ssh-public-key-file ~/.ssh/id_ed25519.pub --session-ttl 3600"
    error_message = "Complete example must expose the ready-to-run OCI Bastion port-forwarding command for port 8642."
  }

  assert {
    condition     = output.cloudflare_tunnel_token_secret_name == null
    error_message = "Complete example must leave Cloudflare Tunnel disabled by default and output null for cloudflare_tunnel_token_secret_name."
  }
}

run "complete_example_full_payg_with_opt_in_features" {
  command = apply

  variables {
    name_prefix             = "hermes-full"
    availability_domain     = "AbCd:US-PHOENIX-1-AD-2"
    ocpus                   = 4
    memory_in_gbs           = 24
    boot_volume_size_in_gbs = 50
    data_volume_size_in_gbs = 150
    backup_retention_count  = 4
    budget_alert_email      = "alerts@example.com"
    enable_vcn_flow_logs    = true
    freeform_tags = {
      environment = "production"
    }
  }

  assert {
    condition     = output.availability_domain == "AbCd:US-PHOENIX-1-AD-2"
    error_message = "Complete example must forward availability_domain and expose the selected Availability Domain."
  }

  assert {
    condition     = output.dynamic_group_name == "hermes-full-host-dg"
    error_message = "Complete example must forward name_prefix to the root module."
  }

  assert {
    condition     = output.budget_id == "ocid1.budget.oc1..mockexample"
    error_message = "Complete example must provision and expose the optional $1 monthly OCI Budget when budget_alert_email is set."
  }

  assert {
    condition     = output.vcn_flow_log_id == "ocid1.log.oc1.phx.mockexample"
    error_message = "Complete example must provision and expose the opt-in VCN Flow Log OCID when enable_vcn_flow_logs is true."
  }
}

run "complete_example_cloudflare_tunnel_enabled_defaults" {
  command = apply

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
  }

  assert {
    condition     = output.cloudflare_tunnel_token_secret_name == "CLOUDFLARE_TUNNEL_TOKEN"
    error_message = "Complete example must forward enable_cloudflare_tunnel and cloudflared_image and expose the default CLOUDFLARE_TUNNEL_TOKEN secret name."
  }
}

run "complete_example_cloudflare_tunnel_custom_overrides" {
  command = apply

  variables {
    enable_cloudflare_tunnel            = true
    cloudflared_image                   = "docker.io/cloudflare/cloudflared:2025.1.0"
    cloudflare_tunnel_token_secret_name = "HERMES_MOBILE_TUNNEL_TOKEN"
    cloudflare_tunnel_edge_cidr_blocks  = ["198.41.192.0/24"]
  }

  assert {
    condition     = output.cloudflare_tunnel_token_secret_name == "HERMES_MOBILE_TUNNEL_TOKEN"
    error_message = "Complete example must forward custom cloudflare_tunnel_token_secret_name and cloudflare_tunnel_edge_cidr_blocks to the root module."
  }
}

run "reject_blank_region" {
  command = plan

  variables {
    region = "   "
  }

  expect_failures = [
    var.region,
  ]
}


