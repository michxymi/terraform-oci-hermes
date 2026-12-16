variable "region" {
  description = "Optional OCI region identifier (for example, \"us-phoenix-1\"). When null, the OCI provider resolves the region from ~/.oci/config or environment variables."
  type        = string
  default     = null

  validation {
    condition     = var.region == null || trimspace(var.region) != ""
    error_message = "region must be null or a non-empty OCI region identifier (for example, \"us-phoenix-1\")."
  }
}

variable "compartment_ocid" {
  description = "OCID of the Target Compartment that bounds all resources provisioned for the Hermes deployment."
  type        = string
}

variable "tenancy_ocid" {
  description = "OCID of the OCI tenancy root used for the Instance Principal Dynamic Group and optional $1 monthly OCI Budget."
  type        = string
}

variable "name_prefix" {
  description = "Prefix applied to display names and DNS labels of provisioned OCI resources."
  type        = string
  default     = "hermes"
}

variable "hermes_image" {
  description = "Explicitly pinned ARM64-compatible Hermes Agent container image reference (explicit version tag or @sha256 digest)."
  type        = string
}

variable "bastion_client_cidr_block_allow_list" {
  description = "List of IPv4 CIDR blocks permitted to initiate ephemeral OCI Bastion sessions (for example, [\"203.0.113.10/32\"])."
  type        = list(string)
}

variable "availability_domain" {
  description = "Optional OCI Availability Domain name for the Hermes Host and Data Volume. Defaults to the first available domain in the Target Compartment."
  type        = string
  default     = null
}

variable "ocpus" {
  description = "Number of Ampere A1 Flex OCPUs for the Hermes Host (1 to 4; defaults to 2). PAYG tenancies receive 3,000 free OCPU-hours/month (4 OCPUs), whereas Oracle's Always Free documentation states 1,500 OCPU-hours/month (2 OCPUs) for non-PAYG Always Free accounts."
  type        = number
  default     = 2
}

variable "memory_in_gbs" {
  description = "Memory in GB for the Hermes Host (1 to 24 and at least equal to ocpus; defaults to 12). PAYG tenancies receive 18,000 free GB-hours/month (24 GB), whereas Oracle's Always Free documentation states 9,000 GB-hours/month (12 GB) for non-PAYG Always Free accounts."
  type        = number
  default     = 12
}

variable "boot_volume_size_in_gbs" {
  description = "Size in GB of the ephemeral Boot Volume for the Hermes Host (minimum 50 GB; combined with data_volume_size_in_gbs must not exceed 200 GB)."
  type        = number
  default     = 50
}

variable "data_volume_size_in_gbs" {
  description = "Size in GB of the persistent paravirtualized Data Volume for the Hermes Host (minimum 50 GB; combined boot + data must not exceed 200 GB)."
  type        = number
  default     = 50
}

variable "backup_retention_count" {
  description = "Number of weekly incremental backups retained for the Data Volume (1 to 4; defaults to 2 so a split two-host deployment remains within OCI's 5-backup Always Free cap)."
  type        = number
  default     = 2
}

variable "budget_alert_email" {
  description = "Optional email address for a $1 monthly OCI Budget with both actual-spend and forecast-spend alert rules targeting the Target Compartment (strongly recommended on PAYG accounts)."
  type        = string
  default     = null
}

variable "enable_vcn_flow_logs" {
  description = "Opt-in flag to enable OCI VCN Flow Logs on the private subnet (defaults to false to preserve OCI's 10 GB monthly Always Free Logging allowance)."
  type        = bool
  default     = false
}

variable "enable_cloudflare_tunnel" {
  description = "Opt-in flag to enable Cloudflare Tunnel support for the Hermes Webapp (loopback-only port 9120 publishing, dedicated rootless cloudflared runtime, and least-privilege Cloudflare edge port 7844 egress). Defaults to false."
  type        = bool
  default     = false
}

variable "cloudflared_image" {
  description = "Optional explicitly pinned ARM64-compatible cloudflared container image reference (explicit version tag or @sha256 digest; :latest is rejected). Required when enable_cloudflare_tunnel is true."
  type        = string
  default     = null
}

variable "cloudflare_tunnel_token_secret_name" {
  description = "Name of the out-of-band OCI Vault secret storing the Cloudflare Tunnel Token. Must be a valid POSIX environment variable identifier and distinct from Agent Secret names."
  type        = string
  default     = "CLOUDFLARE_TUNNEL_TOKEN"
}

variable "cloudflare_tunnel_edge_cidr_blocks" {
  description = "Optional list of IPv4 CIDR blocks for Cloudflare's Anycast tunnel edge endpoints used for least-privilege NSG TCP/UDP port 7844 egress when enable_cloudflare_tunnel is true."
  type        = list(string)
  default     = ["198.41.192.0/24", "198.41.200.0/24"]
}

variable "freeform_tags" {
  description = "Optional freeform tags applied to all taggable OCI resources provisioned by the module."
  type        = map(string)
  default     = {}
}
