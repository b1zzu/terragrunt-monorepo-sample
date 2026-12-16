locals {
  network = read_terragrunt_config("${get_repo_root()}/systems/network/system.hcl").locals

  units = merge([
    for account in values(local.network.hub_accounts) : {
      for region in keys(local.network.vpc_cidrs[account]) : "${account}/${region}" => {
        account = account
        region  = region
      }
    }
  ]...)
}

unit "hub" {
  source                  = "${get_repo_root()}/catalog/units/component"
  path                    = each.key
  no_dot_terragrunt_stack = true
  values                  = each.value

  expansion {
    for_each = local.units
  }
}
