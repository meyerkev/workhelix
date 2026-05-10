# Core tenant isolation resources: naming/tag locals, AZ discovery, network,
# security groups, and IAM permissions boundary.

data "aws_availability_zones" "available" {
  state = "available"

  # Skip opt-in zones (Local Zones, Wavelength). They have unusual latency
  # and pricing characteristics; tenant workloads should land in standard
  # AZs by default and opt into Local Zones via a separate workflow.
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_vpc_ipam_preview_next_cidr" "tenant" {
  count = var.vpc_ipam_pool_id == null ? 0 : 1

  ipam_pool_id   = var.vpc_ipam_pool_id
  netmask_length = local.vpc_cidr_prefix_length
}

locals {
  name_prefix = coalesce(var.name_prefix, "tenant-${var.tenant_id}")

  vpc_cidr_prefix_length = tonumber(split("/", var.vpc_cidr)[1])

  resolved_vpc_cidr = var.vpc_ipam_pool_id == null ? var.vpc_cidr : data.aws_vpc_ipam_preview_next_cidr.tenant[0].cidr

  permissions_boundary_ssm_parameter_name = coalesce(
    var.permissions_boundary_ssm_parameter_name,
    "/tenant-isolation/${var.tenant_id}/permissions-boundary-arn",
  )

  default_availability_zones = slice(
    data.aws_availability_zones.available.names,
    0,
    var.availability_zone_count,
  )

  availability_zones = coalesce(var.availability_zones, local.default_availability_zones)

  default_subnet_bits = coalesce(var.default_subnet_bits, 4)

  generated_subnet_prefix_length = tonumber(split("/", local.resolved_vpc_cidr)[1]) + local.default_subnet_bits

  # By default we use 3 AZs and carve the generated subnet space into four
  # equal quarters: public, private, database, and a fourth quarter reserved
  # for future subnet tiers or other expansion.
  default_subnets_per_tier = pow(2, local.default_subnet_bits) / 4

  public_subnet_cidrs = coalesce(
    var.public_subnet_cidrs,
    [for i, _ in local.availability_zones : cidrsubnet(local.resolved_vpc_cidr, local.default_subnet_bits, i)],
  )

  private_subnet_cidrs = coalesce(
    var.private_subnet_cidrs,
    [for i, _ in local.availability_zones : cidrsubnet(local.resolved_vpc_cidr, local.default_subnet_bits, i + local.default_subnets_per_tier)],
  )

  database_subnet_cidrs = coalesce(
    var.database_subnet_cidrs,
    [for i, _ in local.availability_zones : cidrsubnet(local.resolved_vpc_cidr, local.default_subnet_bits, i + (local.default_subnets_per_tier * 2))],
  )

  vpc_endpoint_service_names = {
    ecr_api        = "com.amazonaws.${data.aws_region.current.region}.ecr.api"
    ecr_dkr        = "com.amazonaws.${data.aws_region.current.region}.ecr.dkr"
    ec2messages    = "com.amazonaws.${data.aws_region.current.region}.ec2messages"
    secretsmanager = "com.amazonaws.${data.aws_region.current.region}.secretsmanager"
    s3             = "com.amazonaws.${data.aws_region.current.region}.s3"
    ssm            = "com.amazonaws.${data.aws_region.current.region}.ssm"
    ssmmessages    = "com.amazonaws.${data.aws_region.current.region}.ssmmessages"
    sts            = "com.amazonaws.${data.aws_region.current.region}.sts"
  }

  vpc_interface_endpoint_service_names = {
    for key, service_name in local.vpc_endpoint_service_names : key => service_name
    if key != "s3"
  }

  enabled_vpc_gateway_endpoint_service_names = {
    for key, service_name in { s3 = local.vpc_endpoint_service_names.s3 } : key => service_name
    if var.vpc_endpoints.s3
  }

  enabled_vpc_interface_endpoint_service_names = {
    for key, service_name in local.vpc_interface_endpoint_service_names : key => service_name
    if var.vpc_endpoints[key]
  }

  all_subnet_cidrs = concat(
    local.public_subnet_cidrs,
    local.private_subnet_cidrs,
    local.database_subnet_cidrs,
  )

  required_tags = {
    tenant     = var.tenant_id
    managed_by = "terraform"
    module     = "tenant-isolation"
  }

  tags = merge(var.additional_tags, local.required_tags)

  flow_log_destination_arn = var.vpc_flow_log_destination_arn == null ? "" : var.vpc_flow_log_destination_arn

  create_flow_log_cloudwatch_log_group = var.enable_vpc_flow_logs && var.vpc_flow_log_destination_type == "cloud-watch-logs" && var.vpc_flow_log_destination_arn == null

  flow_log_destination_type = var.enable_vpc_flow_logs ? var.vpc_flow_log_destination_type : "cloud-watch-logs"

  create_network_acls = var.enable_network_acls

  public_inbound_acl_rules = [
    {
      rule_number = 100
      rule_action = "allow"
      from_port   = 80
      to_port     = 80
      protocol    = "tcp"
      cidr_block  = "0.0.0.0/0"
    },
    {
      rule_number = 110
      rule_action = "allow"
      from_port   = 443
      to_port     = 443
      protocol    = "tcp"
      cidr_block  = "0.0.0.0/0"
    },
    {
      rule_number = 120
      rule_action = "allow"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_block  = local.resolved_vpc_cidr
    },
  ]

  public_outbound_acl_rules = [
    {
      rule_number = 100
      rule_action = "allow"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_block  = "0.0.0.0/0"
    },
  ]

  private_inbound_acl_rules = [
    {
      rule_number = 100
      rule_action = "allow"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_block  = local.resolved_vpc_cidr
    },
    {
      rule_number = 110
      rule_action = "allow"
      from_port   = 1024
      to_port     = 65535
      protocol    = "tcp"
      cidr_block  = "0.0.0.0/0"
    },
  ]

  private_outbound_acl_rules = [
    {
      rule_number = 100
      rule_action = "allow"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_block  = "0.0.0.0/0"
    },
  ]

  database_inbound_acl_rules = [
    {
      rule_number = 100
      rule_action = "allow"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_block  = local.resolved_vpc_cidr
    },
  ]

  database_outbound_acl_rules = [
    {
      rule_number = 100
      rule_action = "allow"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_block  = local.resolved_vpc_cidr
    },
  ]
}

# From experience, never ever make a subnet smaller than /24 and honestly I might push that up to /22.  
# Obviously, this could be overridden in context, but by default I've been burned by /24s too many times.  
resource "terraform_data" "subnet_size_guardrail" {
  input = local.all_subnet_cidrs

  lifecycle {
    precondition {
      condition     = local.generated_subnet_prefix_length <= 24
      error_message = "Generated subnets must be /24 or larger. Reduce default_subnet_bits or use a larger vpc_cidr."
    }

    precondition {
      condition     = length(local.availability_zones) <= local.default_subnets_per_tier
      error_message = "The selected default_subnet_bits value does not provide enough generated subnet slots per tier for the selected AZ count."
    }

    precondition {
      condition     = alltrue([for cidr in local.all_subnet_cidrs : tonumber(split("/", cidr)[1]) <= 24])
      error_message = "All public, private, and database subnets must be /24 or larger."
    }
  }
}

data "aws_iam_policy_document" "tenant_kms" {
  statement {
    sid    = "EnableRootPermissions"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"]
    }

    actions   = ["kms:*"]
    resources = ["*"]
  }
}

resource "aws_kms_key" "tenant" {
  description             = "Tenant ${var.tenant_id} CMK for module-managed encryption and guardrails."
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.tenant_kms.json
  deletion_window_in_days = 30

  tags = merge(local.tags, { Name = "${local.name_prefix}-kms" })
}

resource "aws_kms_alias" "tenant" {
  name          = "alias/${local.name_prefix}-kms"
  target_key_id = aws_kms_key.tenant.key_id
}

data "aws_iam_policy_document" "tenant_create_tags" {
  statement {
    sid    = "DenyCreatesWithoutTenantTag"
    effect = "Deny"

    actions   = ["*Create*"]
    resources = ["*"]

    condition {
      test     = "Null"
      variable = "aws:RequestTag/tenant"
      values   = ["true"]
    }
  }

  statement {
    sid    = "DenyCreatesWithWrongTenantTag"
    effect = "Deny"

    actions   = ["*Create*"]
    resources = ["*"]

    condition {
      test     = "StringNotEquals"
      variable = "aws:RequestTag/tenant"
      values   = [var.tenant_id]
    }
  }
}

resource "aws_iam_policy" "tenant_create_tags" {
  name_prefix = "${local.name_prefix}-create-tags-"
  path        = "/tenant/"
  description = "Deny create-time requests that do not carry the required tenant tag."
  policy      = data.aws_iam_policy_document.tenant_create_tags.json

  tags = local.tags
}

data "aws_iam_policy_document" "tenant_tag_mutation" {
  statement {
    sid    = "DenyTagMutationOnExistingResources"
    effect = "Deny"

    actions = [
      "tag:*",
      "ec2:CreateTags",
      "ec2:DeleteTags",
      "iam:Tag*",
      "iam:Untag*",
      "kms:TagResource",
      "kms:UntagResource",
      "logs:TagLogGroup",
      "logs:UntagLogGroup",
      "rds:AddTagsToResource",
      "rds:RemoveTagsFromResource",
      "s3:DeleteBucketTagging",
      "s3:PutBucketTagging",
      "secretsmanager:TagResource",
      "secretsmanager:UntagResource",
      "ssm:AddTagsToResource",
      "ssm:RemoveTagsFromResource",
    ]

    resources = ["*"]
  }
}

resource "aws_iam_policy" "tenant_tag_mutation" {
  name_prefix = "${local.name_prefix}-tag-mutation-"
  path        = "/tenant/"
  description = "Deny tag mutation on existing resources so tenant principals cannot retag resources across boundaries."
  policy      = data.aws_iam_policy_document.tenant_tag_mutation.json

  tags = local.tags
}

resource "aws_security_group" "vpc_endpoints" {
  count = length(local.enabled_vpc_interface_endpoint_service_names) > 0 ? 1 : 0

  name_prefix = "${local.name_prefix}-vpce-"
  vpc_id      = module.vpc.vpc_id
  description = "Security group for interface VPC endpoints consumed by isolated tenant workloads."

  ingress {
    description = "Allow tenant workloads in the VPC to reach interface endpoints on HTTPS."
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description = "Interface endpoints only need to return responses to the VPC."
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.tags, { Name = "${local.name_prefix}-vpce" })

  lifecycle {
    create_before_destroy = true
  }
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = "${local.name_prefix}-vpc"
  cidr = local.resolved_vpc_cidr

  azs = local.availability_zones

  # Three-tier subnetting: public for internet-facing load balancers, private
  # for workloads, database for stateful managed services.
  public_subnets   = local.public_subnet_cidrs
  private_subnets  = local.private_subnet_cidrs
  database_subnets = local.database_subnet_cidrs

  enable_dns_hostnames = var.enable_dns_hostnames
  enable_dns_support   = var.enable_dns_support

  # IPAM stands for "IP Address Manager". In AWS, VPC IPAM (IP Address Manager) allows you to manage IP address allocations at scale across multiple VPCs and accounts.
  # Using IPAM with a VPC enables automated IP address assignment from a central pool, helping avoid address conflicts and simplifying network management, especially in complex or multi-tenant environments.
  use_ipam_pool       = var.vpc_ipam_pool_id != null
  ipv4_ipam_pool_id   = var.vpc_ipam_pool_id
  ipv4_netmask_length = var.vpc_ipam_pool_id != null ? local.vpc_cidr_prefix_length : null

  enable_flow_log                                 = var.enable_vpc_flow_logs
  flow_log_destination_type                       = local.flow_log_destination_type
  flow_log_destination_arn                        = local.flow_log_destination_arn
  flow_log_traffic_type                           = "ALL"
  create_flow_log_cloudwatch_log_group            = local.create_flow_log_cloudwatch_log_group
  create_flow_log_cloudwatch_iam_role             = var.enable_vpc_flow_logs && var.vpc_flow_log_destination_type == "cloud-watch-logs"
  vpc_flow_log_permissions_boundary               = aws_iam_policy.tenant_boundary.arn
  flow_log_cloudwatch_log_group_kms_key_id        = var.enable_vpc_flow_logs && var.vpc_flow_log_destination_type == "cloud-watch-logs" ? aws_kms_key.tenant.arn : null
  flow_log_cloudwatch_log_group_retention_in_days = var.vpc_flow_log_retention_in_days

  manage_default_network_acl = local.create_network_acls

  public_dedicated_network_acl = local.create_network_acls
  public_inbound_acl_rules     = local.public_inbound_acl_rules
  public_outbound_acl_rules    = local.public_outbound_acl_rules

  private_dedicated_network_acl = local.create_network_acls
  private_inbound_acl_rules     = local.private_inbound_acl_rules
  private_outbound_acl_rules    = local.private_outbound_acl_rules

  database_dedicated_network_acl = local.create_network_acls
  database_inbound_acl_rules     = local.database_inbound_acl_rules
  database_outbound_acl_rules    = local.database_outbound_acl_rules

  # `isolated` mode creates no NAT path from private subnets to the internet.
  enable_nat_gateway     = var.connectivity == "egress_only"
  single_nat_gateway     = var.single_nat_gateway
  one_nat_gateway_per_az = var.one_nat_gateway_per_az

  default_network_acl_ingress = []
  default_network_acl_egress  = []

  map_public_ip_on_launch = var.map_public_ip_on_launch

  tags = local.tags
}

resource "aws_vpc_endpoint" "gateway" {
  for_each = local.enabled_vpc_gateway_endpoint_service_names

  vpc_id            = module.vpc.vpc_id
  service_name      = each.value
  vpc_endpoint_type = "Gateway"
  route_table_ids = concat(
    module.vpc.private_route_table_ids,
    module.vpc.database_route_table_ids,
  )

  tags = merge(local.tags, { Name = "${local.name_prefix}-${each.key}" })
}

resource "aws_vpc_endpoint" "interface" {
  for_each = local.enabled_vpc_interface_endpoint_service_names

  vpc_id              = module.vpc.vpc_id
  service_name        = each.value
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids = concat(
    module.vpc.private_subnets,
    module.vpc.database_subnets,
  )
  security_group_ids = [aws_security_group.vpc_endpoints[0].id]

  tags = merge(local.tags, { Name = "${local.name_prefix}-${each.key}" })
}

# I tend to find that security groups are best made in the moment and can thus be least-access
# based on content, but here are two useful templates
#
# The first is internal to internal, which provides internal traffic allowances
# The second is targeted egress if we wanted to have that controlled at a vpc level
resource "aws_security_group" "internal" {
  name_prefix = "${local.name_prefix}-internal-"
  vpc_id      = module.vpc.vpc_id
  description = "Tenant-internal mesh SG. Members can talk to each other; no internet access via this SG."

  ingress {
    description = "Mesh: members can talk to each other on any port"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  egress {
    description = "Mesh: members can initiate to each other"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  tags = merge(local.tags, { Name = "${local.name_prefix}-internal" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group" "egress" {
  count = var.connectivity == "egress_only" ? 1 : 0

  name_prefix = "${local.name_prefix}-egress-"
  vpc_id      = module.vpc.vpc_id
  description = "Outbound-internet SG. Compose with internal for workloads needing both intra-tenant and outbound access."

  egress {
    description      = "All outbound. Production should tighten this via prefix lists or explicit destination CIDRs."
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = var.egress_cidr_blocks
    ipv6_cidr_blocks = var.egress_ipv6_cidr_blocks
    prefix_list_ids  = var.egress_prefix_list_ids
  }

  tags = merge(local.tags, { Name = "${local.name_prefix}-egress" })

  lifecycle {
    create_before_destroy = true
  }
}

# Some IAM roles for tenant boundaries
data "aws_iam_policy_document" "tenant_boundary" {
  statement {
    sid       = "AllowAnyOnTenantTaggedResources"
    effect    = "Allow"
    actions   = ["*"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/tenant"
      values   = [var.tenant_id]
    }
  }

  statement {
    sid    = "DenyIamSelfEscalation"
    effect = "Deny"

    actions = [
      "iam:CreateUser",
      "iam:CreateRole",
      "iam:CreatePolicy",
      "iam:CreatePolicyVersion",
      "iam:PutRolePolicy",
      "iam:PutUserPolicy",
      "iam:AttachRolePolicy",
      "iam:AttachUserPolicy",
      "iam:DeleteRolePermissionsBoundary",
      "iam:DeleteUserPermissionsBoundary",
      "iam:PutRolePermissionsBoundary",
      "iam:PutUserPermissionsBoundary",
      "iam:UpdateAssumeRolePolicy",
    ]

    resources = ["*"]
  }

  statement {
    sid    = "DenyAccountWideOperations"
    effect = "Deny"

    actions = [
      "organizations:*",
      "account:*",
      "billing:*",
      "aws-portal:*",
      "ce:*",
      "cur:*",
      "support:*",
    ]

    resources = ["*"]
  }

  statement {
    sid    = "DenyKmsKeyDestructionAndPolicyMutation"
    effect = "Deny"

    actions = [
      "kms:DisableKey",
      "kms:DisableKeyRotation",
      "kms:PutKeyPolicy",
      "kms:ScheduleKeyDeletion",
    ]

    resources = ["*"]
  }

  statement {
    sid    = "DenyAssumeRoleOutsideTenantScope"
    effect = "Deny"

    actions = [
      "sts:AssumeRole",
      "sts:AssumeRoleWithSAML",
      "sts:AssumeRoleWithWebIdentity",
    ]

    resources = ["*"]

    condition {
      test     = "StringNotEquals"
      variable = "aws:ResourceTag/tenant"
      values   = [var.tenant_id]
    }
  }
}

resource "aws_iam_policy" "tenant_boundary" {
  name_prefix = "${local.name_prefix}-boundary-"
  path        = "/tenant/"
  description = "Permissions boundary for tenant ${var.tenant_id}. Attach this to every IAM role/user created in this tenant's scope."
  policy      = data.aws_iam_policy_document.tenant_boundary.json

  tags = local.tags
}

# Optional SSM parameter to store the ARN of that policy resource for data calls in other modules
resource "aws_ssm_parameter" "permissions_boundary_arn" {
  count = var.publish_permissions_boundary_ssm_parameter ? 1 : 0

  name        = local.permissions_boundary_ssm_parameter_name
  description = "Permissions boundary ARN for tenant ${var.tenant_id}."
  type        = "SecureString"
  value       = aws_iam_policy.tenant_boundary.arn
  key_id      = aws_kms_key.tenant.arn
  overwrite   = true

  tags = local.tags
}
