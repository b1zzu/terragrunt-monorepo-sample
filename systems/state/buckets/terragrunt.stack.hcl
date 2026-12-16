locals {
  regions  = read_terragrunt_config("${get_repo_root()}/accounts.hcl").locals.regions
  accounts = read_terragrunt_config("${get_repo_root()}/state.hcl").locals.accounts

  units = merge([
    for account in values(local.accounts) : {
      for region in local.regions : "${account}/${region}" => {
        account = account
        region  = region
      }
    }
  ]...)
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
