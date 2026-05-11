output "vpc_id" {
  value = module.tenant_acme_generated.vpc_id
}

output "private_subnet_ids" {
  value = module.tenant_acme_generated.private_subnet_ids
}

output "database_subnet_ids" {
  value = module.tenant_acme_generated.database_subnet_ids
}

output "internal_security_group_id" {
  value = module.tenant_acme_generated.internal_security_group_id
}

output "vpc_endpoint_ids" {
  value = module.tenant_acme_generated.vpc_endpoint_ids
}

output "vpc_flow_log_id" {
  value = module.tenant_acme_generated.vpc_flow_log_id
}

output "kms_key_arn" {
  value = module.tenant_acme_generated.kms_key_arn
}

output "public_network_acl_id" {
  value = module.tenant_acme_generated.public_network_acl_id
}

output "private_network_acl_id" {
  value = module.tenant_acme_generated.private_network_acl_id
}

output "database_network_acl_id" {
  value = module.tenant_acme_generated.database_network_acl_id
}

output "tenant_create_tags_policy_arn" {
  value = module.tenant_acme_generated.tenant_create_tags_policy_arn
}

output "tenant_tag_mutation_policy_arn" {
  value = module.tenant_acme_generated.tenant_tag_mutation_policy_arn
}

output "permissions_boundary_arn" {
  value = module.tenant_acme_generated.permissions_boundary_arn
}

output "permissions_boundary_ssm_parameter_name" {
  value = module.tenant_acme_generated.permissions_boundary_ssm_parameter_name
}

output "required_resource_tags" {
  value = module.tenant_acme_generated.required_resource_tags
}
