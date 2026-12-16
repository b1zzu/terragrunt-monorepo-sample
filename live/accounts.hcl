# The only place that holds account ids. The key is the account name,
# <team>-<environment>, from the path of its units: live/<team>/<environment>.
locals {
  environments = ["prod", "nonprod"]
  regions      = ["eu-central-1", "eu-north-1"]

  accounts = {
    nethub-prod      = { id = "100000000001", environment = "prod" }
    orders-prod      = { id = "100000000002", environment = "prod" }
    payments-prod    = { id = "100000000003", environment = "prod" }
    nethub-nonprod   = { id = "200000000001", environment = "nonprod" }
    orders-nonprod   = { id = "200000000002", environment = "nonprod" }
    payments-nonprod = { id = "200000000003", environment = "nonprod" }
  }
}
