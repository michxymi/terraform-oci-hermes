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
}

variables {
  compartment_ocid = "ocid1.compartment.oc1..mockcompartment"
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
