output "vcn_id" {
  description = "OCID of the VCN hosting the Hermes Host."
  value       = local.vcn_id
}

output "private_subnet_id" {
  description = "OCID of the private subnet hosting the Hermes Host."
  value       = local.private_subnet_id
}

output "private_subnet_cidr_block" {
  description = "IPv4 CIDR block of the private subnet hosting the Hermes Host."
  value       = local.private_subnet_cidr_block
}

output "nat_gateway_id" {
  description = "OCID of the managed OCI NAT Gateway, or null when reusing an existing VCN."
  value       = local.create_vcn ? oci_core_nat_gateway.this[0].id : null
}

output "service_gateway_id" {
  description = "OCID of the managed OCI Service Gateway, or null when reusing an existing VCN."
  value       = local.create_vcn ? oci_core_service_gateway.this[0].id : null
}

output "route_table_id" {
  description = "OCID of the managed private route table, or null when reusing an existing VCN."
  value       = local.create_vcn ? oci_core_route_table.private[0].id : null
}

output "security_list_id" {
  description = "OCID of the managed private security list (zero ingress; intra-subnet Bastion egress only), or null when reusing an existing subnet."
  value       = local.create_subnet ? oci_core_security_list.private[0].id : null
}

output "network_security_group_id" {
  description = "OCID of the Hermes Host Network Security Group (NSG)."
  value       = oci_core_network_security_group.hermes.id
}

output "bastion_id" {
  description = "OCID of the OCI Bastion targeting the private subnet."
  value       = local.bastion_id
}

output "vcn_flow_log_group_id" {
  description = "OCID of the OCI Logging Log Group for opt-in VCN Flow Logs, or null when disabled."
  value       = var.enable_vcn_flow_logs ? oci_logging_log_group.vcn_flow_logs[0].id : null
}

output "vcn_flow_log_id" {
  description = "OCID of the OCI Logging VCN Flow Log, or null when disabled."
  value       = var.enable_vcn_flow_logs ? oci_logging_log.vcn_flow_logs[0].id : null
}

output "availability_domain" {
  description = "OCI Availability Domain hosting the Hermes Host and Data Volume."
  value       = local.availability_domain
}

output "instance_id" {
  description = "OCID of the Hermes Host compute instance."
  value       = oci_core_instance.hermes.id
}

output "instance_image_id" {
  description = "OCID of the Oracle Linux 9 ARM64 host OS image that the Hermes Host booted from (either auto-discovered or explicitly pinned via host_image_id)."
  value       = oci_core_instance.hermes.source_details[0].source_id
}

output "instance_private_ip" {
  description = "Private IPv4 address of the Hermes Host inside the private subnet."
  value       = oci_core_instance.hermes.private_ip
}

output "data_volume_id" {
  description = "OCID of the persistent Data Volume attached to the Hermes Host."
  value       = oci_core_volume.data.id
}

output "data_volume_backup_policy_id" {
  description = "OCID of the custom OCI Volume Backup Policy protecting the Data Volume."
  value       = oci_core_volume_backup_policy.data.id
}

output "budget_id" {
  description = "OCID of the optional $1 monthly OCI Budget targeting the Target Compartment, or null when disabled."
  value       = local.create_budget ? oci_budget_budget.this[0].id : null
}

output "budget_alert_rule_id" {
  description = "OCID of the optional OCI Budget actual-spend alert rule, or null when disabled."
  value       = local.create_budget ? oci_budget_alert_rule.this[0].id : null
}

output "budget_forecast_alert_rule_id" {
  description = "OCID of the optional OCI Budget forecast-spend alert rule, or null when disabled."
  value       = local.create_budget ? oci_budget_alert_rule.forecast[0].id : null
}

output "bastion_managed_ssh_command" {
  description = "Ready-to-run OCI CLI command to create an ephemeral OCI Bastion Managed SSH session to the Hermes Host."
  value       = "oci bastion session create-managed-ssh --bastion-id ${local.bastion_id} --target-resource-id ${oci_core_instance.hermes.id} --target-os-username opc --ssh-public-key-file ~/.ssh/id_ed25519.pub --session-ttl ${local.bastion_example_session_ttl_in_seconds}"
}

output "bastion_port_forwarding_command" {
  description = "Ready-to-run OCI CLI command to create an ephemeral OCI Bastion SSH port-forwarding session to the Hermes gateway port (8642)."
  value       = "oci bastion session create-port-forwarding --bastion-id ${local.bastion_id} --target-private-ip ${oci_core_instance.hermes.private_ip} --target-port ${local.hermes_gateway_port} --ssh-public-key-file ~/.ssh/id_ed25519.pub --session-ttl ${local.bastion_example_session_ttl_in_seconds}"
}

output "vault_id" {
  description = "OCID of the OCI Vault storing Agent Secrets for the Hermes Host."
  value       = local.vault_id
}

output "vault_master_key_id" {
  description = "OCID of the managed software-protected AES-256 master encryption key in OCI Vault, or null when reusing an existing Vault."
  value       = local.create_vault ? oci_kms_key.master[0].id : null
}

output "dynamic_group_id" {
  description = "OCID of the managed Instance Principal Dynamic Group matching the Hermes Host, or null when Dynamic Group creation is disabled."
  value       = var.create_dynamic_group ? oci_identity_dynamic_group.hermes[0].id : null
}

output "dynamic_group_name" {
  description = "Name of the Instance Principal Dynamic Group granted read-only Vault access, or null when Dynamic Group creation is disabled without an existing group name."
  value       = local.dynamic_group_name
}

output "vault_iam_policy_id" {
  description = "OCID of the least-privilege OCI IAM policy granting the Dynamic Group read-only access to Agent Secrets in the Vault, or null when no Dynamic Group is configured."
  value       = local.create_vault_iam_policy ? oci_identity_policy.vault_secret_read[0].id : null
}

output "cloudflare_tunnel_token_secret_name" {
  description = "Configured OCI Vault secret name storing the Cloudflare Tunnel Token when Cloudflare Tunnel is enabled, or null when disabled."
  value       = var.enable_cloudflare_tunnel ? var.cloudflare_tunnel_token_secret_name : null
}
