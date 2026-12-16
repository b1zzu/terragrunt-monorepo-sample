locals {
  state    = read_terragrunt_config(find_in_parent_folders("state.hcl")).locals
  accounts = read_terragrunt_config(find_in_parent_folders("accounts.hcl")).locals.accounts
  values   = read_terragrunt_config("${get_terragrunt_dir()}/terragrunt.values.hcl")
}

terraform {
  source = "${get_repo_root()}/systems/state/buckets/module"
}

# Only the buckets of this account and region, so the unit never calls the other region: its replica is known by
# name.
inputs = {
  buckets = {
    for key, bucket in local.state.buckets : key => {
      name    = bucket.name
      replica = local.state.buckets[bucket.replica].name
    }
    if bucket.account == local.values.account && bucket.region == local.values.region
  }

  # Terragrunt creates the bucket that holds the state of this unit before the first run, so the module adopts it.
  backend_bucket = "${local.accounts[local.values.account].environment}/${local.values.region}"
}
