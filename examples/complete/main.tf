module "hermes" {
  source = "../.."

  compartment_ocid                     = var.compartment_ocid
  tenancy_ocid                         = var.tenancy_ocid
  name_prefix                          = var.name_prefix
  hermes_image                         = var.hermes_image
  bastion_client_cidr_block_allow_list = var.bastion_client_cidr_block_allow_list
  availability_domain                  = var.availability_domain
  ocpus                                = var.ocpus
  memory_in_gbs                        = var.memory_in_gbs
  boot_volume_size_in_gbs              = var.boot_volume_size_in_gbs
  data_volume_size_in_gbs              = var.data_volume_size_in_gbs
  backup_retention_count               = var.backup_retention_count
  budget_alert_email                   = var.budget_alert_email
  enable_vcn_flow_logs                 = var.enable_vcn_flow_logs
  enable_cloudflare_tunnel             = var.enable_cloudflare_tunnel
  cloudflared_image                    = var.cloudflared_image
  cloudflare_tunnel_token_secret_name  = var.cloudflare_tunnel_token_secret_name
  cloudflare_tunnel_edge_cidr_blocks   = var.cloudflare_tunnel_edge_cidr_blocks
  freeform_tags                        = var.freeform_tags
}
