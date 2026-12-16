locals {
  regions = read_terragrunt_config("${get_repo_root()}/accounts.hcl").locals.regions
  account = read_terragrunt_config("${get_repo_root()}/state.hcl").locals.account

  units = {
    for region in local.regions : "${local.account}/${region}" => {
      account = local.account
      region  = region
    }
  }
}

unit "buckets" {
  source                  = "${get_repo_root()}/catalog/units/component"
  path                    = each.key
  no_dot_terragrunt_stack = true
  values                  = each.value

  expansion {
    for_each = local.units
  }
}
