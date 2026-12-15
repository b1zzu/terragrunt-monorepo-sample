data "aws_region" "current" {}

locals {
  azs          = { for i, az in var.azs : az => i }
  environments = toset([for spoke in var.spokes : spoke.environment])
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = var.name }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = { Name = var.name }
}

# /26 per AZ from the start of the VPC CIDR: NAT gateways and internet-facing load balancers.
resource "aws_subnet" "public" {
  for_each = local.azs

  vpc_id            = aws_vpc.this.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, each.value)
  availability_zone = "${data.aws_region.current.region}${each.key}"

  tags = { Name = "${var.name}-public-${each.key}" }
}

# /28 per AZ from the end of the VPC CIDR: network interfaces of the transit gateway attachments.
resource "aws_subnet" "attachment" {
  for_each = local.azs

  vpc_id            = aws_vpc.this.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 6, 63 - each.value)
  availability_zone = "${data.aws_region.current.region}${each.key}"

  tags = { Name = "${var.name}-attachment-${each.key}" }
}

resource "aws_eip" "nat" {
  for_each = local.azs

  domain = "vpc"

  tags = { Name = "${var.name}-nat-${each.key}" }
}

resource "aws_nat_gateway" "this" {
  for_each = local.azs

  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.public[each.key].id

  tags = { Name = "${var.name}-${each.key}" }

  depends_on = [aws_internet_gateway.this]
}

# One transit gateway per environment, so prod and nonprod spokes cannot reach each other.
resource "aws_ec2_transit_gateway" "this" {
  for_each = local.environments

  description                     = "${var.name} ${each.key}"
  auto_accept_shared_attachments  = "enable"
  default_route_table_association = "enable"
  default_route_table_propagation = "enable"
  dns_support                     = "enable"

  tags = { Name = "${var.name}-${each.key}" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "this" {
  for_each = aws_ec2_transit_gateway.this

  transit_gateway_id = each.value.id
  vpc_id             = aws_vpc.this.id
  subnet_ids         = [for subnet in aws_subnet.attachment : subnet.id]

  tags = { Name = "${var.name}-${each.key}" }
}

# Central egress: the spokes reach the internet through the NAT gateways of the hub.
resource "aws_ec2_transit_gateway_route" "default" {
  for_each = aws_ec2_transit_gateway.this

  destination_cidr_block         = "0.0.0.0/0"
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.this[each.key].id
  transit_gateway_route_table_id = each.value.association_default_route_table_id
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  # Return traffic of the NAT gateways to the spokes.
  dynamic "route" {
    for_each = var.spokes
    content {
      cidr_block         = route.value.cidr
      transit_gateway_id = aws_ec2_transit_gateway.this[route.value.environment].id
    }
  }

  tags = { Name = "${var.name}-public" }

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.this]
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# Per AZ, so traffic from the spokes leaves through the NAT gateway of its own AZ.
resource "aws_route_table" "attachment" {
  for_each = local.azs

  vpc_id = aws_vpc.this.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.this[each.key].id
  }

  tags = { Name = "${var.name}-attachment-${each.key}" }
}

resource "aws_route_table_association" "attachment" {
  for_each = aws_subnet.attachment

  subnet_id      = each.value.id
  route_table_id = aws_route_table.attachment[each.key].id
}

# Shares each transit gateway with the spokes of its environment. Requires resource sharing within the
# AWS Organization, so the spokes need no accepter.
resource "aws_ram_resource_share" "this" {
  for_each = aws_ec2_transit_gateway.this

  name                      = "${var.name}-${each.key}-tgw"
  allow_external_principals = false
}

resource "aws_ram_resource_association" "this" {
  for_each = aws_ec2_transit_gateway.this

  resource_arn       = each.value.arn
  resource_share_arn = aws_ram_resource_share.this[each.key].arn
}

resource "aws_ram_principal_association" "this" {
  for_each = var.spokes

  principal          = each.value.account_id
  resource_share_arn = aws_ram_resource_share.this[each.value.environment].arn
}
