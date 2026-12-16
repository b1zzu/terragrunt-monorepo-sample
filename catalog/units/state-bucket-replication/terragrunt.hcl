include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

locals {
  buckets = include.root.locals.state.buckets
  bucket  = local.buckets["${include.root.locals.environment}/${include.root.locals.region}"]
  replica = local.buckets[local.bucket.replica]
}

terraform {
  source = "${get_repo_root()}/catalog/modules/state-bucket-replication"
}

# S3 accepts the replication only once both buckets exist and are versioned. The bucket names come from state.hcl,
# so the unit reads no state of the other region and orders after both buckets only.
dependencies {
  paths = ["../state-bucket", "../../${local.replica.region}/state-bucket"]
}

inputs = {
  bucket  = local.bucket.name
  replica = local.replica.name
}
