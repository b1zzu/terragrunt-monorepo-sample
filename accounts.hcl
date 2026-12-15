# The only place that holds account ids. The key is the account directory name, <account>-<environment>.
locals {
  accounts = {
    nethub-prod      = { id = "111111111111", environment = "prod" }
    orders-prod      = { id = "222222222222", environment = "prod" }
    payments-nonprod = { id = "333333333333", environment = "nonprod" }
  }
}
