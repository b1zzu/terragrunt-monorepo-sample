# Where every unit keeps its state: one S3 bucket per environment and region, all in the hub account. Each bucket
# replicates both ways with the bucket of the same environment in the other region.
locals {
  accounts = read_terragrunt_config("${get_repo_root()}/accounts.hcl").locals

  account       = "nethub-prod"
  bucket_prefix = "tfstate-${local.accounts.accounts[local.account].id}"

  buckets = merge([
    for environment in local.accounts.environments : {
      for region in local.accounts.regions : "${environment}/${region}" => {
        name    = "${local.bucket_prefix}-${environment}-${region}"
        region  = region
        replica = "${environment}/${one([for other in local.accounts.regions : other if other != region])}"
      }
    }
  ]...)

  # Region of the buckets that hold the state of the global units. Change it with
  # hack/switch-global-state-region.sh, through a merge request, to work on the replica while it is down.
  global_region = "eu-central-1"
}
