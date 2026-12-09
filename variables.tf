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
  description = "Optional OCID of an existing private subnet to reuse instead of creating a managed private subnet and empty security list. Requires existing_vcn_id."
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
