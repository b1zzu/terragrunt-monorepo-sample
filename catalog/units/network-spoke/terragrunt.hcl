include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

locals {
  network = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
  account = include.root.locals.account
  region  = include.root.locals.region
  env     = include.root.locals.environment
  hub     = trimsuffix(local.network.hub_accounts[local.env], "-${local.env}")
}

terraform {
  source = "${get_repo_root()}/catalog/modules/network-spoke"
}

# The hub of the same environment and region only: a spoke never depends on a unit of another region.
dependency "hub" {
  config_path = "${get_repo_root()}/live/${local.hub}/${local.env}/${local.region}/network-hub"

  mock_outputs = {
    transit_gateway_id = "tgw-00000000000000000"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

inputs = {
  name               = "${local.account}-${local.region}"
  vpc_cidr           = local.network.vpc_cidrs[local.account][local.region]
  transit_gateway_id = dependency.hub.outputs.transit_gateway_id
}
