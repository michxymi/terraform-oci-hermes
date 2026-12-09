# terraform-oci-hermes

Reusable HashiCorp Terraform module for provisioning Oracle Cloud Infrastructure (OCI) resources to run the Hermes agent.

See [ADR-0001](docs/adr/0001-reusable-terraform-module-architecture.md) for the reusable module architecture and repository boundary.

## Development

All repository tooling is pinned as standalone single binaries in `mise.toml` via [mise](https://mise.jdx.dev/).

### Setup

```bash
mise trust
mise install
lefthook install
```

### Verification

Run the unified verification suite (the same entrypoint executed by GitHub Actions CI):

```bash
mise run check
```

List all available tasks with:

```bash
mise tasks
```

### Commit Messages

This repository enforces [Conventional Commits](https://www.conventionalcommits.org/) via `cocogitto` (`cog`) in both the local `commit-msg` git hook and CI. Open scopes are allowed (for example, `feat: ...`, `fix: ...`, `docs: ...`, `chore(deps): ...`), and merge commits are ignored.

## Reference

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.9.0 |
| oci | >= 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | >= 6.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [oci_bastion_bastion.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/bastion_bastion) | resource |
| [oci_budget_alert_rule.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/budget_alert_rule) | resource |
| [oci_budget_budget.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/budget_budget) | resource |
| [oci_core_instance.hermes](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_instance) | resource |
| [oci_core_nat_gateway.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_nat_gateway) | resource |
| [oci_core_network_security_group.hermes](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group) | resource |
| [oci_core_network_security_group_security_rule.egress_additional](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_internet_dns_tcp](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_internet_dns_udp](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_internet_https](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_internet_ntp_udp](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_osn_https](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.ingress_bastion_hermes_gateway](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.ingress_bastion_ssh](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_route_table.private](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_route_table) | resource |
| [oci_core_security_list.private](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_security_list) | resource |
| [oci_core_service_gateway.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_service_gateway) | resource |
| [oci_core_subnet.private](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_subnet) | resource |
| [oci_core_vcn.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_vcn) | resource |
| [oci_core_volume.data](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_volume) | resource |
| [oci_core_volume_attachment.data](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_volume_attachment) | resource |
| [oci_core_volume_backup_policy.data](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_volume_backup_policy) | resource |
| [oci_core_volume_backup_policy_assignment.data](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_volume_backup_policy_assignment) | resource |
| [oci_identity_dynamic_group.hermes](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_dynamic_group) | resource |
| [oci_identity_policy.vault_secret_read](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_policy) | resource |
| [oci_kms_key.master](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/kms_key) | resource |
| [oci_kms_vault.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/kms_vault) | resource |
| [oci_logging_log.vcn_flow_logs](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/logging_log) | resource |
| [oci_logging_log_group.vcn_flow_logs](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/logging_log_group) | resource |
| [oci_core_images.oracle_linux_9](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/core_images) | data source |
| [oci_core_services.all_oci_services](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/core_services) | data source |
| [oci_core_subnet.existing](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/core_subnet) | data source |
| [oci_identity_availability_domains.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_availability_domains) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| additional\_egress\_rules | Optional list of additional NSG egress rules to allow from the Hermes Host beyond default HTTPS (443), DNS (53 TCP/UDP), NTP (123 UDP), and Oracle Services Network HTTPS (443). | ```list(object({ description = optional(string, "Additional egress rule") destination = string destination_type = optional(string, "CIDR_BLOCK") protocol = string stateless = optional(bool, false) min_port = optional(number) max_port = optional(number) }))``` | `[]` | no |
| availability\_domain | Optional OCI Availability Domain name for the Hermes Host and Data Volume. Defaults to the first available domain in the Target Compartment. | `string` | `null` | no |
| backup\_retention\_count | Number of weekly incremental backups retained by the custom Data Volume backup policy (1 to 4, defaulting to 2 for 14-day retention so even a split two-host deployment remains within OCI's tenancy-wide 5-backup Always Free cap). | `number` | `2` | no |
| bastion\_client\_cidr\_block\_allow\_list | List of IPv4 CIDR blocks permitted to initiate sessions with the managed OCI Bastion (for example, ["203.0.113.10/32"]). Required and non-empty with no wildcard default when creating a managed Bastion. | `list(string)` | `[]` | no |
| bastion\_max\_session\_ttl\_in\_seconds | Maximum session TTL in seconds for the managed OCI Bastion (1800 to 10800). | `number` | `10800` | no |
| boot\_volume\_size\_in\_gbs | Size in GB of the ephemeral Boot Volume for the Hermes Host (at least 50 GB; combined with data\_volume\_size\_in\_gbs must not exceed 200 GB). | `number` | `50` | no |
| budget\_alert\_email | Optional email address for a $1 monthly OCI Budget and actual-spend alert rule targeting the Target Compartment. Requires tenancy\_ocid when set. | `string` | `null` | no |
| compartment\_ocid | OCID of the Target Compartment that bounds all resources provisioned by the module. | `string` | n/a | yes |
| create\_dynamic\_group | Whether to provision an Instance Principal Dynamic Group matching the Hermes Host instance OCID in the tenancy root. Requires tenancy\_ocid when true; set to false when operating with compartment-only IAM permissions. | `bool` | `true` | no |
| data\_volume\_size\_in\_gbs | Size in GB of the persistent paravirtualized Data Volume for the Hermes Host (at least 50 GB; combined boot\_volume\_size\_in\_gbs + data\_volume\_size\_in\_gbs must not exceed 200 GB). | `number` | `50` | no |
| enable\_vcn\_flow\_logs | Opt-in flag to enable OCI VCN Flow Logs on the private subnet. Defaults to false to protect OCI's 10 GB monthly Always Free Logging allowance. | `bool` | `false` | no |
| existing\_bastion\_id | Optional OCID of an existing OCI Bastion to reuse instead of creating a managed Bastion. | `string` | `null` | no |
| existing\_dynamic\_group\_name | Optional name of an existing OCI Dynamic Group to grant least-privilege Vault read access when create\_dynamic\_group is false. If null while create\_dynamic\_group is false, IAM policy creation is also skipped. | `string` | `null` | no |
| existing\_subnet\_id | Optional OCID of an existing private subnet to reuse instead of creating a managed private subnet and empty security list. Requires existing\_vcn\_id. | `string` | `null` | no |
| existing\_vault\_id | Optional OCID of an existing OCI Vault to reuse instead of creating a managed Standard OCI Vault and software-protected master encryption key. Requires a non-empty vault\_secret\_names allowlist when set. | `string` | `null` | no |
| existing\_vcn\_id | Optional OCID of an existing VCN to reuse instead of creating a managed VCN, NAT Gateway, Service Gateway, and private route table. | `string` | `null` | no |
| freeform\_tags | Optional freeform tags applied to all taggable OCI resources provisioned by the module. | `map(string)` | `{}` | no |
| hermes\_image | Explicitly pinned ARM64-compatible Hermes Agent container image reference (with an explicit version tag or @sha256 digest; empty values, untagged references, and :latest tags are rejected). | `string` | n/a | yes |
| kms\_key\_id | Optional OCI Vault KMS key OCID for customer-managed encryption at rest on the Boot Volume and Data Volume. Defaults to null (Oracle-managed AES-256 encryption at $0). | `string` | `null` | no |
| memory\_in\_gbs | Memory in GB allocated to the Hermes Host (1 to 24 and at least equal to ocpus, defaulting to 12). | `number` | `12` | no |
| name\_prefix | Prefix applied to display names and DNS labels of resources provisioned by the module. | `string` | `"hermes"` | no |
| ocpus | Number of Ampere A1 Flex OCPUs allocated to the Hermes Host (1 to 4, defaulting to 2 for half of the PAYG Always Free allowance). | `number` | `2` | no |
| private\_subnet\_cidr\_block | IPv4 CIDR block for the managed private subnet hosting the Hermes Host. | `string` | `"10.0.1.0/24"` | no |
| ssh\_public\_key | Optional SSH public key installed in Hermes Host instance metadata. Defaults to null so administrative access relies exclusively on ephemeral OCI Bastion Managed SSH sessions. | `string` | `null` | no |
| tenancy\_ocid | Optional OCID of the OCI tenancy root. Required when create\_dynamic\_group is true (default) or when budget\_alert\_email is set. | `string` | `null` | no |
| vault\_secret\_names | Optional allowlist of Agent Secret names in OCI Vault that the Hermes Host may read. Required and non-empty whenever existing\_vault\_id is set so the Hermes Host cannot read unrelated secrets from a shared Vault. | `list(string)` | `[]` | no |
| vcn\_cidr\_block | IPv4 CIDR block for the managed VCN. | `string` | `"10.0.0.0/16"` | no |
| vcn\_flow\_logs\_retention\_duration | Retention duration in days for opt-in VCN Flow Logs (30 to 180 in 30-day increments). | `number` | `30` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| availability\_domain | OCI Availability Domain hosting the Hermes Host and Data Volume. |
| bastion\_id | OCID of the OCI Bastion targeting the private subnet. |
| bastion\_managed\_ssh\_command | Ready-to-run OCI CLI command to create an ephemeral OCI Bastion Managed SSH session to the Hermes Host. |
| bastion\_port\_forwarding\_command | Ready-to-run OCI CLI command to create an ephemeral OCI Bastion SSH port-forwarding session to the Hermes gateway port (8642). |
| budget\_alert\_rule\_id | OCID of the optional OCI Budget actual-spend alert rule, or null when disabled. |
| budget\_id | OCID of the optional $1 monthly OCI Budget targeting the Target Compartment, or null when disabled. |
| data\_volume\_backup\_policy\_id | OCID of the custom OCI Volume Backup Policy protecting the Data Volume. |
| data\_volume\_id | OCID of the persistent Data Volume attached to the Hermes Host. |
| dynamic\_group\_id | OCID of the managed Instance Principal Dynamic Group matching the Hermes Host, or null when Dynamic Group creation is disabled. |
| dynamic\_group\_name | Name of the Instance Principal Dynamic Group granted read-only Vault access, or null when Dynamic Group creation is disabled without an existing group name. |
| instance\_id | OCID of the Hermes Host compute instance. |
| instance\_private\_ip | Private IPv4 address of the Hermes Host inside the private subnet. |
| nat\_gateway\_id | OCID of the managed OCI NAT Gateway, or null when reusing an existing VCN. |
| network\_security\_group\_id | OCID of the Hermes Host Network Security Group (NSG). |
| private\_subnet\_cidr\_block | IPv4 CIDR block of the private subnet hosting the Hermes Host. |
| private\_subnet\_id | OCID of the private subnet hosting the Hermes Host. |
| route\_table\_id | OCID of the managed private route table, or null when reusing an existing VCN. |
| security\_list\_id | OCID of the empty managed private security list, or null when reusing an existing subnet. |
| service\_gateway\_id | OCID of the managed OCI Service Gateway, or null when reusing an existing VCN. |
| vault\_iam\_policy\_id | OCID of the least-privilege OCI IAM policy granting the Dynamic Group read-only access to Agent Secrets in the Vault, or null when no Dynamic Group is configured. |
| vault\_id | OCID of the OCI Vault storing Agent Secrets for the Hermes Host. |
| vault\_master\_key\_id | OCID of the managed software-protected AES-256 master encryption key in OCI Vault, or null when reusing an existing Vault. |
| vcn\_flow\_log\_group\_id | OCID of the OCI Logging Log Group for opt-in VCN Flow Logs, or null when disabled. |
| vcn\_flow\_log\_id | OCID of the OCI Logging VCN Flow Log, or null when disabled. |
| vcn\_id | OCID of the VCN hosting the Hermes Host. |
<!-- END_TF_DOCS -->
