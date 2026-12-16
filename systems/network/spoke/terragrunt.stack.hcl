locals {
  network = read_terragrunt_config("${get_repo_root()}/systems/network/system.hcl").locals

  units = merge([
    for account, cidrs in local.network.vpc_cidrs : {
      for region in keys(cidrs) : "${account}/${region}" => {
        account = account
        region  = region
      }
    }
    if !contains(values(local.network.hub_accounts), account)
  ]...)
}

unit "spoke" {
  source                  = "${get_repo_root()}/catalog/units/component"
  path                    = each.key
  no_dot_terragrunt_stack = true
  values                  = each.value

  expansion {
    for_each = local.units
  }
}
