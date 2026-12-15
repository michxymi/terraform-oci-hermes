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
}

variables {
  compartment_ocid                     = "ocid1.compartment.oc1..mockcompartment"
  tenancy_ocid                         = "ocid1.tenancy.oc1..mocktenancy"
  bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
  hermes_image                         = "docker.io/nousresearch/hermes-agent:v1.0.0"
}

run "default_private_network_topology" {
  command = apply

  assert {
    condition     = length(oci_core_vcn.this) == 1
    error_message = "Default configuration must create a managed VCN."
  }

  assert {
    condition     = oci_core_vcn.this[0].compartment_id == "ocid1.compartment.oc1..mockcompartment"
    error_message = "Managed VCN must be created in the Target Compartment."
  }

  assert {
    condition     = oci_core_vcn.this[0].cidr_blocks == tolist(["10.0.0.0/16"])
    error_message = "Managed VCN must default to 10.0.0.0/16."
  }

  assert {
    condition     = length(oci_core_subnet.private) == 1
    error_message = "Default configuration must create a managed private subnet."
  }

  assert {
    condition     = oci_core_subnet.private[0].prohibit_public_ip_on_vnic == true
    error_message = "Managed private subnet must prohibit public IP assignment on VNICs."
  }

  assert {
    condition     = oci_core_subnet.private[0].prohibit_internet_ingress == true
    error_message = "Managed private subnet must prohibit internet ingress."
  }

  assert {
    condition     = oci_core_subnet.private[0].cidr_block == "10.0.1.0/24"
    error_message = "Managed private subnet must default to 10.0.1.0/24."
  }

  assert {
    condition     = length(oci_core_security_list.private) == 1
    error_message = "Managed private subnet must attach a dedicated custom security list."
  }

  assert {
    condition = (
      length(oci_core_security_list.private[0].ingress_security_rules) == 0 &&
      length(oci_core_security_list.private[0].egress_security_rules) == 2 &&
      anytrue([
        for r in oci_core_security_list.private[0].egress_security_rules : (
          r.destination == "10.0.1.0/24" &&
          r.destination_type == "CIDR_BLOCK" &&
          r.protocol == "6" &&
          r.stateless == false &&
          r.tcp_options[0].min == 22 &&
          r.tcp_options[0].max == 22
        )
      ]) &&
      anytrue([
        for r in oci_core_security_list.private[0].egress_security_rules : (
          r.destination == "10.0.1.0/24" &&
          r.destination_type == "CIDR_BLOCK" &&
          r.protocol == "6" &&
          r.stateless == false &&
          r.tcp_options[0].min == 8642 &&
          r.tcp_options[0].max == 8642
        )
      ])
    )
    error_message = "Dedicated subnet security list must have zero ingress rules and only intra-subnet stateful TCP/22 and TCP/8642 egress rules for the OCI Bastion private endpoint."
  }

  assert {
    condition     = oci_core_subnet.private[0].security_list_ids == toset([oci_core_security_list.private[0].id])
    error_message = "Managed private subnet must reference only the dedicated custom security list."
  }

  assert {
    condition     = length(oci_core_nat_gateway.this) == 1 && oci_core_nat_gateway.this[0].block_traffic == false
    error_message = "Default configuration must create an active NAT Gateway."
  }

  assert {
    condition     = length(oci_core_service_gateway.this) == 1
    error_message = "Default configuration must create a Service Gateway for Oracle Services Network traffic."
  }

  assert {
    condition     = length(oci_core_route_table.private) == 1 && length(oci_core_route_table.private[0].route_rules) == 2
    error_message = "Private route table must configure both NAT Gateway and Service Gateway routes."
  }

  assert {
    condition = anytrue([
      for r in oci_core_route_table.private[0].route_rules :
      r.destination == "0.0.0.0/0" && r.destination_type == "CIDR_BLOCK" && r.network_entity_id == oci_core_nat_gateway.this[0].id
    ])
    error_message = "Private route table must route 0.0.0.0/0 to the NAT Gateway."
  }

  assert {
    condition = anytrue([
      for r in oci_core_route_table.private[0].route_rules :
      r.destination == "all-phx-services-in-oracle-services-network" && r.destination_type == "SERVICE_CIDR_BLOCK" && r.network_entity_id == oci_core_service_gateway.this[0].id
    ])
    error_message = "Private route table must route regional Oracle Services Network traffic to the Service Gateway."
  }

  assert {
    condition     = output.vcn_id == oci_core_vcn.this[0].id
    error_message = "vcn_id output must export the created VCN OCID."
  }

  assert {
    condition     = output.private_subnet_id == oci_core_subnet.private[0].id
    error_message = "private_subnet_id output must export the created private subnet OCID."
  }

  assert {
    condition     = output.private_subnet_cidr_block == "10.0.1.0/24"
    error_message = "private_subnet_cidr_block output must export the private subnet CIDR."
  }

  assert {
    condition     = output.nat_gateway_id == oci_core_nat_gateway.this[0].id
    error_message = "nat_gateway_id output must export the created NAT Gateway OCID."
  }

  assert {
    condition     = output.service_gateway_id == oci_core_service_gateway.this[0].id
    error_message = "service_gateway_id output must export the created Service Gateway OCID."
  }

  assert {
    condition     = output.route_table_id == oci_core_route_table.private[0].id
    error_message = "route_table_id output must export the created private route table OCID."
  }

  assert {
    condition     = output.security_list_id == oci_core_security_list.private[0].id
    error_message = "security_list_id output must export the created custom security list OCID."
  }
}

run "default_nsg_ingress_and_egress_rules" {
  command = apply

  assert {
    condition     = oci_core_network_security_group.hermes.compartment_id == "ocid1.compartment.oc1..mockcompartment"
    error_message = "Hermes Host NSG must be created in the Target Compartment."
  }

  assert {
    condition     = oci_core_network_security_group.hermes.vcn_id == oci_core_vcn.this[0].id
    error_message = "Hermes Host NSG must be created in the active VCN."
  }

  assert {
    condition     = output.network_security_group_id == oci_core_network_security_group.hermes.id
    error_message = "network_security_group_id output must export the Hermes Host NSG OCID."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.ingress_bastion_ssh.direction == "INGRESS" &&
      oci_core_network_security_group_security_rule.ingress_bastion_ssh.protocol == "6" &&
      oci_core_network_security_group_security_rule.ingress_bastion_ssh.source == "10.0.1.0/24" &&
      oci_core_network_security_group_security_rule.ingress_bastion_ssh.source_type == "CIDR_BLOCK" &&
      oci_core_network_security_group_security_rule.ingress_bastion_ssh.stateless == false &&
      oci_core_network_security_group_security_rule.ingress_bastion_ssh.tcp_options[0].destination_port_range[0].min == 22 &&
      oci_core_network_security_group_security_rule.ingress_bastion_ssh.tcp_options[0].destination_port_range[0].max == 22
    )
    error_message = "NSG must permit stateful TCP/22 ingress strictly from the private subnet CIDR."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.ingress_bastion_hermes_gateway.direction == "INGRESS" &&
      oci_core_network_security_group_security_rule.ingress_bastion_hermes_gateway.protocol == "6" &&
      oci_core_network_security_group_security_rule.ingress_bastion_hermes_gateway.source == "10.0.1.0/24" &&
      oci_core_network_security_group_security_rule.ingress_bastion_hermes_gateway.source_type == "CIDR_BLOCK" &&
      oci_core_network_security_group_security_rule.ingress_bastion_hermes_gateway.stateless == false &&
      oci_core_network_security_group_security_rule.ingress_bastion_hermes_gateway.tcp_options[0].destination_port_range[0].min == 8642 &&
      oci_core_network_security_group_security_rule.ingress_bastion_hermes_gateway.tcp_options[0].destination_port_range[0].max == 8642
    )
    error_message = "NSG must permit stateful TCP/8642 ingress strictly from the private subnet CIDR."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.egress_osn_https.direction == "EGRESS" &&
      oci_core_network_security_group_security_rule.egress_osn_https.protocol == "6" &&
      oci_core_network_security_group_security_rule.egress_osn_https.destination == "all-phx-services-in-oracle-services-network" &&
      oci_core_network_security_group_security_rule.egress_osn_https.destination_type == "SERVICE_CIDR_BLOCK" &&
      oci_core_network_security_group_security_rule.egress_osn_https.tcp_options[0].destination_port_range[0].min == 443 &&
      oci_core_network_security_group_security_rule.egress_osn_https.tcp_options[0].destination_port_range[0].max == 443
    )
    error_message = "NSG must permit HTTPS (443) egress to the regional Oracle Services Network."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.egress_internet_https.direction == "EGRESS" &&
      oci_core_network_security_group_security_rule.egress_internet_https.protocol == "6" &&
      oci_core_network_security_group_security_rule.egress_internet_https.destination == "0.0.0.0/0" &&
      oci_core_network_security_group_security_rule.egress_internet_https.destination_type == "CIDR_BLOCK" &&
      oci_core_network_security_group_security_rule.egress_internet_https.tcp_options[0].destination_port_range[0].min == 443 &&
      oci_core_network_security_group_security_rule.egress_internet_https.tcp_options[0].destination_port_range[0].max == 443
    )
    error_message = "NSG must permit HTTPS (443) egress to the internet."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.egress_internet_dns_tcp.direction == "EGRESS" &&
      oci_core_network_security_group_security_rule.egress_internet_dns_tcp.protocol == "6" &&
      oci_core_network_security_group_security_rule.egress_internet_dns_tcp.destination == "0.0.0.0/0" &&
      oci_core_network_security_group_security_rule.egress_internet_dns_tcp.tcp_options[0].destination_port_range[0].min == 53 &&
      oci_core_network_security_group_security_rule.egress_internet_dns_tcp.tcp_options[0].destination_port_range[0].max == 53
    )
    error_message = "NSG must permit TCP DNS (53) egress to the internet."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.egress_internet_dns_udp.direction == "EGRESS" &&
      oci_core_network_security_group_security_rule.egress_internet_dns_udp.protocol == "17" &&
      oci_core_network_security_group_security_rule.egress_internet_dns_udp.destination == "0.0.0.0/0" &&
      oci_core_network_security_group_security_rule.egress_internet_dns_udp.udp_options[0].destination_port_range[0].min == 53 &&
      oci_core_network_security_group_security_rule.egress_internet_dns_udp.udp_options[0].destination_port_range[0].max == 53
    )
    error_message = "NSG must permit UDP DNS (53) egress to the internet."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.egress_internet_ntp_udp.direction == "EGRESS" &&
      oci_core_network_security_group_security_rule.egress_internet_ntp_udp.protocol == "17" &&
      oci_core_network_security_group_security_rule.egress_internet_ntp_udp.destination == "0.0.0.0/0" &&
      oci_core_network_security_group_security_rule.egress_internet_ntp_udp.udp_options[0].destination_port_range[0].min == 123 &&
      oci_core_network_security_group_security_rule.egress_internet_ntp_udp.udp_options[0].destination_port_range[0].max == 123
    )
    error_message = "NSG must permit UDP NTP (123) egress to the internet."
  }

  assert {
    condition     = length(oci_core_network_security_group_security_rule.egress_additional) == 0
    error_message = "No additional NSG egress rules should be created by default."
  }
}

run "additional_egress_rules_supported" {
  command = plan

  variables {
    additional_egress_rules = [
      {
        description = "Allow outbound SSH to git forge"
        destination = "198.51.100.0/24"
        protocol    = "6"
        min_port    = 22
        max_port    = 22
      },
      {
        description = "Allow custom UDP telemetry"
        destination = "203.0.113.0/24"
        protocol    = "17"
        min_port    = 5000
        max_port    = 5010
      }
    ]
  }

  assert {
    condition     = length(oci_core_network_security_group_security_rule.egress_additional) == 2
    error_message = "Both caller-supplied additional egress rules must be planned."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.egress_additional["0"].direction == "EGRESS" &&
      oci_core_network_security_group_security_rule.egress_additional["0"].protocol == "6" &&
      oci_core_network_security_group_security_rule.egress_additional["0"].destination == "198.51.100.0/24" &&
      oci_core_network_security_group_security_rule.egress_additional["0"].tcp_options[0].destination_port_range[0].min == 22 &&
      oci_core_network_security_group_security_rule.egress_additional["0"].tcp_options[0].destination_port_range[0].max == 22
    )
    error_message = "Additional TCP egress rule must configure destination and TCP port range."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.egress_additional["1"].direction == "EGRESS" &&
      oci_core_network_security_group_security_rule.egress_additional["1"].protocol == "17" &&
      oci_core_network_security_group_security_rule.egress_additional["1"].destination == "203.0.113.0/24" &&
      oci_core_network_security_group_security_rule.egress_additional["1"].udp_options[0].destination_port_range[0].min == 5000 &&
      oci_core_network_security_group_security_rule.egress_additional["1"].udp_options[0].destination_port_range[0].max == 5010
    )
    error_message = "Additional UDP egress rule must configure destination and UDP port range."
  }
}

run "reject_invalid_additional_egress_protocol" {
  command = plan

  variables {
    additional_egress_rules = [
      {
        destination = "198.51.100.0/24"
        protocol    = "99"
      }
    ]
  }

  expect_failures = [
    var.additional_egress_rules,
  ]
}

run "reject_invalid_additional_egress_ports" {
  command = plan

  variables {
    additional_egress_rules = [
      {
        destination = "198.51.100.0/24"
        protocol    = "6"
        min_port    = 9000
        max_port    = 8000
      }
    ]
  }

  expect_failures = [
    var.additional_egress_rules,
  ]
}

run "reject_invalid_additional_egress_cidr" {
  command = plan

  variables {
    additional_egress_rules = [
      {
        destination      = "not-a-cidr"
        destination_type = "CIDR_BLOCK"
        protocol         = "6"
        min_port         = 443
        max_port         = 443
      }
    ]
  }

  expect_failures = [
    var.additional_egress_rules,
  ]
}

run "default_bastion_targets_private_subnet" {
  command = apply

  assert {
    condition     = length(oci_bastion_bastion.this) == 1
    error_message = "Default configuration must create an OCI Bastion."
  }

  assert {
    condition = (
      oci_bastion_bastion.this[0].bastion_type == "STANDARD" &&
      oci_bastion_bastion.this[0].compartment_id == "ocid1.compartment.oc1..mockcompartment" &&
      oci_bastion_bastion.this[0].target_subnet_id == oci_core_subnet.private[0].id &&
      oci_bastion_bastion.this[0].client_cidr_block_allow_list == tolist(["203.0.113.10/32"]) &&
      oci_bastion_bastion.this[0].max_session_ttl_in_seconds == 10800
    )
    error_message = "Managed OCI Bastion must be STANDARD, target the private subnet, apply the client CIDR allowlist, and default to 10800s max TTL."
  }

  assert {
    condition     = output.bastion_id == oci_bastion_bastion.this[0].id
    error_message = "bastion_id output must export the created OCI Bastion OCID."
  }
}

run "override_existing_vcn_subnet_and_bastion" {
  command = apply

  variables {
    existing_vcn_id                      = "ocid1.vcn.oc1.phx.existing"
    existing_subnet_id                   = "ocid1.subnet.oc1.phx.existing"
    existing_bastion_id                  = "ocid1.bastion.oc1.phx.existing"
    bastion_client_cidr_block_allow_list = []
  }

  assert {
    condition = (
      length(oci_core_vcn.this) == 0 &&
      length(oci_core_nat_gateway.this) == 0 &&
      length(oci_core_service_gateway.this) == 0 &&
      length(oci_core_route_table.private) == 0 &&
      length(oci_core_security_list.private) == 0 &&
      length(oci_core_subnet.private) == 0 &&
      length(oci_bastion_bastion.this) == 0
    )
    error_message = "Supplying existing VCN, subnet, and Bastion IDs must skip creating all corresponding managed resources."
  }

  assert {
    condition     = oci_core_network_security_group.hermes.vcn_id == "ocid1.vcn.oc1.phx.existing"
    error_message = "Hermes Host NSG must attach to existing_vcn_id."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.ingress_bastion_ssh.source == "10.20.1.0/24" &&
      oci_core_network_security_group_security_rule.ingress_bastion_hermes_gateway.source == "10.20.1.0/24"
    )
    error_message = "NSG ingress rules must derive their source CIDR from the existing private subnet."
  }

  assert {
    condition = (
      output.vcn_id == "ocid1.vcn.oc1.phx.existing" &&
      output.private_subnet_id == "ocid1.subnet.oc1.phx.existing" &&
      output.private_subnet_cidr_block == "10.20.1.0/24" &&
      output.bastion_id == "ocid1.bastion.oc1.phx.existing" &&
      output.nat_gateway_id == null &&
      output.service_gateway_id == null &&
      output.route_table_id == null &&
      output.security_list_id == null
    )
    error_message = "Outputs must wire to the supplied existing IDs and emit null for skipped managed network resources."
  }
}

run "override_existing_vcn_only" {
  command = apply

  variables {
    existing_vcn_id = "ocid1.vcn.oc1.phx.existing"
  }

  assert {
    condition = (
      length(oci_core_vcn.this) == 0 &&
      length(oci_core_nat_gateway.this) == 0 &&
      length(oci_core_service_gateway.this) == 0 &&
      length(oci_core_route_table.private) == 0
    )
    error_message = "Supplying existing_vcn_id must skip creating VCN and VCN-scoped gateways and route table."
  }

  assert {
    condition = (
      length(oci_core_security_list.private) == 1 &&
      length(oci_core_subnet.private) == 1 &&
      oci_core_subnet.private[0].vcn_id == "ocid1.vcn.oc1.phx.existing" &&
      oci_core_network_security_group.hermes.vcn_id == "ocid1.vcn.oc1.phx.existing" &&
      length(oci_bastion_bastion.this) == 1 &&
      oci_bastion_bastion.this[0].target_subnet_id == oci_core_subnet.private[0].id
    )
    error_message = "Supplying only existing_vcn_id must still create the private subnet, custom security list, NSG, and Bastion inside the existing VCN."
  }

  assert {
    condition = (
      output.vcn_id == "ocid1.vcn.oc1.phx.existing" &&
      output.private_subnet_id == oci_core_subnet.private[0].id &&
      output.security_list_id == oci_core_security_list.private[0].id &&
      output.nat_gateway_id == null &&
      output.service_gateway_id == null &&
      output.route_table_id == null
    )
    error_message = "Outputs must reflect the existing VCN alongside the created private subnet and security list."
  }
}

run "override_existing_bastion_only" {
  command = apply

  variables {
    existing_bastion_id                  = "ocid1.bastion.oc1.phx.existing"
    bastion_client_cidr_block_allow_list = []
  }

  assert {
    condition = (
      length(oci_core_vcn.this) == 1 &&
      length(oci_core_subnet.private) == 1 &&
      length(oci_bastion_bastion.this) == 0 &&
      output.bastion_id == "ocid1.bastion.oc1.phx.existing"
    )
    error_message = "Supplying existing_bastion_id must skip creating the Bastion while still provisioning the managed VCN and subnet."
  }
}

run "vcn_flow_logs_disabled_by_default" {
  command = apply

  assert {
    condition = (
      length(oci_logging_log_group.vcn_flow_logs) == 0 &&
      length(oci_logging_log.vcn_flow_logs) == 0 &&
      output.vcn_flow_log_group_id == null &&
      output.vcn_flow_log_id == null
    )
    error_message = "VCN Flow Logs must default to disabled to protect the 10 GB monthly Always Free Logging allowance."
  }
}

run "vcn_flow_logs_enabled_when_opted_in" {
  command = apply

  variables {
    enable_vcn_flow_logs = true
  }

  assert {
    condition = (
      length(oci_logging_log_group.vcn_flow_logs) == 1 &&
      oci_logging_log_group.vcn_flow_logs[0].compartment_id == "ocid1.compartment.oc1..mockcompartment" &&
      length(oci_logging_log.vcn_flow_logs) == 1 &&
      oci_logging_log.vcn_flow_logs[0].log_group_id == oci_logging_log_group.vcn_flow_logs[0].id &&
      oci_logging_log.vcn_flow_logs[0].log_type == "SERVICE" &&
      oci_logging_log.vcn_flow_logs[0].is_enabled == true &&
      oci_logging_log.vcn_flow_logs[0].retention_duration == 30 &&
      oci_logging_log.vcn_flow_logs[0].configuration[0].source[0].source_type == "OCISERVICE" &&
      oci_logging_log.vcn_flow_logs[0].configuration[0].source[0].service == "flowlogs" &&
      oci_logging_log.vcn_flow_logs[0].configuration[0].source[0].category == "all" &&
      oci_logging_log.vcn_flow_logs[0].configuration[0].source[0].resource == oci_core_subnet.private[0].id
    )
    error_message = "Enabling VCN Flow Logs must create a log group and service flow log targeting the private subnet."
  }

  assert {
    condition = (
      output.vcn_flow_log_group_id == oci_logging_log_group.vcn_flow_logs[0].id &&
      output.vcn_flow_log_id == oci_logging_log.vcn_flow_logs[0].id
    )
    error_message = "Opt-in VCN Flow Log outputs must export the created log group and flow log OCIDs."
  }
}

run "vcn_flow_logs_targets_existing_subnet_when_opted_in" {
  command = apply

  variables {
    existing_vcn_id                      = "ocid1.vcn.oc1.phx.existing"
    existing_subnet_id                   = "ocid1.subnet.oc1.phx.existing"
    existing_bastion_id                  = "ocid1.bastion.oc1.phx.existing"
    bastion_client_cidr_block_allow_list = []
    enable_vcn_flow_logs                 = true
  }

  assert {
    condition = (
      length(oci_logging_log.vcn_flow_logs) == 1 &&
      oci_logging_log.vcn_flow_logs[0].configuration[0].source[0].resource == "ocid1.subnet.oc1.phx.existing"
    )
    error_message = "Opt-in VCN Flow Logs must target existing_subnet_id when reusing an existing subnet."
  }
}
