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

run "default_disables_cloudflare_tunnel" {
  command = plan

  assert {
    condition     = var.enable_cloudflare_tunnel == false
    error_message = "enable_cloudflare_tunnel must default to false."
  }

  assert {
    condition     = output.cloudflare_tunnel_token_secret_name == null
    error_message = "cloudflare_tunnel_token_secret_name output must be null when Cloudflare Tunnel is disabled."
  }
}

run "reject_missing_cloudflared_image_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel = true
  }

  expect_failures = [
    var.cloudflared_image,
  ]
}

run "reject_empty_cloudflared_image_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = ""
  }

  expect_failures = [
    var.cloudflared_image,
  ]
}

run "reject_whitespace_cloudflared_image_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "   "
  }

  expect_failures = [
    var.cloudflared_image,
  ]
}

run "reject_untagged_cloudflared_image_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared"
  }

  expect_failures = [
    var.cloudflared_image,
  ]
}

run "reject_latest_cloudflared_image_tag_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:latest"
  }

  expect_failures = [
    var.cloudflared_image,
  ]
}

run "reject_uppercase_latest_cloudflared_image_tag_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:LATEST"
  }

  expect_failures = [
    var.cloudflared_image,
  ]
}

run "accept_tagged_cloudflared_image_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
  }

  assert {
    condition     = output.cloudflare_tunnel_token_secret_name == "CLOUDFLARE_TUNNEL_TOKEN"
    error_message = "cloudflare_tunnel_token_secret_name output must default to CLOUDFLARE_TUNNEL_TOKEN when enabled."
  }
}

run "accept_digest_pinned_cloudflared_image_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  }

  assert {
    condition     = output.cloudflare_tunnel_token_secret_name == "CLOUDFLARE_TUNNEL_TOKEN"
    error_message = "cloudflare_tunnel_token_secret_name output must be exposed when a digest-pinned cloudflared_image is supplied."
  }
}

run "reject_empty_cloudflare_tunnel_token_secret_name" {
  command = plan

  variables {
    cloudflare_tunnel_token_secret_name = ""
  }

  expect_failures = [
    var.cloudflare_tunnel_token_secret_name,
  ]
}

run "reject_whitespace_cloudflare_tunnel_token_secret_name" {
  command = plan

  variables {
    cloudflare_tunnel_token_secret_name = "   "
  }

  expect_failures = [
    var.cloudflare_tunnel_token_secret_name,
  ]
}

run "reject_untrimmed_cloudflare_tunnel_token_secret_name" {
  command = plan

  variables {
    cloudflare_tunnel_token_secret_name = " CLOUDFLARE_TUNNEL_TOKEN "
  }

  expect_failures = [
    var.cloudflare_tunnel_token_secret_name,
  ]
}

run "reject_hyphenated_cloudflare_tunnel_token_secret_name" {
  command = plan

  variables {
    cloudflare_tunnel_token_secret_name = "cloudflare-tunnel-token"
  }

  expect_failures = [
    var.cloudflare_tunnel_token_secret_name,
  ]
}

run "reject_digit_prefixed_cloudflare_tunnel_token_secret_name" {
  command = plan

  variables {
    cloudflare_tunnel_token_secret_name = "1CLOUDFLARE_TUNNEL_TOKEN"
  }

  expect_failures = [
    var.cloudflare_tunnel_token_secret_name,
  ]
}

run "reject_invalid_character_cloudflare_tunnel_token_secret_name" {
  command = plan

  variables {
    cloudflare_tunnel_token_secret_name = "BAD'TOKEN"
  }

  expect_failures = [
    var.cloudflare_tunnel_token_secret_name,
  ]
}

run "reject_tunnel_token_secret_name_overlap_with_vault_secret_names_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel            = true
    cloudflared_image                   = "docker.io/cloudflare/cloudflared:2025.1.0"
    vault_secret_names                  = ["OPENAI_API_KEY", "CLOUDFLARE_TUNNEL_TOKEN"]
    cloudflare_tunnel_token_secret_name = "CLOUDFLARE_TUNNEL_TOKEN"
  }

  expect_failures = [
    var.cloudflare_tunnel_token_secret_name,
  ]
}

run "accept_tunnel_token_secret_name_overlap_when_disabled" {
  command = plan

  variables {
    vault_secret_names = ["OPENAI_API_KEY", "CLOUDFLARE_TUNNEL_TOKEN"]
  }

  assert {
    condition     = output.cloudflare_tunnel_token_secret_name == null
    error_message = "Disabled Cloudflare Tunnel must ignore tunnel token secret naming even if the name appears in vault_secret_names."
  }
}

run "reject_49_distinct_vault_secret_names_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
    vault_secret_names       = [for i in range(49) : "SECRET_${i}"]
  }

  expect_failures = [
    var.vault_secret_names,
  ]
}

run "accept_48_distinct_vault_secret_names_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
    vault_secret_names       = [for i in range(48) : "SECRET_${i}"]
  }

  assert {
    condition     = length(distinct(var.vault_secret_names)) == 48
    error_message = "48 distinct Agent Secret names must remain valid when Cloudflare Tunnel is enabled."
  }
}

run "accept_49_entries_with_48_distinct_vault_secret_names_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
    vault_secret_names       = concat([for i in range(48) : "SECRET_${i}"], ["SECRET_0"])
  }

  assert {
    condition     = length(distinct(var.vault_secret_names)) == 48
    error_message = "The 48-secret cap when enabled must count distinct Agent Secret names."
  }
}

run "accept_49_distinct_vault_secret_names_when_disabled" {
  command = plan

  variables {
    vault_secret_names = [for i in range(49) : "SECRET_${i}"]
  }

  assert {
    condition     = length(distinct(var.vault_secret_names)) == 49
    error_message = "49 distinct Agent Secret names must remain valid when Cloudflare Tunnel is disabled."
  }
}

run "reject_50_distinct_vault_secret_names_when_disabled" {
  command = plan

  variables {
    vault_secret_names = [for i in range(50) : "SECRET_${i}"]
  }

  expect_failures = [
    var.vault_secret_names,
  ]
}

run "reject_empty_edge_cidr_blocks_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel           = true
    cloudflared_image                  = "docker.io/cloudflare/cloudflared:2025.1.0"
    cloudflare_tunnel_edge_cidr_blocks = []
  }

  expect_failures = [
    var.cloudflare_tunnel_edge_cidr_blocks,
  ]
}

run "reject_ipv6_edge_cidr_block_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel           = true
    cloudflared_image                  = "docker.io/cloudflare/cloudflared:2025.1.0"
    cloudflare_tunnel_edge_cidr_blocks = ["2001:db8::/64"]
  }

  expect_failures = [
    var.cloudflare_tunnel_edge_cidr_blocks,
  ]
}

run "reject_invalid_edge_cidr_block_when_enabled" {
  command = plan

  variables {
    enable_cloudflare_tunnel           = true
    cloudflared_image                  = "docker.io/cloudflare/cloudflared:2025.1.0"
    cloudflare_tunnel_edge_cidr_blocks = ["198.41.192.0/24", "not-a-cidr"]
  }

  expect_failures = [
    var.cloudflare_tunnel_edge_cidr_blocks,
  ]
}

run "accept_empty_edge_cidr_blocks_when_disabled" {
  command = plan

  variables {
    cloudflare_tunnel_edge_cidr_blocks = []
  }

  assert {
    condition     = output.cloudflare_tunnel_token_secret_name == null
    error_message = "Disabled Cloudflare Tunnel must not constrain cloudflare_tunnel_edge_cidr_blocks."
  }
}

run "disabled_cloudflare_tunnel_preserves_zero_drift_baseline" {
  command = apply

  assert {
    condition     = output.cloudflare_tunnel_token_secret_name == null
    error_message = "Disabled Cloudflare Tunnel must output null for cloudflare_tunnel_token_secret_name."
  }

  assert {
    condition     = length(oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_tcp) == 0
    error_message = "Disabled Cloudflare Tunnel must plan zero TCP port-7844 NSG egress rules."
  }

  assert {
    condition     = length(oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_udp) == 0
    error_message = "Disabled Cloudflare Tunnel must plan zero UDP port-7844 NSG egress rules."
  }

  assert {
    condition     = sha256(local.cloud_init_config) == "49be705dcfd4e63e4e5d94a6a9f5effe4bafdea3a81e4be398434d077597c877"
    error_message = "Disabled Cloudflare Tunnel must keep rendered cloud-init byte-for-byte identical to the v0.3.x baseline."
  }

  assert {
    condition     = sha256(local.hermes_quadlet_unit) == "5d107d3c0612724506382ea01bc8d2432088d49277e448f2b1a201dacc30b16f"
    error_message = "Disabled Cloudflare Tunnel must keep the rendered Hermes Quadlet unit byte-for-byte identical to the v0.3.0 baseline."
  }

  assert {
    condition     = sha256(local.vault_sync_config) == "796b3fe8829ff01d27e5db3fcc5f8a7d650a9876df1037e468b4de733f766733"
    error_message = "Disabled Cloudflare Tunnel must keep rendered vault-sync.conf byte-for-byte identical to the v0.3.0 baseline."
  }

  assert {
    condition = (
      !strcontains(local.cloud_init_config, "cloudflared") &&
      !strcontains(jsonencode(yamldecode(local.cloud_init_config).runcmd), "cloudflared") &&
      local.cloudflared_quadlet_unit == "" &&
      length(local.cloudflared_write_files) == 0
    )
    error_message = "Disabled Cloudflare Tunnel must render zero cloudflared cloud-init artifacts, Quadlet units, or runcmd entries."
  }

  assert {
    condition = (
      length(oci_core_security_list.private[0].ingress_security_rules) == 0 &&
      length(oci_core_security_list.private[0].egress_security_rules) == 2 &&
      !strcontains(jsonencode(oci_core_security_list.private[0].egress_security_rules), "9120") &&
      !strcontains(jsonencode(oci_identity_policy.vault_secret_read[0].statements), "CLOUDFLARE_TUNNEL_TOKEN")
    )
    error_message = "Disabled Cloudflare Tunnel must not open port 9120 in the subnet Security List or add Tunnel Token Vault IAM statements."
  }
}

run "enabled_cloudflare_tunnel_publishes_loopback_webapp_and_scoped_egress" {
  command = apply

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
  }

  assert {
    condition     = output.cloudflare_tunnel_token_secret_name == "CLOUDFLARE_TUNNEL_TOKEN"
    error_message = "Enabled Cloudflare Tunnel must output the configured CLOUDFLARE_TUNNEL_TOKEN secret name."
  }

  assert {
    condition = (
      length(oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_tcp) == 2 &&
      length(oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_udp) == 2
    )
    error_message = "Enabled Cloudflare Tunnel must plan TCP and UDP port-7844 NSG egress rules for each default Cloudflare edge CIDR."
  }

  assert {
    condition = alltrue([
      for cidr, rule in oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_tcp : (
        contains(["198.41.192.0/24", "198.41.200.0/24"], cidr) &&
        rule.direction == "EGRESS" &&
        rule.protocol == "6" &&
        rule.destination == cidr &&
        rule.destination_type == "CIDR_BLOCK" &&
        rule.stateless == false &&
        rule.tcp_options[0].destination_port_range[0].min == 7844 &&
        rule.tcp_options[0].destination_port_range[0].max == 7844
      )
    ])
    error_message = "TCP port-7844 NSG egress rules must be scoped to each configured Cloudflare edge CIDR with stateful TCP/7844 options."
  }

  assert {
    condition = alltrue([
      for cidr, rule in oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_udp : (
        contains(["198.41.192.0/24", "198.41.200.0/24"], cidr) &&
        rule.direction == "EGRESS" &&
        rule.protocol == "17" &&
        rule.destination == cidr &&
        rule.destination_type == "CIDR_BLOCK" &&
        rule.stateless == false &&
        rule.udp_options[0].destination_port_range[0].min == 7844 &&
        rule.udp_options[0].destination_port_range[0].max == 7844
      )
    ])
    error_message = "UDP port-7844 NSG egress rules must be scoped to each configured Cloudflare edge CIDR with stateful UDP/7844 options."
  }

  assert {
    condition = (
      !strcontains(jsonencode([
        oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_tcp,
        oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_udp,
      ]), "0.0.0.0/0")
    )
    error_message = "Cloudflare Tunnel edge egress must never permit 0.0.0.0/0."
  }

  assert {
    condition = (
      strcontains(local.hermes_quadlet_unit, "PublishPort=8642:8642\n") &&
      strcontains(local.hermes_quadlet_unit, "\nPublishPort=127.0.0.1:9120:9120\n") &&
      !strcontains(local.hermes_quadlet_unit, "0.0.0.0:9120") &&
      strcontains(local.hermes_quadlet_unit, "ExecCondition=/usr/local/libexec/hermes/vault-sync-filtered.sh\n") &&
      strcontains(local.cloud_init_config, "PublishPort=127.0.0.1:9120:9120\n")
    )
    error_message = "Enabled Cloudflare Tunnel must add a host loopback-only PublishPort=127.0.0.1:9120:9120 and filtered Vault sync ExecCondition to the Hermes Quadlet unit while retaining gateway port 8642."
  }

  assert {
    condition = (
      !strcontains(jsonencode(oci_core_security_list.private[0]), "9120") &&
      !strcontains(jsonencode([
        oci_core_network_security_group_security_rule.ingress_bastion_ssh,
        oci_core_network_security_group_security_rule.ingress_bastion_hermes_gateway,
      ]), "9120") &&
      !strcontains(jsonencode(oci_bastion_bastion.this[0]), "9120")
    )
    error_message = "Enabled Cloudflare Tunnel must not open port 9120 in the subnet Security List, NSG ingress rules, or OCI Bastion."
  }

  assert {
    condition = alltrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        (f.path != "/etc/hermes/bootstrap.conf" && f.path != "/usr/local/libexec/hermes/bootstrap.sh") ||
        !strcontains(f.content, "9120")
      )
    ])
    error_message = "Enabled Cloudflare Tunnel must not add port 9120 to bootstrap.conf or the firewalld bootstrap script."
  }

  assert {
    condition = (
      length(jsonencode(oci_core_instance.hermes.metadata)) <= 32000 &&
      can(yamldecode(local.cloud_init_config))
    )
    error_message = "Enabled Cloudflare Tunnel must keep serialized instance metadata within OCI's 32,000-byte limit and valid cloud-init YAML."
  }

  assert {
    condition     = length(oci_identity_policy.vault_secret_read[0].statements) == 2
    error_message = "Enabled Cloudflare Tunnel with an unrestricted dedicated Vault must keep the vault-wide inspect/read Vault IAM statement pair."
  }
}

run "enabled_cloudflare_tunnel_renders_hardened_cloudflared_runtime" {
  command = apply

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
  }

  assert {
    condition = alltrue([
      for path in [
        "/usr/local/libexec/hermes/vault-sync-filtered.sh",
        "/etc/cloudflared/vault-sync.conf",
        "/etc/cloudflared/cloudflared.container",
        "/usr/local/libexec/cloudflared/vault-sync.sh",
        "/usr/local/libexec/cloudflared/bootstrap.sh",
        ] : anytrue([
          for f in yamldecode(local.cloud_init_config).write_files : f.path == path
      ])
    ])
    error_message = "Enabled Cloudflare Tunnel must render the filtered Hermes Vault sync helper plus the cloudflared Vault sync config, Quadlet unit, sync helper, and bootstrap script into cloud-init."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/usr/local/libexec/hermes/vault-sync-filtered.sh" &&
        f.permissions == "0755" &&
        f.content == file("${path.module}/templates/hermes-vault-sync-filtered.sh") &&
        strcontains(f.content, "EXCLUDED_SECRET_NAMES")
      )
    ])
    error_message = "Enabled Cloudflare Tunnel must embed the dedicated filtered Hermes Vault sync wrapper with 0755 permissions."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/cloudflared/vault-sync.conf" &&
        f.permissions == "0640" &&
        f.content == "COMPARTMENT_OCID=ocid1.compartment.oc1..mockcompartment\nVAULT_OCID=ocid1.vault.oc1.phx.mockmanaged\nTUNNEL_TOKEN_SECRET_NAME=CLOUDFLARE_TUNNEL_TOKEN\n" &&
        !strcontains(f.content, "/opt/data")
      )
    ])
    error_message = "Enabled Cloudflare Tunnel must render a cloudflared Vault sync config scoped to the compartment, Vault, and Tunnel Token secret name with no Data Volume reference."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/usr/local/libexec/cloudflared/vault-sync.sh" &&
        f.permissions == "0755" &&
        f.content == file("${path.module}/templates/cloudflared-vault-sync.sh") &&
        strcontains(f.content, "oci vault secret list") &&
        strcontains(f.content, "TUNNEL_TOKEN_SECRET_NAME") &&
        strcontains(f.content, "tmpfs") &&
        strcontains(f.content, "Day-0 standby") &&
        strcontains(f.content, "exit 1") &&
        strcontains(f.content, "exit 255")
      )
    ])
    error_message = "Enabled Cloudflare Tunnel must embed the dedicated cloudflared Vault sync helper with tmpfs validation and Day-0 standby/fail-closed exit codes."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/usr/local/libexec/cloudflared/bootstrap.sh" &&
        f.permissions == "0755" &&
        f.content == file("${path.module}/templates/cloudflared-bootstrap.sh") &&
        !strcontains(f.content, "/opt/data")
      )
    ])
    error_message = "Enabled Cloudflare Tunnel must embed the dedicated cloudflared bootstrap script without any Data Volume reference."
  }

  assert {
    condition = (
      contains(yamldecode(local.cloud_init_config).runcmd, "/usr/local/libexec/hermes/bootstrap.sh") &&
      contains(yamldecode(local.cloud_init_config).runcmd, "/usr/local/libexec/cloudflared/bootstrap.sh")
    )
    error_message = "Enabled Cloudflare Tunnel must run the Hermes bootstrap before the cloudflared bootstrap via cloud-init runcmd."
  }

  assert {
    condition = (
      strcontains(local.cloudflared_quadlet_unit, "Image=docker.io/cloudflare/cloudflared:2025.1.0\n") &&
      strcontains(local.cloudflared_quadlet_unit, "ContainerName=cloudflared\n") &&
      strcontains(local.cloudflared_quadlet_unit, "Exec=tunnel --no-autoupdate --edge-ip-version 4 run\n") &&
      strcontains(local.cloudflared_quadlet_unit, "Network=host\n") &&
      strcontains(local.cloudflared_quadlet_unit, "ReadOnly=true\n") &&
      strcontains(local.cloudflared_quadlet_unit, "Tmpfs=/tmp:rw,noexec,nosuid,size=16m\n") &&
      strcontains(local.cloudflared_quadlet_unit, "Tmpfs=/var/run:rw,noexec,nosuid,size=8m\n") &&
      strcontains(local.cloudflared_quadlet_unit, "DropCapability=ALL\n") &&
      strcontains(local.cloudflared_quadlet_unit, "NoNewPrivileges=true\n") &&
      strcontains(local.cloudflared_quadlet_unit, "PidsLimit=256\n") &&
      strcontains(local.cloudflared_quadlet_unit, "PodmanArgs=--memory=256m\n") &&
      !strcontains(local.cloudflared_quadlet_unit, "--pids-limit") &&
      strcontains(local.cloudflared_quadlet_unit, "EnvironmentFile=%t/cloudflared/token.env\n") &&
      strcontains(local.cloudflared_quadlet_unit, "ExecCondition=/usr/local/libexec/cloudflared/vault-sync.sh\n") &&
      strcontains(local.cloudflared_quadlet_unit, "ExecStopPost=-/usr/bin/rm -f %t/cloudflared/token.env\n") &&
      strcontains(local.cloudflared_quadlet_unit, "Restart=on-failure\n") &&
      strcontains(local.cloudflared_quadlet_unit, "WantedBy=default.target\n")
    )
    error_message = "Enabled Cloudflare Tunnel must render a hardened rootless cloudflared Quadlet unit with host networking, read-only root, bounded noexec/nosuid tmpfs mounts, dropped capabilities, no-new-privileges, bounded memory/PIDs, its own tmpfs token env-file, the Vault sync ExecCondition, and stop cleanup."
  }

  assert {
    condition = (
      !strcontains(local.cloudflared_quadlet_unit, "/opt/data") &&
      !strcontains(local.cloudflared_quadlet_unit, "Volume=") &&
      !strcontains(local.cloudflared_quadlet_unit, "%t/hermes") &&
      !strcontains(jsonencode([for f in yamldecode(local.cloud_init_config).write_files : f.path if strcontains(f.path, "cloudflared")]), "/opt/data")
    )
    error_message = "The cloudflared Quadlet unit and its cloud-init artifacts must never mount or reference the Data Volume or the hermes runtime directory."
  }
}

run "enabled_cloudflare_tunnel_scales_cloudflared_limits_on_1gb_host" {
  command = apply

  variables {
    ocpus                    = 1
    memory_in_gbs            = 1
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
  }

  assert {
    condition = (
      strcontains(local.cloudflared_quadlet_unit, "PidsLimit=256\n") &&
      strcontains(local.cloudflared_quadlet_unit, "PodmanArgs=--memory=64m\n") &&
      length(jsonencode(oci_core_instance.hermes.metadata)) <= 32000
    )
    error_message = "The cloudflared container must keep a bounded 256-PID limit and scale its memory limit down to 64m on a 1 GB Hermes Host."
  }
}

run "enabled_cloudflare_tunnel_custom_secret_name_and_edge_cidrs" {
  command = apply

  variables {
    enable_cloudflare_tunnel            = true
    cloudflared_image                   = "docker.io/cloudflare/cloudflared@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    cloudflare_tunnel_token_secret_name = "CF_TUNNEL_TOKEN"
    cloudflare_tunnel_edge_cidr_blocks  = ["203.0.113.0/24", "192.0.2.0/24"]
  }

  assert {
    condition     = output.cloudflare_tunnel_token_secret_name == "CF_TUNNEL_TOKEN"
    error_message = "Enabled Cloudflare Tunnel must output the configured custom Tunnel Token secret name."
  }

  assert {
    condition = (
      length(oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_tcp) == 2 &&
      length(oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_udp) == 2 &&
      alltrue([
        for cidr, rule in oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_tcp : contains(["203.0.113.0/24", "192.0.2.0/24"], cidr) && rule.destination == cidr
      ]) &&
      alltrue([
        for cidr, rule in oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_udp : contains(["203.0.113.0/24", "192.0.2.0/24"], cidr) && rule.destination == cidr
      ])
    )
    error_message = "Custom cloudflare_tunnel_edge_cidr_blocks must produce TCP and UDP port-7844 NSG egress rules scoped exclusively to those CIDRs."
  }

  assert {
    condition = (
      !strcontains(jsonencode([
        oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_tcp,
        oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_udp,
      ]), "198.41.192.0/24") &&
      !strcontains(jsonencode([
        oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_tcp,
        oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_udp,
      ]), "198.41.200.0/24")
    )
    error_message = "Custom edge CIDRs must replace the default Cloudflare edge CIDRs rather than adding to them."
  }

  assert {
    condition = (
      strcontains(local.hermes_quadlet_unit, "\nPublishPort=127.0.0.1:9120:9120\n") &&
      length(jsonencode(oci_core_instance.hermes.metadata)) <= 32000
    )
    error_message = "Custom Tunnel Token secret name and edge CIDR configuration must retain loopback Webapp publishing and stay within OCI metadata limits."
  }
}
