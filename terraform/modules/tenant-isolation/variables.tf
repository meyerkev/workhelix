# --- Identity --------------------------------------------------------------

variable "tenant_id" {
  # I could see 3 characters being an issue in the long-term maybe, but trivially fixed
  # 32 is a reasonable best guess at how many characters run into maximum name length limits
  # MyVeryVeryVeryVeryLongTenantName-MyOtherVeryLongGeneratedSuffixForAResource
  description = <<-EOT
    Stable, lowercase, DNS-safe identifier for this tenant. Used for:
      - The required `tenant` tag on every resource the module creates.
      - The `aws:ResourceTag/tenant` allow-condition in the IAM
        permissions boundary.
    Must match: 3-32 chars, [a-z][a-z0-9-]*[a-z0-9].
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}[a-z0-9]$", var.tenant_id))
    error_message = "tenant_id must be 3-32 chars, lowercase a-z / 0-9 / hyphen, starting with a letter and ending with a letter or digit."
  }
}

# In a real environment, this would have a different prefix, but "tenant" will do a placeholder for now
variable "name_prefix" {
  description = <<-EOT
    Optional resource name prefix. When null, the module uses
    "tenant-<tenant_id>" to preserve the default naming convention.
    Must be lowercase and DNS-safe because it is used in AWS resource names.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.name_prefix == null || can(regex("^[a-z][a-z0-9-]{1,61}[a-z0-9]$", var.name_prefix))
    error_message = "name_prefix must be null or 3-63 chars, lowercase a-z / 0-9 / hyphen, starting with a letter and ending with a letter or digit."
  }
}

# --- Network --------------------------------------------------------------

variable "vpc_cidr" {
  description = <<-EOT
    CIDR for this tenant's VPC. The caller is responsible for ensuring no
    overlap with other tenants' VPCs - this module has no global view of
    address allocations. Must be /20 or larger so the default subnet layout
    can carve public, private, and database subnets across up to 6 AZs.
    When `vpc_ipam_pool_id` is set, this value provides the requested VPC
    size, but the actual address range is previewed from that IPAM pool.
  EOT
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr)) && tonumber(split("/", var.vpc_cidr)[1]) <= 20
    error_message = "vpc_cidr must be a valid CIDR block of /20 or larger (e.g. 10.0.0.0/16, 10.0.0.0/20)."
  }
}

variable "availability_zone_count" {
  description = "Number of AZs to spread subnets across. Minimum 2 for HA and EKS; AWS regions have between 3 and 6 AZs."
  type        = number
  default     = 3

  validation {
    condition     = var.availability_zone_count >= 2 && var.availability_zone_count <= 6
    error_message = "availability_zone_count must be between 2 and 6."
  }
}

variable "availability_zones" {
  description = "Optional explicit AZ names to use. When null, the module uses the first availability_zone_count standard AZs in the selected region."
  type        = list(string)
  default     = null

  validation {
    condition     = var.availability_zones == null || (length(var.availability_zones) >= 2 && length(var.availability_zones) <= 6)
    error_message = "availability_zones must be null or contain between 2 and 6 AZ names."
  }
}

variable "default_subnet_bits" {
  description = <<-EOT
    Number of additional subnet bits to use when calculating default public,
    private, and database subnet CIDRs. When null, the module chooses the
    value that divides the generated subnet space into four quarters.
    Smaller values create larger subnets.
  EOT
  type        = number
  default     = null

  validation {
    condition     = var.default_subnet_bits == null || (var.default_subnet_bits >= 2 && var.default_subnet_bits == floor(var.default_subnet_bits))
    error_message = "default_subnet_bits must be null or an integer at least 2 so the generated subnet space can be split into public, private, database, and reserved quarters."
  }
}

variable "vpc_ipam_pool_id" {
  description = "Optional AWS VPC IPAM pool ID. When set, the module previews the next CIDR from this pool using the prefix length from vpc_cidr."
  type        = string
  default     = null
}

variable "public_subnet_cidrs" {
  description = "Optional explicit public subnet CIDRs, one per AZ. When null, the module calculates them from vpc_cidr."
  type        = list(string)
  default     = null

  validation {
    condition     = var.public_subnet_cidrs == null || alltrue([for cidr in var.public_subnet_cidrs : can(cidrnetmask(cidr)) && tonumber(split("/", cidr)[1]) <= 24])
    error_message = "public_subnet_cidrs must be null or a list of valid CIDR blocks that are /24 or larger."
  }
}

variable "private_subnet_cidrs" {
  description = "Optional explicit private subnet CIDRs, one per AZ. When null, the module calculates them from vpc_cidr."
  type        = list(string)
  default     = null

  validation {
    condition     = var.private_subnet_cidrs == null || alltrue([for cidr in var.private_subnet_cidrs : can(cidrnetmask(cidr)) && tonumber(split("/", cidr)[1]) <= 24])
    error_message = "private_subnet_cidrs must be null or a list of valid CIDR blocks that are /24 or larger."
  }
}

variable "database_subnet_cidrs" {
  description = "Optional explicit database subnet CIDRs, one per AZ. When null, the module calculates them from vpc_cidr."
  type        = list(string)
  default     = null

  validation {
    condition     = var.database_subnet_cidrs == null || alltrue([for cidr in var.database_subnet_cidrs : can(cidrnetmask(cidr)) && tonumber(split("/", cidr)[1]) <= 24])
    error_message = "database_subnet_cidrs must be null or a list of valid CIDR blocks that are /24 or larger."
  }
}

variable "enable_dns_hostnames" {
  description = "Whether to enable DNS hostnames in the tenant VPC."
  type        = bool
  default     = true
}

variable "enable_dns_support" {
  description = "Whether to enable DNS resolution support in the tenant VPC."
  type        = bool
  default     = true
}

variable "single_nat_gateway" {
  description = "Whether to use one shared NAT gateway when connectivity is egress_only. Set false for one NAT gateway per public subnet."
  type        = bool
  default     = true
}

variable "one_nat_gateway_per_az" {
  description = "Whether to create one NAT gateway per AZ when connectivity is egress_only. Usually set this true and single_nat_gateway false for production HA."
  type        = bool
  default     = false
}

variable "map_public_ip_on_launch" {
  description = "Whether instances launched in public subnets should receive public IPs by default."
  type        = bool
  default     = false
}

variable "vpc_endpoints" {
  description = <<-EOT
    VPC endpoints to create for tenant workloads. S3 is a gateway endpoint;
    the remaining services are interface endpoints with private DNS enabled.
  EOT

  # TODO: What services do we actually _use_ as a company on a regular basis?
  type = object({
    ecr_api        = optional(bool, true)
    ecr_dkr        = optional(bool, true)
    ec2messages    = optional(bool, true)
    secretsmanager = optional(bool, true)
    s3             = optional(bool, true)
    ssm            = optional(bool, true)
    ssmmessages    = optional(bool, true)
    sts            = optional(bool, true)
  })

  default = {}
}

variable "enable_vpc_flow_logs" {
  description = "Whether to enable VPC flow logs for the tenant VPC."
  type        = bool
  default     = true
}

variable "vpc_flow_log_destination_type" {
  description = "Destination type for VPC flow logs. Use cloud-watch-logs for an in-account log group or s3 for a centralized log archive."
  type        = string
  default     = "cloud-watch-logs"

  validation {
    condition     = contains(["cloud-watch-logs", "s3"], var.vpc_flow_log_destination_type)
    error_message = "vpc_flow_log_destination_type must be cloud-watch-logs or s3."
  }
}

variable "vpc_flow_log_destination_arn" {
  description = "Optional destination ARN for VPC flow logs. Required when vpc_flow_log_destination_type = s3."
  type        = string
  default     = null

  validation {
    condition     = var.vpc_flow_log_destination_type != "s3" || var.vpc_flow_log_destination_arn != null
    error_message = "vpc_flow_log_destination_arn must be set when vpc_flow_log_destination_type is s3."
  }
}

variable "vpc_flow_log_retention_in_days" {
  description = "Retention in days for the tenant flow-log CloudWatch log group when one is created by this module."
  type        = number
  default     = 30
}

variable "enable_network_acls" {
  description = "Whether to manage dedicated network ACLs for the public, private, and database subnets."
  type        = bool
  default     = true
}

variable "egress_prefix_list_ids" {
  description = "Optional AWS-managed or custom prefix list IDs allowed by the egress security group."
  type        = list(string)
  default     = []
}

# I debated this, but you did explicilty say "Make some security groups"
# So have some connectivity and also optional security groups.  
variable "connectivity" {
  description = <<-EOT
    Outbound connectivity mode for tenant workloads:
      - `isolated`    : no NAT, no internet access. Workloads can only
                        reach AWS services via the VPC endpoints this
                        module provisions by default.
      - `egress_only` : single NAT gateway provisioned; workloads attach
                        the egress security group to reach the internet.

    Wider modes (shared egress through Transit Gateway, peered
    tenant-to-tenant, etc.) are intentionally out of scope for this
    code sample - those would warrant a separate connectivity module
    that this one composes with.
  EOT
  type        = string
  default     = "egress_only"

  validation {
    condition     = contains(["isolated", "egress_only"], var.connectivity)
    error_message = "connectivity must be one of: isolated, egress_only."
  }
}

variable "egress_cidr_blocks" {
  description = "IPv4 destination CIDR blocks allowed by the optional outbound-internet security group."
  type        = list(string)
  default     = ["0.0.0.0/0"]

  validation {
    condition     = alltrue([for cidr in var.egress_cidr_blocks : can(cidrnetmask(cidr))])
    error_message = "egress_cidr_blocks must contain valid IPv4 CIDR blocks."
  }
}

variable "egress_ipv6_cidr_blocks" {
  description = "IPv6 destination CIDR blocks allowed by the optional outbound-internet security group."
  type        = list(string)
  default     = ["::/0"]

  validation {
    condition     = alltrue([for cidr in var.egress_ipv6_cidr_blocks : can(cidrhost(cidr, 0))])
    error_message = "egress_ipv6_cidr_blocks must contain valid IPv6 CIDR blocks."
  }
}

# --- Integration publishing ----------------------------------------------

# In retrospect, this is a standard enough naming scheme you could probably get away 
variable "publish_permissions_boundary_ssm_parameter" {
  description = "Whether to publish the tenant permissions boundary ARN to SSM Parameter Store for downstream Terraform/workload pipelines."
  type        = bool
  default     = false
}

variable "permissions_boundary_ssm_parameter_name" {
  description = "Optional SSM parameter name for the permissions boundary ARN. When null, defaults to /tenant-isolation/<tenant_id>/permissions-boundary-arn."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_ssm_parameter_name == null || can(regex("^/[A-Za-z0-9_.\\-/]+$", var.permissions_boundary_ssm_parameter_name))
    error_message = "permissions_boundary_ssm_parameter_name must be null or an absolute SSM parameter path beginning with '/'."
  }
}

# --- Tagging --------------------------------------------------------------

variable "additional_tags" {
  description = <<-EOT
    Additional tags merged onto every resource the module creates. The
    caller cannot set the module-owned keys (tenant, managed_by, module),
    because the IAM boundary is keyed off the `tenant` tag and overrides
    would silently break isolation.
  EOT
  type        = map(string)
  default     = {}

  validation {
    condition = length(setintersection(
      keys(var.additional_tags),
      ["tenant", "managed_by", "module"],
    )) == 0
    error_message = "additional_tags must not include module-owned keys: tenant, managed_by, or module."
  }
}
