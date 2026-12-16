locals {
  network     = read_terragrunt_config(find_in_parent_folders("system.hcl")).locals
  accounts    = read_terragrunt_config(find_in_parent_folders("accounts.hcl")).locals.accounts
  values      = read_terragrunt_config("${get_terragrunt_dir()}/terragrunt.values.hcl")
  region      = local.values.region
  environment = local.accounts[local.values.account].environment

  # Every other account of the environment with a VPC in this region is a spoke of this hub.
  spokes = {
    for account, cidrs in local.network.vpc_cidrs : account => {
      account_id = local.accounts[account].id
      cidr       = cidrs[local.region]
    }
    if account != local.values.account && local.accounts[account].environment == local.environment && contains(keys(cidrs), local.region)
  }
}

terraform {
  source = "${get_repo_root()}/systems/network/hub/module"
}

inputs = {
  name     = "${local.values.account}-${local.region}"
  vpc_cidr = local.network.vpc_cidrs[local.values.account][local.region]
  spokes   = local.spokes
}
