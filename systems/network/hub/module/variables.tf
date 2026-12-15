variable "name" {
  description = "Prefix of the resource names"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR of the hub VPC, at least a /22"
  type        = string
}

variable "azs" {
  description = "Availability zone suffixes of the region"
  type        = list(string)
  default     = ["a", "b", "c"]
}

variable "spokes" {
  description = "Spoke accounts of this region, keyed by account name"
  type = map(object({
    account_id  = string
    environment = string
    cidr        = string
  }))
}
