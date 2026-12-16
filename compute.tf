locals {
  compute_shape       = "VM.Standard.A1.Flex"
  availability_domain = var.availability_domain != null ? var.availability_domain : data.oci_identity_availability_domains.this[0].availability_domains[0].name
  instance_image_id   = var.host_image_id != null ? var.host_image_id : data.oci_core_images.oracle_linux_9[0].images[0].id
  instance_metadata = merge(
    {
      user_data = base64gzip(local.cloud_init_config)
    },
    var.ssh_public_key != null ? { ssh_authorized_keys = var.ssh_public_key } : {}
  )
}

data "oci_identity_availability_domains" "this" {
  count = var.availability_domain == null ? 1 : 0

  compartment_id = var.compartment_ocid
}

data "oci_core_images" "oracle_linux_9" {
  count = var.host_image_id == null ? 1 : 0

  compartment_id           = var.compartment_ocid
  operating_system         = "Oracle Linux"
  operating_system_version = "9"
  shape                    = local.compute_shape
  state                    = "AVAILABLE"
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"

  filter {
    name   = "display_name"
    values = ["^Oracle-Linux-9\\.[0-9]+-aarch64-20[0-9]{2}\\.[0-9]{2}\\.[0-9]{2}-[0-9]+$"]
    regex  = true
  }
}

resource "terraform_data" "hermes_image_pin" {
  input = var.host_image_id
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
    source_id               = local.instance_image_id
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

  lifecycle {
    ignore_changes = [
      source_details[0].source_id,
    ]
    replace_triggered_by = [
      terraform_data.hermes_image_pin,
    ]
  }
}
