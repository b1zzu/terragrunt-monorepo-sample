locals {
  # One Vault cluster per region. A job gets its token from the Vault of its own region, so every account trusts
  # both issuers.
  vault_oidc_issuers = {
    "eu-central-1" = "https://vault-euc1.example.com/v1/identity/oidc"
    "eu-north-1"   = "https://vault-eun1.example.com/v1/identity/oidc"
  }
}
