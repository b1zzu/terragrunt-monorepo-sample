data "aws_region" "current" {}

locals {
  azs = { for i, az in var.azs : az => i }

  # The last quarter of the VPC CIDR is kept for the transit gateway attachment subnets.
  attachment_cidr = cidrsubnet(var.vpc_cidr, 2, 3)
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = var.name }
}

# A quarter of the VPC CIDR per AZ, for the workloads.
resource "aws_subnet" "private" {
  for_each = local.azs

  vpc_id            = aws_vpc.this.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 2, each.value)
  availability_zone = "${data.aws_region.current.region}${each.key}"

  tags = { Name = "${var.name}-private-${each.key}" }
}

resource "aws_subnet" "attachment" {
  for_each = local.azs

  vpc_id            = aws_vpc.this.id
  cidr_block        = cidrsubnet(local.attachment_cidr, 6, each.value)
  availability_zone = "${data.aws_region.current.region}${each.key}"

  tags = { Name = "${var.name}-attachment-${each.key}" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "this" {
  transit_gateway_id = var.transit_gateway_id
  vpc_id             = aws_vpc.this.id
  subnet_ids         = [for subnet in aws_subnet.attachment : subnet.id]

  tags = { Name = var.name }
}

# Everything outside the VPC goes to the hub: the other spokes of the environment and the internet.
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block         = "0.0.0.0/0"
    transit_gateway_id = var.transit_gateway_id
  }

  tags = { Name = "${var.name}-private" }

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.this]
}

resource "aws_route_table_association" "private" {
  for_each = aws_subnet.private

  subnet_id      = each.value.id
  route_table_id = aws_route_table.private.id
}
