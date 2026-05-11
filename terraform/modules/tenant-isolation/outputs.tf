output "vpc_id" {
  description = "VPC ID for the tenant. Use as the `vpc_id` input on downstream modules (clusters, RDS, etc.) running in this tenant's scope."
  value       = module.vpc.vpc_id
}

output "vpc_cidr" {
  description = "CIDR block of the tenant VPC after any IPAM preview is resolved. Useful for downstream modules computing peering / route entries."
  value       = module.vpc.vpc_cidr_block
}

output "availability_zones" {
  description = "Resolved AZ names this tenant's subnets are spread across."
  value       = local.availability_zones
}

output "public_subnet_ids" {
  description = "Public subnet IDs (one per AZ). Use SPARINGLY - intended for internet-facing load balancers only, NOT for workloads."
  value       = module.vpc.public_subnets
}

output "private_subnet_ids" {
  description = "Private subnet IDs (one per AZ). Default placement for tenant workloads."
  value       = module.vpc.private_subnets
}

output "database_subnet_ids" {
  description = "Database subnet IDs (one per AZ). Intended for tenant-scoped stateful services such as RDS subnet groups."
  value       = module.vpc.database_subnets
}

output "internal_security_group_id" {
  description = "Tenant-internal mesh SG. Workloads should attach this BY DEFAULT - it is what prevents cross-tenant SG-level reachability."
  value       = aws_security_group.internal.id
}

output "egress_security_group_id" {
  description = "Outbound-internet SG. Only present when connectivity = egress_only; null otherwise. Attach IN ADDITION to internal_security_group_id for workloads needing NAT egress."
  value       = try(aws_security_group.egress[0].id, null)
}

output "kms_key_arn" {
  description = "Tenant CMK ARN. Used for the SecureString SSM parameter and, when configured, the VPC flow-log log group."
  value       = aws_kms_key.tenant.arn
}

output "vpc_endpoint_ids" {
  description = "Enabled VPC endpoint IDs keyed by service shorthand."
  value = merge(
    { for service_name, endpoint in aws_vpc_endpoint.gateway : service_name => endpoint.id },
    { for service_name, endpoint in aws_vpc_endpoint.interface : service_name => endpoint.id },
  )
}

output "vpc_flow_log_id" {
  description = "VPC flow log ID when enabled; null otherwise."
  value       = try(module.vpc.vpc_flow_log_id, null)
}

output "vpc_flow_log_destination_arn" {
  description = "Destination ARN used for VPC flow logs."
  value       = try(module.vpc.vpc_flow_log_destination_arn, null)
}

output "vpc_flow_log_destination_type" {
  description = "Destination type used for VPC flow logs."
  value       = try(module.vpc.vpc_flow_log_destination_type, null)
}

output "vpc_flow_log_cloudwatch_iam_role_arn" {
  description = "IAM role ARN used by VPC flow logs when CloudWatch Logs is the destination."
  value       = try(module.vpc.vpc_flow_log_cloudwatch_iam_role_arn, null)
}

output "public_network_acl_id" {
  description = "Public subnet network ACL ID when dedicated ACLs are enabled; null otherwise."
  value       = try(module.vpc.public_network_acl_id, null)
}

output "private_network_acl_id" {
  description = "Private subnet network ACL ID when dedicated ACLs are enabled; null otherwise."
  value       = try(module.vpc.private_network_acl_id, null)
}

output "database_network_acl_id" {
  description = "Database subnet network ACL ID when dedicated ACLs are enabled; null otherwise."
  value       = try(module.vpc.database_network_acl_id, null)
}

output "tenant_create_tags_policy_arn" {
  description = "Attachable IAM policy ARN that denies create calls missing the tenant request tag."
  value       = aws_iam_policy.tenant_create_tags.arn
}

output "tenant_tag_mutation_policy_arn" {
  description = "Attachable IAM policy ARN that denies mutation of existing resource tags."
  value       = aws_iam_policy.tenant_tag_mutation.arn
}

output "permissions_boundary_arn" {
  description = "ATTACH this as the `permissions_boundary` on EVERY IAM role/user created in this tenant's scope. Without it, the tenant has no boundary - the producer/consumer contract collapses."
  value       = aws_iam_policy.tenant_boundary.arn
}

output "permissions_boundary_ssm_parameter_name" {
  description = "SSM parameter name containing the permissions boundary ARN when publish_permissions_boundary_ssm_parameter = true; null otherwise."
  value       = try(aws_ssm_parameter.permissions_boundary_arn[0].name, null)
}

output "required_resource_tags" {
  description = "Caller-managed resources (everything outside this module) MUST include `tenant = <id>` in their tags for the IAM boundary's tag-conditioned ALLOW to apply. Other tags here are nice-to-have for cost allocation / blast-radius traceback."
  value       = local.required_tags
}
