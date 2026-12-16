locals {
  # Hub account of each environment. A spoke attaches to the hub of its own environment.
  hub_accounts = {
    prod    = "nethub-prod"
    nonprod = "nethub-nonprod"
  }

  # VPC CIDR of each account per region. A region listed here gets a hub or spoke unit.
  #
  # Each environment has its own /12: prod 10.0.0.0/12, nonprod 10.16.0.0/12. Each account has a /16 of the /12 of
  # its environment, whose first /17 is for eu-central-1 and second /17 for eu-north-1. A hub VPC is a /22, a spoke
  # VPC a /20, at the start of the /17.
  vpc_cidrs = {
    nethub-prod = {
      "eu-central-1" = "10.0.0.0/22"
      "eu-north-1"   = "10.0.128.0/22"
    }
    orders-prod = {
      "eu-central-1" = "10.1.0.0/20"
      "eu-north-1"   = "10.1.128.0/20"
    }
    payments-prod = {
      "eu-central-1" = "10.2.0.0/20"
      "eu-north-1"   = "10.2.128.0/20"
    }
    nethub-nonprod = {
      "eu-central-1" = "10.16.0.0/22"
      "eu-north-1"   = "10.16.128.0/22"
    }
    orders-nonprod = {
      "eu-central-1" = "10.17.0.0/20"
      "eu-north-1"   = "10.17.128.0/20"
    }
    payments-nonprod = {
      "eu-central-1" = "10.18.0.0/20"
      "eu-north-1"   = "10.18.128.0/20"
    }
  }
}
