variable "vault_oidc_issuers" {
  description = "Issuer URL of the Vault OIDC identity tokens, per region of the Vault cluster"
  type        = map(string)
}

# Lets Vault-issued identity tokens assume roles of this account with sts:AssumeRoleWithWebIdentity.
resource "aws_iam_openid_connect_provider" "vault" {
  for_each = var.vault_oidc_issuers

  url            = each.value
  client_id_list = ["sts.amazonaws.com"]
}

output "vault_oidc_provider_arns" {
  value = { for region, provider in aws_iam_openid_connect_provider.vault : region => provider.arn }
}
