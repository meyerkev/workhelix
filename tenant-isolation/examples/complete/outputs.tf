output "vpc_id" {
  value = module.tenant_acme_complete.vpc_id
}

output "private_subnet_ids" {
  value = module.tenant_acme_complete.private_subnet_ids
}

output "database_subnet_ids" {
  value = module.tenant_acme_complete.database_subnet_ids
}

output "internal_security_group_id" {
  value = module.tenant_acme_complete.internal_security_group_id
}

output "egress_security_group_id" {
  value = module.tenant_acme_complete.egress_security_group_id
}

output "vpc_endpoint_ids" {
  value = module.tenant_acme_complete.vpc_endpoint_ids
}

output "vpc_flow_log_id" {
  value = module.tenant_acme_complete.vpc_flow_log_id
}

output "vpc_flow_log_cloudwatch_iam_role_arn" {
  value = module.tenant_acme_complete.vpc_flow_log_cloudwatch_iam_role_arn
}

output "kms_key_arn" {
  value = module.tenant_acme_complete.kms_key_arn
}

output "public_network_acl_id" {
  value = module.tenant_acme_complete.public_network_acl_id
}

output "private_network_acl_id" {
  value = module.tenant_acme_complete.private_network_acl_id
}

output "database_network_acl_id" {
  value = module.tenant_acme_complete.database_network_acl_id
}

output "tenant_create_tags_policy_arn" {
  value = module.tenant_acme_complete.tenant_create_tags_policy_arn
}

output "tenant_tag_mutation_policy_arn" {
  value = module.tenant_acme_complete.tenant_tag_mutation_policy_arn
}

output "permissions_boundary_arn" {
  value = module.tenant_acme_complete.permissions_boundary_arn
}

output "permissions_boundary_ssm_parameter_name" {
  value = module.tenant_acme_complete.permissions_boundary_ssm_parameter_name
}

output "required_resource_tags" {
  value = module.tenant_acme_complete.required_resource_tags
}
