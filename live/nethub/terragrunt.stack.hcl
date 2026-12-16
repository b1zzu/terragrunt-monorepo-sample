# Components of the nethub accounts, in every environment and region. Each unit is generated at
# <environment>/<region>/<component>.
locals {
  accounts = read_terragrunt_config(find_in_parent_folders("accounts.hcl")).locals

  scopes = toset(flatten([
    for environment in local.accounts.environments : [
      for region in local.accounts.regions : "${environment}/${region}"
    ]
  ]))
}

# The account of each environment in accounts of state.hcl holds the state bucket of each region.
unit "state-bucket" {
  source                  = "${get_repo_root()}/catalog/units/state-bucket"
  path                    = "${each.value}/state-bucket"
  no_dot_terragrunt_stack = true

  expansion {
    for_each = local.scopes
  }
}

unit "state-bucket-replication" {
  source                  = "${get_repo_root()}/catalog/units/state-bucket-replication"
  path                    = "${each.value}/state-bucket-replication"
  no_dot_terragrunt_stack = true

  expansion {
    for_each = local.scopes
  }
}
