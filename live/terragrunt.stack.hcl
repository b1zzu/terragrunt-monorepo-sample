# Components configured only centrally, from the data at the repository root: every account gets their units without
# a stack of its own. Each unit is generated at <team>/<environment>/<region | _global>/<component>.
locals {
  accounts = read_terragrunt_config("${get_terragrunt_dir()}/accounts.hcl").locals
  network  = read_terragrunt_config("${get_terragrunt_dir()}/network.hcl").locals

  # Account name => <team>/<environment>.
  dirs = {
    for account, config in local.accounts.accounts :
    account => "${trimsuffix(account, "-${config.environment}")}/${config.environment}"
  }

  hubs = values(local.network.hub_accounts)

  # A region listed in vpc_cidrs of an account gets its hub or spoke.
  vpcs = flatten([
    for account, cidrs in local.network.vpc_cidrs : [
      for region in keys(cidrs) : { account = account, path = "${local.dirs[account]}/${region}" }
    ]
  ])
}

unit "network-hub" {
  source                  = "${get_repo_root()}/catalog/units/network-hub"
  path                    = "${each.value}/network-hub"
  no_dot_terragrunt_stack = true

  expansion {
    for_each = toset([for vpc in local.vpcs : vpc.path if contains(local.hubs, vpc.account)])
  }
}

unit "network-spoke" {
  source                  = "${get_repo_root()}/catalog/units/network-spoke"
  path                    = "${each.value}/network-spoke"
  no_dot_terragrunt_stack = true

  expansion {
    for_each = toset([for vpc in local.vpcs : vpc.path if !contains(local.hubs, vpc.account)])
  }
}

unit "iam-trust" {
  source                  = "${get_repo_root()}/catalog/units/iam-trust"
  path                    = "${each.value}/_global/iam-trust"
  no_dot_terragrunt_stack = true

  expansion {
    for_each = toset(values(local.dirs))
  }
}
