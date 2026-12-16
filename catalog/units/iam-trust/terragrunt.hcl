include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  iam = read_terragrunt_config(find_in_parent_folders("iam.hcl")).locals
}

terraform {
  source = "${get_repo_root()}/catalog/modules/iam-trust"
}

inputs = {
  vault_oidc_issuers = local.iam.vault_oidc_issuers
}
