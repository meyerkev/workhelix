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

locals {
  tenant_id = "acme-generated"

  required_tags = {
    tenant     = local.tenant_id
    managed_by = "terraform"
    module     = "tenant-isolation"
  }

  shared_tags = local.required_tags
}

module "tenant_acme_generated" {
  source = "../.."

  tenant_id               = local.tenant_id
  vpc_cidr                = "10.24.0.0/16"
  availability_zone_count = 2
  default_subnet_bits     = 6

  # CIDR is a /16
  # + 6 subnet bits
  # resulting subnets are a /22
  #
  # Resulting generated subnets:
  # public   = 10.24.0.0/22,   10.24.4.0/22
  # private  = 10.24.64.0/22,  10.24.68.0/22
  # database = 10.24.128.0/22, 10.24.132.0/22
}
