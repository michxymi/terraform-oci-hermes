locals {
  data_volume_device = "/dev/oracleoci/oraclevdb"
}

resource "oci_core_volume" "data" {
  availability_domain = local.availability_domain
  compartment_id      = var.compartment_ocid
  display_name        = "${var.name_prefix}-data-volume"
  size_in_gbs         = var.data_volume_size_in_gbs
  kms_key_id          = var.kms_key_id
  freeform_tags       = var.freeform_tags
}

resource "oci_core_volume_attachment" "data" {
  attachment_type                     = "paravirtualized"
  instance_id                         = oci_core_instance.hermes.id
  volume_id                           = oci_core_volume.data.id
  display_name                        = "${var.name_prefix}-data-attachment"
  device                              = local.data_volume_device
  is_pv_encryption_in_transit_enabled = true
}

# Custom Always Free backup policy attached exclusively to the persistent Data Volume
# (never to the ephemeral Boot Volume) so even a split two-host deployment remains
# within OCI's tenancy-wide 5-backup Always Free cap.
resource "oci_core_volume_backup_policy" "data" {
  compartment_id = var.compartment_ocid
  display_name   = "${var.name_prefix}-data-backup-policy"
  freeform_tags  = var.freeform_tags

  schedules {
    backup_type       = "INCREMENTAL"
    period            = "ONE_WEEK"
    retention_seconds = var.backup_retention_count * 7 * 86400
    time_zone         = "UTC"
    day_of_week       = "SUNDAY"
    hour_of_day       = 3
    offset_type       = "STRUCTURED"
  }
}

resource "oci_core_volume_backup_policy_assignment" "data" {
  asset_id  = oci_core_volume.data.id
  policy_id = oci_core_volume_backup_policy.data.id
}
