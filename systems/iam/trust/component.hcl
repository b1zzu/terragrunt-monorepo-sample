locals {
  iam = read_terragrunt_config(find_in_parent_folders("system.hcl")).locals
}

terraform {
  source = "${get_repo_root()}/systems/iam/trust/module"
}

inputs = {
  vault_oidc_issuers = local.iam.vault_oidc_issuers
}
