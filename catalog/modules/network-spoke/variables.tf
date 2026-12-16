variable "name" {
  description = "Prefix of the resource names"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR of the spoke VPC, at least a /20"
  type        = string
}

variable "azs" {
  description = "Availability zone suffixes of the region"
  type        = list(string)
  default     = ["a", "b", "c"]
}

variable "transit_gateway_id" {
  description = "Transit gateway of the hub, shared with this account"
  type        = string
}
