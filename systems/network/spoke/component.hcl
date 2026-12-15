locals {
  network     = read_terragrunt_config(find_in_parent_folders("system.hcl")).locals
  accounts    = read_terragrunt_config(find_in_parent_folders("accounts.hcl")).locals.accounts
  values      = read_terragrunt_config("${get_terragrunt_dir()}/terragrunt.values.hcl")
  environment = local.accounts[local.values.account].environment
}

terraform {
  source = "${get_repo_root()}/systems/network/spoke/module"
}

# The hub of the same region only: a spoke never depends on a unit of another region.
dependency "hub" {
  config_path = "${get_repo_root()}/systems/network/hub/${local.network.hub_account}/${local.values.region}"

  mock_outputs = {
    transit_gateway_ids = {
      prod    = "tgw-00000000000000000"
      nonprod = "tgw-00000000000000000"
    }
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

inputs = {
  name               = "${local.values.account}-${local.values.region}"
  vpc_cidr           = local.network.vpc_cidrs[local.values.account][local.values.region]
  transit_gateway_id = dependency.hub.outputs.transit_gateway_ids[local.environment]
}
