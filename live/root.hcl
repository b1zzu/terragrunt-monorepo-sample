# Included by every unit, generated at live/<team>/<environment>/<region | _global>/<component> by
# live/terragrunt.stack.hcl or by the terragrunt.stack.hcl of the team. The path names the account of the unit,
# <team>-<environment>, and its region.
locals {
  accounts = read_terragrunt_config(find_in_parent_folders("accounts.hcl")).locals.accounts
  state    = read_terragrunt_config(find_in_parent_folders("state.hcl")).locals
  path     = split("/", path_relative_to_include())

  account     = "${local.path[0]}-${local.path[1]}"
  account_id  = local.accounts[local.account].id
  environment = local.accounts[local.account].environment
  region      = local.path[2]
  aws_region  = local.region == "_global" ? local.state.global_region : local.region
}

# The backend reads and writes the state with the AWS profile of the account that holds the state buckets of the
# environment.
remote_state {
  backend = "s3"
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite"
  }
  config = {
    bucket       = local.state.buckets["${local.environment}/${local.aws_region}"].name
    key          = "${path_relative_to_include()}/terraform.tfstate"
    region       = local.aws_region
    profile      = local.state.accounts[local.environment]
    encrypt      = true
    use_lockfile = true

    # Terragrunt only creates a missing bucket: the state-bucket units manage its settings.
    skip_bucket_versioning             = true
    skip_bucket_ssencryption           = true
    skip_bucket_enforced_tls           = true
    skip_bucket_public_access_blocking = true
    disable_bucket_update              = true
  }
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite"
  contents  = <<-EOF
    terraform {
      required_version = ">= 1.10"

      required_providers {
        aws = {
          source  = "hashicorp/aws"
          version = "~> 6.0"
        }
      }
    }

    provider "aws" {
      region              = "${local.aws_region}"
      allowed_account_ids = ["${local.account_id}"]
      profile             = "${local.account}"
    }
  EOF
}
