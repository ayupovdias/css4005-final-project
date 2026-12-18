output "vpc_id" {
  value = aws_vpc.this.id
}

output "vpc_cidr" {
  value = aws_vpc.this.cidr_block
}

output "app_tier_cidr" {
  value = local.app_tier_cidr
}

output "db_tier_cidr" {
  value = local.db_tier_cidr
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "app_subnet_ids" {
  value = aws_subnet.app[*].id
}

output "db_subnet_ids" {
  value = aws_subnet.db[*].id
}

output "public_subnet_cidrs" {
  value = local.public_cidrs
}

output "app_subnet_cidrs" {
  value = local.app_cidrs
}

output "db_subnet_cidrs" {
  value = local.db_cidrs
}

output "nat_instance_id" {
  value = var.nat_mode == "instance" ? aws_instance.nat[0].id : null
}

output "nat_public_ip" {
  value = var.nat_mode == "instance" ? aws_instance.nat[0].public_ip : aws_eip.nat[0].public_ip
}

output "private_route_table_ids" {
  value = { for k, rt in aws_route_table.private : k => rt.id }
}

output "db_network_acl_id" {
  value = aws_network_acl.db.id
}

output "nat_ready" {
  value = join(",", [for r in aws_route.private_nat : r.id])
}
