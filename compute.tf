data "oci_identity_availability_domains" "this" {
  count = var.availability_domain == null ? 1 : 0

  compartment_id = var.compartment_ocid
}

data "oci_core_images" "oracle_linux_9" {
  compartment_id           = var.compartment_ocid
  operating_system         = "Oracle Linux"
  operating_system_version = "9"
  shape                    = local.compute_shape
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

resource "oci_core_instance" "hermes" {
  availability_domain                 = local.availability_domain
  compartment_id                      = var.compartment_ocid
  display_name                        = "${var.name_prefix}-host"
  shape                               = local.compute_shape
  preserve_boot_volume                = false
  is_pv_encryption_in_transit_enabled = true
  freeform_tags                       = var.freeform_tags

  shape_config {
    ocpus         = var.ocpus
    memory_in_gbs = var.memory_in_gbs
  }

  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.oracle_linux_9.images[0].id
    boot_volume_size_in_gbs = var.boot_volume_size_in_gbs
    kms_key_id              = var.kms_key_id
  }

  create_vnic_details {
    subnet_id        = local.private_subnet_id
    assign_public_ip = false
    nsg_ids          = [oci_core_network_security_group.hermes.id]
    display_name     = "${var.name_prefix}-host-vnic"
    hostname_label   = "${local.dns_label_prefix}host"
    freeform_tags    = var.freeform_tags
  }

  agent_config {
    are_all_plugins_disabled = false
    is_management_disabled   = false
    is_monitoring_disabled   = false

    plugins_config {
      name          = "Bastion"
      desired_state = "ENABLED"
    }

    plugins_config {
      name          = "Compute Instance Monitoring"
      desired_state = "ENABLED"
    }
  }

  metadata = local.instance_metadata
}
