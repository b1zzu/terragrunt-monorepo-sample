locals {
  accounts = read_terragrunt_config("${get_repo_root()}/accounts.hcl").locals.accounts

  units = {
    for account in keys(local.accounts) : "${account}/global" => {
      account = account
      region  = "global"
    }
  }
}

unit "trust" {
  source                  = "${get_repo_root()}/catalog/units/component"
  path                    = each.key
  no_dot_terragrunt_stack = true
  values                  = each.value

  expansion {
    for_each = local.units
  }
}
