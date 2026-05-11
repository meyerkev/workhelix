provider "aws" {
  region = "us-east-2"
}

run "basic_defaults_plan" {
  command = plan

  variables {
    tenant_id = "acme"
  }

  assert {
    condition = output.required_resource_tags == {
      tenant     = "acme"
      managed_by = "terraform"
      module     = "tenant-isolation"
    }
    error_message = "Required resource tags should include the tenant isolation contract tags."
  }

  assert {
    condition     = output.permissions_boundary_ssm_parameter_name == null
    error_message = "SSM publishing should be disabled by default."
  }

  assert {
    condition     = length(output.availability_zones) == 3
    error_message = "Default configuration should select three AZs."
  }

  assert {
    condition     = length(output.vpc_endpoint_ids) == 8
    error_message = "Default configuration should enable S3 plus seven interface VPC endpoints."
  }

  assert {
    condition     = length(module.vpc.public_subnets_cidr_blocks) == 3 && module.vpc.public_subnets_cidr_blocks[0] == "10.0.0.0/20" && module.vpc.public_subnets_cidr_blocks[1] == "10.0.16.0/20" && module.vpc.public_subnets_cidr_blocks[2] == "10.0.32.0/20"
    error_message = "Default generated public subnets should be /20s from the first generated tier."
  }

  assert {
    condition     = length(module.vpc.private_subnets_cidr_blocks) == 3 && module.vpc.private_subnets_cidr_blocks[0] == "10.0.64.0/20" && module.vpc.private_subnets_cidr_blocks[1] == "10.0.80.0/20" && module.vpc.private_subnets_cidr_blocks[2] == "10.0.96.0/20"
    error_message = "Default generated private subnets should start at the second generated tier."
  }

  assert {
    condition     = length(module.vpc.database_subnets_cidr_blocks) == 3 && module.vpc.database_subnets_cidr_blocks[0] == "10.0.128.0/20" && module.vpc.database_subnets_cidr_blocks[1] == "10.0.144.0/20" && module.vpc.database_subnets_cidr_blocks[2] == "10.0.160.0/20"
    error_message = "Default generated database subnets should start at the third generated tier."
  }
}

run "complete_options_plan" {
  command = plan

  variables {
    tenant_id               = "acme-complete"
    name_prefix             = "tenant-acme-complete"
    vpc_cidr                = "10.42.0.0/16"
    availability_zone_count = 2
    availability_zones      = ["us-east-2a", "us-east-2b"]
    public_subnet_cidrs     = ["10.42.0.0/20", "10.42.16.0/20"]
    private_subnet_cidrs    = ["10.42.128.0/20", "10.42.144.0/20"]
    database_subnet_cidrs   = ["10.42.192.0/20", "10.42.208.0/20"]
    enable_dns_hostnames    = true
    enable_dns_support      = true
    single_nat_gateway      = false
    one_nat_gateway_per_az  = true
    map_public_ip_on_launch = false
    connectivity            = "isolated"
    egress_cidr_blocks      = ["10.0.0.0/8"]
    egress_ipv6_cidr_blocks = []

    publish_permissions_boundary_ssm_parameter = true
    permissions_boundary_ssm_parameter_name    = "/tenant-isolation/acme-complete/permissions-boundary-arn"

    additional_tags = {
      cost_center = "eng-platform"
      environment = "interview-demo"
      owner       = "platform-team@example.com"
    }
  }

  assert {
    condition     = output.permissions_boundary_ssm_parameter_name == "/tenant-isolation/acme-complete/permissions-boundary-arn"
    error_message = "SSM parameter output should expose the configured parameter path."
  }

  assert {
    condition     = length(output.availability_zones) == 2
    error_message = "Explicit AZs should be used as provided."
  }

  assert {
    condition     = length(module.vpc.public_subnets_cidr_blocks) == 2 && module.vpc.public_subnets_cidr_blocks[0] == "10.42.0.0/20" && module.vpc.public_subnets_cidr_blocks[1] == "10.42.16.0/20"
    error_message = "Explicit public subnet CIDRs should be passed through unchanged."
  }

  assert {
    condition     = length(module.vpc.private_subnets_cidr_blocks) == 2 && module.vpc.private_subnets_cidr_blocks[0] == "10.42.128.0/20" && module.vpc.private_subnets_cidr_blocks[1] == "10.42.144.0/20"
    error_message = "Explicit private subnet CIDRs should be passed through unchanged."
  }

  assert {
    condition     = length(module.vpc.database_subnets_cidr_blocks) == 2 && module.vpc.database_subnets_cidr_blocks[0] == "10.42.192.0/20" && module.vpc.database_subnets_cidr_blocks[1] == "10.42.208.0/20"
    error_message = "Explicit database subnet CIDRs should be passed through unchanged."
  }
}

run "larger_generated_subnets_plan" {
  command = plan

  variables {
    tenant_id               = "acme-large"
    availability_zone_count = 2
    default_subnet_bits     = 6
  }

  assert {
    condition     = length(module.vpc.public_subnets_cidr_blocks) == 2 && module.vpc.public_subnets_cidr_blocks[0] == "10.0.0.0/22" && module.vpc.public_subnets_cidr_blocks[1] == "10.0.4.0/22"
    error_message = "default_subnet_bits should allow generated subnets larger than /24."
  }

  assert {
    condition     = length(module.vpc.private_subnets_cidr_blocks) == 2 && module.vpc.private_subnets_cidr_blocks[0] == "10.0.64.0/22" && module.vpc.private_subnets_cidr_blocks[1] == "10.0.68.0/22"
    error_message = "Private generated subnet tier should use one quarter of generated subnet space as its offset."
  }

  assert {
    condition     = length(module.vpc.database_subnets_cidr_blocks) == 2 && module.vpc.database_subnets_cidr_blocks[0] == "10.0.128.0/22" && module.vpc.database_subnets_cidr_blocks[1] == "10.0.132.0/22"
    error_message = "Database generated subnet tier should use two quarters of generated subnet space as its offset."
  }
}

run "reject_reserved_additional_tag_keys" {
  command = plan

  variables {
    tenant_id = "acme"

    additional_tags = {
      tenant = "override"
    }
  }

  expect_failures = [
    var.additional_tags,
  ]
}

run "reject_explicit_subnets_smaller_than_24" {
  command = plan

  variables {
    tenant_id           = "acme"
    public_subnet_cidrs = ["10.0.0.0/25", "10.0.1.0/24"]
  }

  expect_failures = [
    var.public_subnet_cidrs,
  ]
}

run "reject_generated_subnets_smaller_than_24" {
  command = plan

  variables {
    tenant_id           = "acme"
    default_subnet_bits = 9
  }

  expect_failures = [
    terraform_data.subnet_size_guardrail,
  ]
}

run "reject_default_subnet_bits_without_enough_tier_slots" {
  command = plan

  variables {
    tenant_id               = "acme"
    availability_zone_count = 3
    default_subnet_bits     = 3
  }

  expect_failures = [
    terraform_data.subnet_size_guardrail,
  ]
}

run "reject_non_integer_default_subnet_bits" {
  command = plan

  variables {
    tenant_id           = "acme"
    default_subnet_bits = 6.5
  }

  expect_failures = [
    var.default_subnet_bits,
  ]
}

run "reject_too_many_explicit_availability_zones" {
  command = plan

  variables {
    tenant_id = "acme"
    availability_zones = [
      "us-east-2a",
      "us-east-2b",
      "us-east-2c",
      "us-east-2d",
      "us-east-2e",
      "us-east-2f",
      "us-east-2g",
    ]
  }

  expect_failures = [
    var.availability_zones,
  ]
}

run "reject_invalid_connectivity" {
  command = plan

  variables {
    tenant_id    = "acme"
    connectivity = "public"
  }

  expect_failures = [
    var.connectivity,
  ]
}

run "reject_relative_ssm_parameter_name" {
  command = plan

  variables {
    tenant_id                                  = "acme"
    publish_permissions_boundary_ssm_parameter = true
    permissions_boundary_ssm_parameter_name    = "tenant-isolation/acme/permissions-boundary-arn"
  }

  expect_failures = [
    var.permissions_boundary_ssm_parameter_name,
  ]
}
