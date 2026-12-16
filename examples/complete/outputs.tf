output "vcn_id" {
  description = "OCID of the VCN hosting the Hermes Host."
  value       = module.hermes.vcn_id
}

output "private_subnet_id" {
  description = "OCID of the private subnet hosting the Hermes Host."
  value       = module.hermes.private_subnet_id
}

output "bastion_id" {
  description = "OCID of the OCI Bastion targeting the private subnet."
  value       = module.hermes.bastion_id
}

output "availability_domain" {
  description = "OCI Availability Domain hosting the Hermes Host and Data Volume."
  value       = module.hermes.availability_domain
}

output "instance_id" {
  description = "OCID of the Hermes Host compute instance."
  value       = module.hermes.instance_id
}

output "instance_private_ip" {
  description = "Private IPv4 address of the Hermes Host inside the private subnet."
  value       = module.hermes.instance_private_ip
}

output "data_volume_id" {
  description = "OCID of the persistent Data Volume attached to the Hermes Host."
  value       = module.hermes.data_volume_id
}

output "data_volume_backup_policy_id" {
  description = "OCID of the custom OCI Volume Backup Policy protecting the Data Volume."
  value       = module.hermes.data_volume_backup_policy_id
}

output "vault_id" {
  description = "OCID of the OCI Vault storing Agent Secrets for the Hermes Host."
  value       = module.hermes.vault_id
}

output "vault_master_key_id" {
  description = "OCID of the software-protected AES-256 master encryption key in OCI Vault."
  value       = module.hermes.vault_master_key_id
}

output "dynamic_group_name" {
  description = "Name of the Instance Principal Dynamic Group granted read-only Vault access."
  value       = module.hermes.dynamic_group_name
}

output "vault_iam_policy_id" {
  description = "OCID of the least-privilege OCI IAM policy granting read-only access to Agent Secrets in the Vault."
  value       = module.hermes.vault_iam_policy_id
}

output "budget_id" {
  description = "OCID of the optional $1 monthly OCI Budget targeting the Target Compartment, or null when disabled."
  value       = module.hermes.budget_id
}

output "vcn_flow_log_id" {
  description = "OCID of the opt-in OCI Logging VCN Flow Log on the private subnet, or null when disabled."
  value       = module.hermes.vcn_flow_log_id
}

output "bastion_managed_ssh_command" {
  description = "Ready-to-run OCI CLI command to create an ephemeral OCI Bastion Managed SSH session to the Hermes Host."
  value       = module.hermes.bastion_managed_ssh_command
}

output "bastion_port_forwarding_command" {
  description = "Ready-to-run OCI CLI command to create an ephemeral OCI Bastion SSH port-forwarding session to the Hermes gateway port (8642)."
  value       = module.hermes.bastion_port_forwarding_command
}

output "cloudflare_tunnel_token_secret_name" {
  description = "Configured OCI Vault secret name storing the Cloudflare Tunnel Token when Cloudflare Tunnel is enabled, or null when disabled."
  value       = module.hermes.cloudflare_tunnel_token_secret_name
}
