output "vpc_id" {
  value = aws_vpc.this.id
}

output "transit_gateway_ids" {
  description = "Transit gateway of each environment"
  value       = { for env, tgw in aws_ec2_transit_gateway.this : env => tgw.id }
}

output "nat_public_ips" {
  value = [for eip in aws_eip.nat : eip.public_ip]
}
