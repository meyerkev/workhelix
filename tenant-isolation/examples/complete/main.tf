terraform {
  required_version = ">= 1.5.7"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-east-2"

  default_tags {
    tags = local.shared_tags
  }
}

data "aws_region" "current" {}

data "aws_ec2_managed_prefix_list" "s3" {
  name = "com.amazonaws.${data.aws_region.current.region}.s3"
}

locals {
  tenant_id = "acme-complete"

  required_tags = {
    tenant     = local.tenant_id
    managed_by = "terraform"
    module     = "tenant-isolation"
  }

  additional_tags = {
    cost_center = "eng-platform"
    environment = "interview-demo"
    owner       = "platform-team@example.com"
  }

  shared_tags = merge(local.required_tags, local.additional_tags)
}

module "tenant_acme_complete" {
  source = "../.."

  tenant_id                      = local.tenant_id
  name_prefix                    = "tenant-acme-complete"
  vpc_cidr                       = "10.42.0.0/16"
  availability_zone_count        = 2
  availability_zones             = ["us-east-2a", "us-east-2b"]
  public_subnet_cidrs            = ["10.42.0.0/20", "10.42.16.0/20"]
  private_subnet_cidrs           = ["10.42.128.0/20", "10.42.144.0/20"]
  database_subnet_cidrs          = ["10.42.192.0/20", "10.42.208.0/20"]
  enable_dns_hostnames           = true
  enable_dns_support             = true
  enable_network_acls            = true
  enable_vpc_flow_logs           = true
  single_nat_gateway             = false
  one_nat_gateway_per_az         = true
  map_public_ip_on_launch        = false
  connectivity                   = "isolated"
  egress_cidr_blocks             = []
  egress_ipv6_cidr_blocks        = []
  egress_prefix_list_ids         = [data.aws_ec2_managed_prefix_list.s3.id]
  vpc_flow_log_retention_in_days = 14
  vpc_endpoints = {
    ecr_api        = true
    ecr_dkr        = true
    ec2messages    = true
    secretsmanager = true
    s3             = true
    ssm            = true
    ssmmessages    = true
    sts            = true
  }

  publish_permissions_boundary_ssm_parameter = true
  permissions_boundary_ssm_parameter_name    = "/tenant-isolation/acme-complete/permissions-boundary-arn"

  additional_tags = local.additional_tags
}
