locals {
  # OCI DNS labels allow at most 15 lowercase alphanumeric characters starting with a letter.
  # Reserve 4 characters for suffixes such as "vcn" or "priv".
  dns_label_prefix = substr(replace(lower(var.name_prefix), "/[^a-z0-9]/", ""), 0, 11)

  create_vcn     = var.existing_vcn_id == null
  create_subnet  = var.existing_subnet_id == null
  create_bastion = var.existing_bastion_id == null

  vcn_id                    = local.create_vcn ? oci_core_vcn.this[0].id : var.existing_vcn_id
  private_subnet_id         = local.create_subnet ? oci_core_subnet.private[0].id : var.existing_subnet_id
  private_subnet_cidr_block = local.create_subnet ? var.private_subnet_cidr_block : data.oci_core_subnet.existing[0].cidr_block
  bastion_id                = local.create_bastion ? oci_bastion_bastion.this[0].id : var.existing_bastion_id

  osn_service_id = data.oci_core_services.all_oci_services.services[0].id
  osn_cidr_block = data.oci_core_services.all_oci_services.services[0].cidr_block

  hermes_gateway_port = 8642
  compute_shape       = "VM.Standard.A1.Flex"
  availability_domain = var.availability_domain != null ? var.availability_domain : data.oci_identity_availability_domains.this[0].availability_domains[0].name
  instance_metadata = merge(
    {
      user_data = base64encode(local.cloud_init_config)
    },
    var.ssh_public_key != null ? { ssh_authorized_keys = var.ssh_public_key } : {}
  )

  create_vault            = var.existing_vault_id == null
  vault_id                = local.create_vault ? oci_kms_vault.this[0].id : var.existing_vault_id
  create_vault_iam_policy = var.create_dynamic_group || var.existing_dynamic_group_name != null
  dynamic_group_name      = var.create_dynamic_group ? oci_identity_dynamic_group.hermes[0].name : var.existing_dynamic_group_name
}
