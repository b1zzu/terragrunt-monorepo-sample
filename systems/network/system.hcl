locals {
  hub_account = "nethub-prod"

  # VPC CIDR of each account per region. A region listed here gets a hub or spoke unit.
  vpc_cidrs = {
    nethub-prod = {
      "eu-central-1" = "10.0.0.0/22"
      "eu-north-1"   = "10.64.0.0/22"
    }
    orders-prod = {
      "eu-central-1" = "10.1.0.0/20"
      "eu-north-1"   = "10.65.0.0/20"
    }
    payments-nonprod = {
      "eu-central-1" = "10.128.0.0/20"
      "eu-north-1"   = "10.192.0.0/20"
    }
  }
}
