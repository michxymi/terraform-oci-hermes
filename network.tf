locals {
  create_vcn     = var.existing_vcn_id == null
  create_subnet  = var.existing_subnet_id == null
  create_bastion = var.existing_bastion_id == null

  vcn_id                                 = local.create_vcn ? oci_core_vcn.this[0].id : var.existing_vcn_id
  private_subnet_id                      = local.create_subnet ? oci_core_subnet.private[0].id : var.existing_subnet_id
  private_subnet_cidr_block              = local.create_subnet ? var.private_subnet_cidr_block : data.oci_core_subnet.existing[0].cidr_block
  bastion_id                             = local.create_bastion ? oci_bastion_bastion.this[0].id : var.existing_bastion_id
  bastion_example_session_ttl_in_seconds = min(3600, var.bastion_max_session_ttl_in_seconds)

  osn_service_id = data.oci_core_services.all_oci_services.services[0].id
  osn_cidr_block = data.oci_core_services.all_oci_services.services[0].cidr_block

  cloudflare_tunnel_edge_cidr_blocks = toset(var.enable_cloudflare_tunnel ? var.cloudflare_tunnel_edge_cidr_blocks : [])
}

data "oci_core_services" "all_oci_services" {
  filter {
    name   = "name"
    values = ["All .* Services In Oracle Services Network"]
    regex  = true
  }
}

data "oci_core_subnet" "existing" {
  count = local.create_subnet ? 0 : 1

  subnet_id = var.existing_subnet_id
}

resource "oci_core_vcn" "this" {
  count = local.create_vcn ? 1 : 0

  compartment_id = var.compartment_ocid
  cidr_blocks    = [var.vcn_cidr_block]
  display_name   = "${var.name_prefix}-vcn"
  dns_label      = "${local.dns_label_prefix}vcn"
  freeform_tags  = var.freeform_tags
}

resource "oci_core_nat_gateway" "this" {
  count = local.create_vcn ? 1 : 0

  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.this[0].id
  display_name   = "${var.name_prefix}-nat-gateway"
  block_traffic  = false
  freeform_tags  = var.freeform_tags
}

resource "oci_core_service_gateway" "this" {
  count = local.create_vcn ? 1 : 0

  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.this[0].id
  display_name   = "${var.name_prefix}-service-gateway"
  freeform_tags  = var.freeform_tags

  services {
    service_id = local.osn_service_id
  }
}

resource "oci_core_route_table" "private" {
  count = local.create_vcn ? 1 : 0

  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.this[0].id
  display_name   = "${var.name_prefix}-private-rt"
  freeform_tags  = var.freeform_tags

  route_rules {
    description       = "Default outbound internet traffic via NAT Gateway"
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.this[0].id
  }

  route_rules {
    description       = "Private Oracle Services Network traffic via Service Gateway"
    destination       = local.osn_cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.this[0].id
  }
}

# Attach a tightly scoped custom security list to the private subnet so OCI does
# not attach the VCN default security list (which would bypass NSG rules because
# OCI evaluates security lists and NSGs as an additive union).
# Zero ingress rules and zero internet egress rules are permitted here; only
# intra-subnet TCP/22 and TCP/8642 egress are included because OCI Bastion's
# private endpoint VNIC resides in this subnet and does not support NSGs.
resource "oci_core_security_list" "private" {
  count = local.create_subnet ? 1 : 0

  compartment_id = var.compartment_ocid
  vcn_id         = local.vcn_id
  display_name   = "${var.name_prefix}-private-bastion-sl"
  freeform_tags  = var.freeform_tags

  egress_security_rules {
    description      = "Allow OCI Bastion private endpoint to initiate SSH (TCP/22) inside the private subnet"
    destination      = var.private_subnet_cidr_block
    destination_type = "CIDR_BLOCK"
    protocol         = "6"
    stateless        = false

    tcp_options {
      min = 22
      max = 22
    }
  }

  egress_security_rules {
    description      = "Allow OCI Bastion private endpoint to initiate Hermes gateway port-forwarding (TCP/8642) inside the private subnet"
    destination      = var.private_subnet_cidr_block
    destination_type = "CIDR_BLOCK"
    protocol         = "6"
    stateless        = false

    tcp_options {
      min = local.hermes_gateway_port
      max = local.hermes_gateway_port
    }
  }
}

resource "oci_core_subnet" "private" {
  count = local.create_subnet ? 1 : 0

  compartment_id             = var.compartment_ocid
  vcn_id                     = local.vcn_id
  cidr_block                 = var.private_subnet_cidr_block
  display_name               = "${var.name_prefix}-private-subnet"
  dns_label                  = "${local.dns_label_prefix}priv"
  prohibit_public_ip_on_vnic = true
  prohibit_internet_ingress  = true
  route_table_id             = local.create_vcn ? oci_core_route_table.private[0].id : null
  security_list_ids          = [oci_core_security_list.private[0].id]
  freeform_tags              = var.freeform_tags
}

resource "oci_core_network_security_group" "hermes" {
  compartment_id = var.compartment_ocid
  vcn_id         = local.vcn_id
  display_name   = "${var.name_prefix}-host-nsg"
  freeform_tags  = var.freeform_tags
}

resource "oci_core_network_security_group_security_rule" "ingress_bastion_ssh" {
  network_security_group_id = oci_core_network_security_group.hermes.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = local.private_subnet_cidr_block
  source_type               = "CIDR_BLOCK"
  stateless                 = false
  description               = "Allow SSH (TCP/22) from OCI Bastion and private subnet"

  tcp_options {
    destination_port_range {
      min = 22
      max = 22
    }
  }
}

resource "oci_core_network_security_group_security_rule" "ingress_bastion_hermes_gateway" {
  network_security_group_id = oci_core_network_security_group.hermes.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = local.private_subnet_cidr_block
  source_type               = "CIDR_BLOCK"
  stateless                 = false
  description               = "Allow Hermes gateway (TCP/8642) from OCI Bastion port forwarding and private subnet"

  tcp_options {
    destination_port_range {
      min = local.hermes_gateway_port
      max = local.hermes_gateway_port
    }
  }
}

resource "oci_core_network_security_group_security_rule" "egress_osn_https" {
  network_security_group_id = oci_core_network_security_group.hermes.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination               = local.osn_cidr_block
  destination_type          = "SERVICE_CIDR_BLOCK"
  stateless                 = false
  description               = "Allow HTTPS (TCP/443) to Oracle Services Network via Service Gateway"

  tcp_options {
    destination_port_range {
      min = 443
      max = 443
    }
  }
}

resource "oci_core_network_security_group_security_rule" "egress_internet_https" {
  network_security_group_id = oci_core_network_security_group.hermes.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
  stateless                 = false
  description               = "Allow HTTPS (TCP/443) outbound via NAT Gateway"

  tcp_options {
    destination_port_range {
      min = 443
      max = 443
    }
  }
}

resource "oci_core_network_security_group_security_rule" "egress_internet_dns_tcp" {
  network_security_group_id = oci_core_network_security_group.hermes.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
  stateless                 = false
  description               = "Allow DNS (TCP/53) outbound via NAT Gateway"

  tcp_options {
    destination_port_range {
      min = 53
      max = 53
    }
  }
}

resource "oci_core_network_security_group_security_rule" "egress_internet_dns_udp" {
  network_security_group_id = oci_core_network_security_group.hermes.id
  direction                 = "EGRESS"
  protocol                  = "17"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
  stateless                 = false
  description               = "Allow DNS (UDP/53) outbound via NAT Gateway"

  udp_options {
    destination_port_range {
      min = 53
      max = 53
    }
  }
}

resource "oci_core_network_security_group_security_rule" "egress_internet_ntp_udp" {
  network_security_group_id = oci_core_network_security_group.hermes.id
  direction                 = "EGRESS"
  protocol                  = "17"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
  stateless                 = false
  description               = "Allow NTP (UDP/123) outbound via NAT Gateway"

  udp_options {
    destination_port_range {
      min = 123
      max = 123
    }
  }
}

resource "oci_core_network_security_group_security_rule" "egress_cloudflare_tunnel_tcp" {
  for_each = local.cloudflare_tunnel_edge_cidr_blocks

  network_security_group_id = oci_core_network_security_group.hermes.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination               = each.value
  destination_type          = "CIDR_BLOCK"
  stateless                 = false
  description               = "Allow Cloudflare Tunnel (TCP/${local.cloudflare_tunnel_port}) egress to Cloudflare edge ${each.value}"

  tcp_options {
    destination_port_range {
      min = local.cloudflare_tunnel_port
      max = local.cloudflare_tunnel_port
    }
  }
}

resource "oci_core_network_security_group_security_rule" "egress_cloudflare_tunnel_udp" {
  for_each = local.cloudflare_tunnel_edge_cidr_blocks

  network_security_group_id = oci_core_network_security_group.hermes.id
  direction                 = "EGRESS"
  protocol                  = "17"
  destination               = each.value
  destination_type          = "CIDR_BLOCK"
  stateless                 = false
  description               = "Allow Cloudflare Tunnel (UDP/${local.cloudflare_tunnel_port}) egress to Cloudflare edge ${each.value}"

  udp_options {
    destination_port_range {
      min = local.cloudflare_tunnel_port
      max = local.cloudflare_tunnel_port
    }
  }
}

resource "oci_core_network_security_group_security_rule" "egress_additional" {
  for_each = { for idx, rule in var.additional_egress_rules : tostring(idx) => rule }

  network_security_group_id = oci_core_network_security_group.hermes.id
  direction                 = "EGRESS"
  protocol                  = each.value.protocol
  destination               = each.value.destination
  destination_type          = each.value.destination_type
  stateless                 = each.value.stateless
  description               = each.value.description

  dynamic "tcp_options" {
    for_each = each.value.protocol == "6" && each.value.min_port != null ? [1] : []
    content {
      destination_port_range {
        min = each.value.min_port
        max = each.value.max_port
      }
    }
  }

  dynamic "udp_options" {
    for_each = each.value.protocol == "17" && each.value.min_port != null ? [1] : []
    content {
      destination_port_range {
        min = each.value.min_port
        max = each.value.max_port
      }
    }
  }
}

resource "oci_bastion_bastion" "this" {
  count = local.create_bastion ? 1 : 0

  bastion_type                 = "STANDARD"
  compartment_id               = var.compartment_ocid
  target_subnet_id             = local.private_subnet_id
  name                         = "${var.name_prefix}-bastion"
  client_cidr_block_allow_list = var.bastion_client_cidr_block_allow_list
  max_session_ttl_in_seconds   = var.bastion_max_session_ttl_in_seconds
  freeform_tags                = var.freeform_tags
}

resource "oci_logging_log_group" "vcn_flow_logs" {
  count = var.enable_vcn_flow_logs ? 1 : 0

  compartment_id = var.compartment_ocid
  display_name   = "${var.name_prefix}-vcn-flow-logs"
  description    = "Log group for opt-in Hermes Host private subnet VCN Flow Logs"
  freeform_tags  = var.freeform_tags
}

resource "oci_logging_log" "vcn_flow_logs" {
  count = var.enable_vcn_flow_logs ? 1 : 0

  display_name       = "${var.name_prefix}-private-subnet-flow-log"
  log_group_id       = oci_logging_log_group.vcn_flow_logs[0].id
  log_type           = "SERVICE"
  is_enabled         = true
  retention_duration = var.vcn_flow_logs_retention_duration
  freeform_tags      = var.freeform_tags

  configuration {
    compartment_id = var.compartment_ocid

    source {
      category    = "all"
      resource    = local.private_subnet_id
      service     = "flowlogs"
      source_type = "OCISERVICE"
    }
  }
}
