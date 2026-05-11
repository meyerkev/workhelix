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
  tenant_id = "acme"

  required_tags = {
    tenant     = local.tenant_id
    managed_by = "terraform"
    module     = "tenant-isolation"
  }

  shared_tags = local.required_tags
}

module "tenant_acme" {
  source = "../.."

  tenant_id = local.tenant_id
}

# Sample of how a downstream consumer (e.g. the tenant team's own
# Terraform) would use the boundary:
#
#   resource "aws_iam_role" "tenant_workload" {
#     name                 = "acme-workload"
#     permissions_boundary = module.tenant_acme.permissions_boundary_arn
#     tags                 = module.tenant_acme.required_resource_tags
#     assume_role_policy   = data.aws_iam_policy_document.assume.json
#   }
