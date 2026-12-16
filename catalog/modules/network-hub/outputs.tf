output "vpc_id" {
  value = aws_vpc.this.id
}

output "transit_gateway_id" {
  value = aws_ec2_transit_gateway.this.id
}

output "nat_public_ips" {
  value = [for eip in aws_eip.nat : eip.public_ip]
}
