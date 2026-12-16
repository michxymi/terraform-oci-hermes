locals {
  create_vault            = var.existing_vault_id == null
  vault_id                = local.create_vault ? oci_kms_vault.this[0].id : var.existing_vault_id
  create_vault_iam_policy = var.create_dynamic_group || var.existing_dynamic_group_name != null
  dynamic_group_name      = var.create_dynamic_group ? oci_identity_dynamic_group.hermes[0].name : var.existing_dynamic_group_name
}

# Always Free Standard OCI Vault (DEFAULT) and software-protected AES-256 master key
# for out-of-band Agent Secrets (ADR-0003). Terraform never accepts or stores secret values.
resource "oci_kms_vault" "this" {
  count = local.create_vault ? 1 : 0

  compartment_id = var.compartment_ocid
  display_name   = "${var.name_prefix}-vault"
  vault_type     = "DEFAULT"
  freeform_tags  = var.freeform_tags
}

resource "oci_kms_key" "master" {
  count = local.create_vault ? 1 : 0

  compartment_id      = var.compartment_ocid
  display_name        = "${var.name_prefix}-vault-master-key"
  management_endpoint = oci_kms_vault.this[0].management_endpoint
  protection_mode     = "SOFTWARE"
  freeform_tags       = var.freeform_tags

  key_shape {
    algorithm = "AES"
    length    = 32
  }
}

resource "oci_identity_dynamic_group" "hermes" {
  count = var.create_dynamic_group ? 1 : 0

  compartment_id = var.tenancy_ocid
  name           = "${var.name_prefix}-host-dg"
  description    = "Instance Principal Dynamic Group matching the ${var.name_prefix} Hermes Host instance"
  matching_rule  = "ALL {instance.id = '${oci_core_instance.hermes.id}'}"
  freeform_tags  = var.freeform_tags
}

resource "oci_identity_policy" "vault_secret_read" {
  count = local.create_vault_iam_policy ? 1 : 0

  compartment_id = var.compartment_ocid
  name           = "${var.name_prefix}-vault-secret-read"
  description    = "Least-privilege read-only access for the ${var.name_prefix} Hermes Host Dynamic Group to inspect secrets and read secret bundles in OCI Vault"
  freeform_tags  = var.freeform_tags

  statements = concat(
    [
      "Allow dynamic-group ${local.dynamic_group_name} to inspect secrets in compartment id ${var.compartment_ocid} where target.vault.id = '${local.vault_id}'",
    ],
    length(var.vault_secret_names) > 0
    ? concat(
      [
        for secret_name in distinct(var.vault_secret_names) :
        "Allow dynamic-group ${local.dynamic_group_name} to read secret-bundles in compartment id ${var.compartment_ocid} where all {target.vault.id = '${local.vault_id}', target.secret.name = '${secret_name}'}"
      ],
      var.enable_cloudflare_tunnel ? [
        "Allow dynamic-group ${local.dynamic_group_name} to read secret-bundles in compartment id ${var.compartment_ocid} where all {target.vault.id = '${local.vault_id}', target.secret.name = '${var.cloudflare_tunnel_token_secret_name}'}"
      ] : []
    )
    : [
      "Allow dynamic-group ${local.dynamic_group_name} to read secret-bundles in compartment id ${var.compartment_ocid} where target.vault.id = '${local.vault_id}'",
    ]
  )
}
