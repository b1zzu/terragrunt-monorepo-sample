include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

locals {
  network     = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
  accounts    = include.root.locals.accounts
  account     = include.root.locals.account
  region      = include.root.locals.region
  environment = include.root.locals.environment

  # Every other account of the environment with a VPC in this region is a spoke of this hub.
  spokes = {
    for account, cidrs in local.network.vpc_cidrs : account => {
      account_id = local.accounts[account].id
      cidr       = cidrs[local.region]
    }
    if account != local.account && local.accounts[account].environment == local.environment && contains(keys(cidrs), local.region)
  }
}

terraform {
  source = "${get_repo_root()}/catalog/modules/network-hub"
}

inputs = {
  name     = "${local.account}-${local.region}"
  vpc_cidr = local.network.vpc_cidrs[local.account][local.region]
  spokes   = local.spokes
}
