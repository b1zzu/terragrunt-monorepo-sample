# Where every unit keeps its state: one S3 bucket per environment and region, in the hub account of the environment.
# Each bucket replicates both ways with the bucket of the same environment in the other region.
locals {
  config = read_terragrunt_config("${get_repo_root()}/live/accounts.hcl").locals

  # Account that holds the state buckets of each environment.
  accounts = {
    prod    = "nethub-prod"
    nonprod = "nethub-nonprod"
  }

  buckets = merge([
    for environment, account in local.accounts : {
      for region in local.config.regions : "${environment}/${region}" => {
        name    = "tfstate-${local.config.accounts[account].id}-${environment}-${region}"
        account = account
        region  = region
        replica = "${environment}/${one([for other in local.config.regions : other if other != region])}"
      }
    }
  ]...)

  # Region of the buckets that hold the state of the global units. Change it with
  # hack/switch-global-state-region.sh, through a merge request, to work on the replica while it is down.
  global_region = "eu-central-1"
}
