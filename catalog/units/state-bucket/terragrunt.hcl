include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "${get_repo_root()}/catalog/modules/state-bucket"
}

inputs = {
  name = include.root.locals.state.buckets["${include.root.locals.environment}/${include.root.locals.region}"].name
}
