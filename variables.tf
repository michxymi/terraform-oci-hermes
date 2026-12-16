variable "compartment_ocid" {
  description = "OCID of the Target Compartment that bounds all resources provisioned by the module."
  type        = string

  validation {
    condition     = trimspace(var.compartment_ocid) != ""
    error_message = "compartment_ocid must be a non-empty OCI compartment OCID."
  }
}

variable "name_prefix" {
  description = "Prefix applied to display names and DNS labels of resources provisioned by the module."
  type        = string
  default     = "hermes"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,20}$", var.name_prefix))
    error_message = "name_prefix must start with a lowercase letter, contain only lowercase letters, digits, or hyphens, and be at most 21 characters."
  }
}

variable "freeform_tags" {
  description = "Optional freeform tags applied to all taggable OCI resources provisioned by the module."
  type        = map(string)
  default     = {}
}

variable "vcn_cidr_block" {
  description = "IPv4 CIDR block for the managed VCN."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.vcn_cidr_block, 0)) && !strcontains(var.vcn_cidr_block, ":")
    error_message = "vcn_cidr_block must be a valid IPv4 CIDR block (for example, 10.0.0.0/16)."
  }
}

variable "private_subnet_cidr_block" {
  description = "IPv4 CIDR block for the managed private subnet hosting the Hermes Host."
  type        = string
  default     = "10.0.1.0/24"

  validation {
    condition     = can(cidrhost(var.private_subnet_cidr_block, 0)) && !strcontains(var.private_subnet_cidr_block, ":")
    error_message = "private_subnet_cidr_block must be a valid IPv4 CIDR block (for example, 10.0.1.0/24)."
  }
}

variable "additional_egress_rules" {
  description = "Optional list of additional NSG egress rules to allow from the Hermes Host beyond default HTTPS (443), DNS (53 TCP/UDP), NTP (123 UDP), and Oracle Services Network HTTPS (443)."
  type = list(object({
    description      = optional(string, "Additional egress rule")
    destination      = string
    destination_type = optional(string, "CIDR_BLOCK")
    protocol         = string
    stateless        = optional(bool, false)
    min_port         = optional(number)
    max_port         = optional(number)
  }))
  default = []

  validation {
    condition = alltrue([
      for rule in var.additional_egress_rules : contains(["6", "17", "1", "all"], rule.protocol)
    ])
    error_message = "Each additional_egress_rules entry must use protocol \"6\" (TCP), \"17\" (UDP), \"1\" (ICMP), or \"all\"."
  }

  validation {
    condition = alltrue([
      for rule in var.additional_egress_rules : contains(["CIDR_BLOCK", "SERVICE_CIDR_BLOCK", "NETWORK_SECURITY_GROUP"], rule.destination_type)
    ])
    error_message = "Each additional_egress_rules entry must use destination_type \"CIDR_BLOCK\", \"SERVICE_CIDR_BLOCK\", or \"NETWORK_SECURITY_GROUP\"."
  }

  validation {
    condition = alltrue([
      for rule in var.additional_egress_rules : (
        rule.destination_type == "CIDR_BLOCK"
        ? can(cidrhost(rule.destination, 0))
        : trimspace(rule.destination) != ""
      )
    ])
    error_message = "Each additional_egress_rules entry must specify a valid CIDR block for CIDR_BLOCK destinations, or a non-empty target otherwise."
  }

  validation {
    condition = alltrue([
      for rule in var.additional_egress_rules : (
        (rule.min_port == null && rule.max_port == null) ||
        (
          rule.min_port != null &&
          rule.max_port != null &&
          contains(["6", "17"], rule.protocol) &&
          floor(rule.min_port) == rule.min_port &&
          floor(rule.max_port) == rule.max_port &&
          rule.min_port >= 1 &&
          rule.max_port <= 65535 &&
          rule.min_port <= rule.max_port
        )
      )
    ])
    error_message = "When specifying ports on an additional_egress_rules entry, both min_port and max_port must be integers in 1..65535 with min_port <= max_port and protocol \"6\" (TCP) or \"17\" (UDP)."
  }
}

variable "bastion_client_cidr_block_allow_list" {
  description = "List of IPv4 CIDR blocks permitted to initiate sessions with the managed OCI Bastion (for example, [\"203.0.113.10/32\"]). Required and non-empty with no wildcard default when creating a managed Bastion."
  type        = list(string)
  default     = []

  validation {
    condition     = var.existing_bastion_id != null || length(var.bastion_client_cidr_block_allow_list) > 0
    error_message = "bastion_client_cidr_block_allow_list must contain at least one CIDR block when existing_bastion_id is not set."
  }

  validation {
    condition     = alltrue([for cidr in var.bastion_client_cidr_block_allow_list : can(cidrhost(cidr, 0)) && !strcontains(cidr, ":")])
    error_message = "Every entry in bastion_client_cidr_block_allow_list must be a valid IPv4 CIDR block."
  }
}

variable "bastion_max_session_ttl_in_seconds" {
  description = "Maximum session TTL in seconds for the managed OCI Bastion (1800 to 10800)."
  type        = number
  default     = 10800

  validation {
    condition     = floor(var.bastion_max_session_ttl_in_seconds) == var.bastion_max_session_ttl_in_seconds && var.bastion_max_session_ttl_in_seconds >= 1800 && var.bastion_max_session_ttl_in_seconds <= 10800
    error_message = "bastion_max_session_ttl_in_seconds must be an integer between 1800 and 10800."
  }
}

variable "existing_vcn_id" {
  description = "Optional OCID of an existing VCN to reuse instead of creating a managed VCN, NAT Gateway, Service Gateway, and private route table."
  type        = string
  default     = null

  validation {
    condition     = var.existing_vcn_id == null || trimspace(var.existing_vcn_id) != ""
    error_message = "existing_vcn_id must be null or a non-empty OCI VCN OCID."
  }
}

variable "existing_subnet_id" {
  description = "Optional OCID of an existing private subnet to reuse instead of creating a managed private subnet and custom security list. Requires existing_vcn_id."
  type        = string
  default     = null

  validation {
    condition     = var.existing_subnet_id == null || trimspace(var.existing_subnet_id) != ""
    error_message = "existing_subnet_id must be null or a non-empty OCI subnet OCID."
  }

  validation {
    condition     = var.existing_subnet_id == null || var.existing_vcn_id != null
    error_message = "existing_vcn_id must be provided when existing_subnet_id is set."
  }
}

variable "existing_bastion_id" {
  description = "Optional OCID of an existing OCI Bastion to reuse instead of creating a managed Bastion."
  type        = string
  default     = null

  validation {
    condition     = var.existing_bastion_id == null || trimspace(var.existing_bastion_id) != ""
    error_message = "existing_bastion_id must be null or a non-empty OCI Bastion OCID."
  }
}

variable "enable_vcn_flow_logs" {
  description = "Opt-in flag to enable OCI VCN Flow Logs on the private subnet. Defaults to false to protect OCI's 10 GB monthly Always Free Logging allowance."
  type        = bool
  default     = false
}

variable "vcn_flow_logs_retention_duration" {
  description = "Retention duration in days for opt-in VCN Flow Logs (30 to 180 in 30-day increments)."
  type        = number
  default     = 30

  validation {
    condition     = contains([30, 60, 90, 120, 150, 180], var.vcn_flow_logs_retention_duration)
    error_message = "vcn_flow_logs_retention_duration must be one of 30, 60, 90, 120, 150, or 180 days."
  }
}

variable "availability_domain" {
  description = "Optional OCI Availability Domain name for the Hermes Host and Data Volume. Defaults to the first available domain in the Target Compartment."
  type        = string
  default     = null

  validation {
    condition     = var.availability_domain == null || trimspace(var.availability_domain) != ""
    error_message = "availability_domain must be null or a non-empty OCI Availability Domain name."
  }
}

variable "host_image_id" {
  description = "Optional OCI compute image OCID (ocid1.image....) pinning the Oracle Linux 9 ARM64 host OS image for the Hermes Host (separate from hermes_image, which pins the Hermes Agent container image). Defaults to null, which resolves the latest available standard Oracle Linux 9 ARM64 platform image on initial creation or intentional replacement while ignoring subsequent upstream image releases."
  type        = string
  default     = null

  validation {
    condition = (
      var.host_image_id == null || (
        trimspace(var.host_image_id) == var.host_image_id &&
        can(regex("^ocid1\\.image\\.[^\\s]+$", var.host_image_id))
      )
    )
    error_message = "host_image_id must be null or a trimmed OCI compute image OCID starting with ocid1.image. (for the Hermes Agent container image, use hermes_image instead)."
  }
}

variable "ocpus" {
  description = "Number of Ampere A1 Flex OCPUs allocated to the Hermes Host (1 to 4, defaulting to 2). PAYG tenancies receive 3,000 free OCPU-hours/month (4 OCPUs; Billing Catalog SKU B93297), whereas Oracle's Always Free documentation states 1,500 OCPU-hours/month (2 OCPUs) for non-PAYG Always Free accounts; the default of 2 stays within both."
  type        = number
  default     = 2

  validation {
    condition     = floor(var.ocpus) == var.ocpus && var.ocpus >= 1 && var.ocpus <= 4
    error_message = "ocpus must be an integer between 1 and 4 to remain within OCI's PAYG Always Free Ampere A1 allowance."
  }
}

variable "memory_in_gbs" {
  description = "Memory in GB allocated to the Hermes Host (1 to 24 and at least equal to ocpus, defaulting to 12). PAYG tenancies receive 18,000 free GB-hours/month (24 GB; Billing Catalog SKU B93298), whereas Oracle's Always Free documentation states 9,000 GB-hours/month (12 GB) for non-PAYG Always Free accounts; the default of 12 stays within both."
  type        = number
  default     = 12

  validation {
    condition     = floor(var.memory_in_gbs) == var.memory_in_gbs && var.memory_in_gbs >= 1 && var.memory_in_gbs <= 24
    error_message = "memory_in_gbs must be an integer between 1 and 24 to remain within OCI's PAYG Always Free Ampere A1 allowance."
  }

  validation {
    condition     = var.memory_in_gbs >= var.ocpus
    error_message = "memory_in_gbs must be at least equal to ocpus (OCI VM.Standard.A1.Flex requires at least 1 GB RAM per OCPU)."
  }
}

variable "boot_volume_size_in_gbs" {
  description = "Size in GB of the ephemeral Boot Volume for the Hermes Host (at least 50 GB; combined with data_volume_size_in_gbs must not exceed 200 GB)."
  type        = number
  default     = 50

  validation {
    condition     = floor(var.boot_volume_size_in_gbs) == var.boot_volume_size_in_gbs && var.boot_volume_size_in_gbs >= 50
    error_message = "boot_volume_size_in_gbs must be an integer of at least 50 GB."
  }
}

variable "data_volume_size_in_gbs" {
  description = "Size in GB of the persistent paravirtualized Data Volume for the Hermes Host (at least 50 GB; combined boot_volume_size_in_gbs + data_volume_size_in_gbs must not exceed 200 GB)."
  type        = number
  default     = 50

  validation {
    condition     = floor(var.data_volume_size_in_gbs) == var.data_volume_size_in_gbs && var.data_volume_size_in_gbs >= 50
    error_message = "data_volume_size_in_gbs must be an integer of at least 50 GB."
  }

  validation {
    condition     = var.boot_volume_size_in_gbs + var.data_volume_size_in_gbs <= 200
    error_message = "Combined boot_volume_size_in_gbs + data_volume_size_in_gbs must not exceed 200 GB to remain within OCI's Always Free Block Volume allowance."
  }
}

variable "backup_retention_count" {
  description = "Number of weekly incremental backups retained by the custom Data Volume backup policy (1 to 4, defaulting to 2 for 14-day retention so even a split two-host deployment remains within OCI's tenancy-wide 5-backup Always Free cap)."
  type        = number
  default     = 2

  validation {
    condition     = floor(var.backup_retention_count) == var.backup_retention_count && var.backup_retention_count >= 1 && var.backup_retention_count <= 4
    error_message = "backup_retention_count must be an integer between 1 and 4 to remain within OCI's tenancy-wide 5-backup Always Free cap."
  }
}

variable "ssh_public_key" {
  description = "Optional SSH public key installed in Hermes Host instance metadata. Defaults to null so administrative access relies exclusively on ephemeral OCI Bastion Managed SSH sessions."
  type        = string
  default     = null

  validation {
    condition     = var.ssh_public_key == null || trimspace(var.ssh_public_key) != ""
    error_message = "ssh_public_key must be null or a non-empty SSH public key string."
  }
}

variable "kms_key_id" {
  description = "Optional OCI Vault KMS key OCID for customer-managed encryption at rest on the Boot Volume and Data Volume. Defaults to null (Oracle-managed AES-256 encryption at $0)."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_id == null || trimspace(var.kms_key_id) != ""
    error_message = "kms_key_id must be null or a non-empty OCI KMS key OCID."
  }
}

variable "tenancy_ocid" {
  description = "Optional OCID of the OCI tenancy root. Required when create_dynamic_group is true (default) or when budget_alert_email is set."
  type        = string
  default     = null

  validation {
    condition     = var.tenancy_ocid == null || trimspace(var.tenancy_ocid) != ""
    error_message = "tenancy_ocid must be null or a non-empty OCI tenancy OCID."
  }
}

variable "budget_alert_email" {
  description = "Optional email address for a $1 monthly OCI Budget with both actual-spend and forecast-spend alert rules targeting the Target Compartment. Strongly recommended on PAYG accounts; requires tenancy_ocid when set."
  type        = string
  default     = null

  validation {
    condition     = var.budget_alert_email == null || can(regex("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$", var.budget_alert_email))
    error_message = "budget_alert_email must be null or a valid email address."
  }

  validation {
    condition     = var.budget_alert_email == null || var.tenancy_ocid != null
    error_message = "tenancy_ocid must be provided when budget_alert_email is set because OCI Budgets are created in the tenancy root compartment."
  }
}

variable "existing_vault_id" {
  description = "Optional OCID of an existing OCI Vault to reuse instead of creating a managed Standard OCI Vault and software-protected master encryption key. Requires a non-empty vault_secret_names allowlist when set."
  type        = string
  default     = null

  validation {
    condition     = var.existing_vault_id == null || trimspace(var.existing_vault_id) != ""
    error_message = "existing_vault_id must be null or a non-empty OCI Vault OCID."
  }
}

variable "vault_secret_names" {
  description = "Optional allowlist of Agent Secret names in OCI Vault that the Hermes Host may read. Each name must be a valid POSIX environment variable identifier (letters, digits, and underscores, starting with a letter or underscore) because it is exported directly into the Hermes container environment. Required and non-empty whenever existing_vault_id is set so the Hermes Host cannot read unrelated secrets from a shared Vault."
  type        = list(string)
  default     = []

  validation {
    condition     = var.existing_vault_id == null || length(var.vault_secret_names) > 0
    error_message = "vault_secret_names must contain at least one secret name when existing_vault_id is set so the Hermes Host cannot read unrelated secrets from a shared Vault."
  }

  validation {
    condition = alltrue([
      for name in var.vault_secret_names : (
        trimspace(name) != "" &&
        trimspace(name) == name &&
        can(regex("^[A-Za-z_][A-Za-z0-9_]*$", name))
      )
    ])
    error_message = "Every entry in vault_secret_names must be a valid POSIX environment variable name (matching ^[A-Za-z_][A-Za-z0-9_]*$, for example OPENAI_API_KEY)."
  }

  validation {
    condition     = length(distinct(var.vault_secret_names)) <= (var.enable_cloudflare_tunnel ? 48 : 49)
    error_message = "vault_secret_names must contain at most 48 distinct secret names when Cloudflare Tunnel is enabled (49 when disabled) to remain within OCI's 50-statement IAM policy limit."
  }
}

variable "create_dynamic_group" {
  description = "Whether to provision an Instance Principal Dynamic Group matching the Hermes Host instance OCID in the tenancy root. Requires tenancy_ocid when true; set to false when operating with compartment-only IAM permissions."
  type        = bool
  default     = true

  validation {
    condition     = !var.create_dynamic_group || var.tenancy_ocid != null
    error_message = "tenancy_ocid must be provided when create_dynamic_group is true because OCI Dynamic Groups are created in the tenancy root compartment."
  }
}

variable "existing_dynamic_group_name" {
  description = "Optional name of an existing OCI Dynamic Group to grant least-privilege Vault read access when create_dynamic_group is false. If null while create_dynamic_group is false, IAM policy creation is also skipped."
  type        = string
  default     = null

  validation {
    condition     = var.existing_dynamic_group_name == null || trimspace(var.existing_dynamic_group_name) != ""
    error_message = "existing_dynamic_group_name must be null or a non-empty OCI Dynamic Group name."
  }

  validation {
    condition     = var.existing_dynamic_group_name == null || !var.create_dynamic_group
    error_message = "existing_dynamic_group_name can only be set when create_dynamic_group is false."
  }
}

variable "hermes_image" {
  description = "Explicitly pinned ARM64-compatible Hermes Agent container image reference (with an explicit version tag or @sha256 digest; empty values, untagged references, and :latest tags are rejected). Separate from host_image_id, which pins the Oracle Linux 9 host OS image."
  type        = string

  validation {
    condition = (
      trimspace(var.hermes_image) != "" &&
      can(regex("^([a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?(:[0-9]+)?/)?[a-z0-9]+([._-][a-z0-9]+)*(/[a-z0-9]+([._-][a-z0-9]+)*)*(:[A-Za-z0-9_][A-Za-z0-9._-]{0,127}(@sha256:[a-f0-9]{64})?|@sha256:[a-f0-9]{64})$", var.hermes_image))
    )
    error_message = "hermes_image must be a non-empty container image reference pinned with an explicit tag or @sha256 digest (for example, docker.io/nousresearch/hermes-agent:v1.0.0)."
  }

  validation {
    condition     = !can(regex("(?i):latest(@sha256:[a-f0-9]{64})?$", var.hermes_image))
    error_message = "hermes_image must not use the mutable :latest tag; pin an explicit version tag or @sha256 digest."
  }
}

variable "enable_cloudflare_tunnel" {
  description = "Opt-in flag to enable Cloudflare Tunnel support for the Hermes Webapp (loopback-only port 9120 publishing and least-privilege Cloudflare edge port 7844 egress). Defaults to false so existing deployments remain byte-for-byte unchanged."
  type        = bool
  default     = false
}

# Consumed by the opt-in cloudflared Quadlet bootstrap; validated here before that runtime is rendered.
# tflint-ignore: terraform_unused_declarations
variable "cloudflared_image" {
  description = "Optional explicitly pinned ARM64-compatible cloudflared container image reference (with an explicit version tag or @sha256 digest; empty values, untagged references, and :latest tags are rejected). Required when enable_cloudflare_tunnel is true."
  type        = string
  default     = null

  validation {
    condition = (
      var.cloudflared_image == null || (
        trimspace(var.cloudflared_image) != "" &&
        can(regex("^([a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?(:[0-9]+)?/)?[a-z0-9]+([._-][a-z0-9]+)*(/[a-z0-9]+([._-][a-z0-9]+)*)*(:[A-Za-z0-9_][A-Za-z0-9._-]{0,127}(@sha256:[a-f0-9]{64})?|@sha256:[a-f0-9]{64})$", var.cloudflared_image))
      )
    )
    error_message = "cloudflared_image must be null or a non-empty container image reference pinned with an explicit tag or @sha256 digest (for example, docker.io/cloudflare/cloudflared:2025.1.0)."
  }

  validation {
    condition     = var.cloudflared_image == null || !can(regex("(?i):latest(@sha256:[a-f0-9]{64})?$", var.cloudflared_image))
    error_message = "cloudflared_image must not use the mutable :latest tag; pin an explicit version tag or @sha256 digest."
  }

  validation {
    condition     = !var.enable_cloudflare_tunnel || var.cloudflared_image != null
    error_message = "cloudflared_image must be provided when enable_cloudflare_tunnel is true."
  }
}

variable "cloudflare_tunnel_token_secret_name" {
  description = "Name of the out-of-band OCI Vault secret storing the Cloudflare Tunnel Token. Must be a trimmed POSIX environment variable identifier (letters, digits, and underscores, starting with a letter or underscore) and must not appear in vault_secret_names when enable_cloudflare_tunnel is true."
  type        = string
  default     = "CLOUDFLARE_TUNNEL_TOKEN"

  validation {
    condition = (
      trimspace(var.cloudflare_tunnel_token_secret_name) != "" &&
      trimspace(var.cloudflare_tunnel_token_secret_name) == var.cloudflare_tunnel_token_secret_name &&
      can(regex("^[A-Za-z_][A-Za-z0-9_]*$", var.cloudflare_tunnel_token_secret_name))
    )
    error_message = "cloudflare_tunnel_token_secret_name must be a valid POSIX environment variable name (matching ^[A-Za-z_][A-Za-z0-9_]*$, for example CLOUDFLARE_TUNNEL_TOKEN)."
  }

  validation {
    condition     = !var.enable_cloudflare_tunnel || !contains(var.vault_secret_names, var.cloudflare_tunnel_token_secret_name)
    error_message = "cloudflare_tunnel_token_secret_name must not appear in vault_secret_names when enable_cloudflare_tunnel is true so the Tunnel Token stays isolated from the Hermes container environment."
  }
}

variable "cloudflare_tunnel_edge_cidr_blocks" {
  description = "Optional list of IPv4 CIDR blocks for Cloudflare's Anycast tunnel edge endpoints. Used for least-privilege NSG TCP/UDP port 7844 egress to Cloudflare when enable_cloudflare_tunnel is true; must be non-empty and valid IPv4 CIDRs when enabled."
  type        = list(string)
  default     = ["198.41.192.0/24", "198.41.200.0/24"]

  validation {
    condition = !var.enable_cloudflare_tunnel || (
      length(var.cloudflare_tunnel_edge_cidr_blocks) > 0 &&
      alltrue([
        for cidr in var.cloudflare_tunnel_edge_cidr_blocks : (
          trimspace(cidr) != "" &&
          trimspace(cidr) == cidr &&
          can(cidrhost(cidr, 0)) &&
          !strcontains(cidr, ":")
        )
      ])
    )
    error_message = "cloudflare_tunnel_edge_cidr_blocks must contain at least one valid IPv4 CIDR block (for example, 198.41.192.0/24) when enable_cloudflare_tunnel is true."
  }
}

variable "container_pids_limit" {
  description = "Maximum number of processes and threads (cgroups v2 PIDs limit) permitted inside the Hermes container on the Hermes Host (integer between 256 and 8192, defaulting to 1024; unlimited / -1 is rejected to preserve bounded-PIDs hardening)."
  type        = number
  default     = 1024

  validation {
    condition     = floor(var.container_pids_limit) == var.container_pids_limit && var.container_pids_limit >= 256 && var.container_pids_limit <= 8192
    error_message = "container_pids_limit must be an integer between 256 and 8192 (unlimited / -1 is not permitted)."
  }
}
