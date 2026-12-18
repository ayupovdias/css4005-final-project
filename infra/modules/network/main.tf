locals {
  az_suffix     = [for az in var.azs : trimprefix(az, var.region)]
  app_tier_cidr = cidrsubnet(var.vpc_cidr, 7, 5)
  db_tier_cidr  = cidrsubnet(var.vpc_cidr, 7, 10)
  public_cidrs  = [for i, az in var.azs : cidrsubnet(var.vpc_cidr, 8, i)]
  app_cidrs     = [for i, az in var.azs : cidrsubnet(local.app_tier_cidr, 1, i)]
  db_cidrs      = [for i, az in var.azs : cidrsubnet(local.db_tier_cidr, 1, i)]

  db_nacl_ingress = concat(
    [for i, cidr in local.app_cidrs : { rule = 100 + i, cidr = cidr, from = 3306, to = 3306 }],
    [for i, cidr in local.db_cidrs : { rule = 110 + i, cidr = cidr, from = 3306, to = 3306 }],
    [{ rule = 200, cidr = "0.0.0.0/0", from = 1024, to = 65535 }],
  )

  db_nacl_egress = concat(
    [for i, cidr in local.app_cidrs : { rule = 100 + i, cidr = cidr, from = 1024, to = 65535 }],
    [for i, cidr in local.db_cidrs : { rule = 110 + i, cidr = cidr, from = 3306, to = 3306 }],
    [for i, cidr in local.db_cidrs : { rule = 120 + i, cidr = cidr, from = 1024, to = 65535 }],
    [{ rule = 200, cidr = "0.0.0.0/0", from = 443, to = 443 }],
    [{ rule = 210, cidr = "0.0.0.0/0", from = 80, to = 80 }],
  )
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.prefix}-vpc"
  }
}

resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.prefix}-default-closed"
  }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.prefix}-igw"
  }
}

resource "aws_subnet" "public" {
  count                   = length(var.azs)
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.public_cidrs[count.index]
  availability_zone       = var.azs[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.prefix}-public-${local.az_suffix[count.index]}"
    Tier = "public"
  }
}

resource "aws_subnet" "app" {
  count                   = length(var.azs)
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.app_cidrs[count.index]
  availability_zone       = var.azs[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.prefix}-app-${local.az_suffix[count.index]}"
    Tier = "app"
  }
}

resource "aws_subnet" "db" {
  count                   = length(var.azs)
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.db_cidrs[count.index]
  availability_zone       = var.azs[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.prefix}-db-${local.az_suffix[count.index]}"
    Tier = "db"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.prefix}-rt-public"
  }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  count          = length(var.azs)
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" {
  for_each = toset(["app", "db"])
  vpc_id   = aws_vpc.this.id

  tags = {
    Name = "${var.prefix}-rt-${each.key}"
  }
}

resource "aws_route" "private_nat" {
  for_each               = aws_route_table.private
  route_table_id         = each.value.id
  destination_cidr_block = "0.0.0.0/0"
  network_interface_id   = var.nat_mode == "instance" ? aws_instance.nat[0].primary_network_interface_id : null
  nat_gateway_id         = var.nat_mode == "gateway" ? aws_nat_gateway.this[0].id : null
}

resource "aws_route_table_association" "app" {
  count          = length(var.azs)
  subnet_id      = aws_subnet.app[count.index].id
  route_table_id = aws_route_table.private["app"].id
}

resource "aws_route_table_association" "db" {
  count          = length(var.azs)
  subnet_id      = aws_subnet.db[count.index].id
  route_table_id = aws_route_table.private["db"].id
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [for rt in aws_route_table.private : rt.id]

  tags = {
    Name = "${var.prefix}-s3-endpoint"
  }
}

resource "aws_security_group" "nat" {
  name        = "${var.prefix}-nat"
  description = "NAT instance for the private app and db subnets"
  vpc_id      = aws_vpc.this.id

  tags = {
    Name = "${var.prefix}-nat"
  }
}

resource "aws_vpc_security_group_ingress_rule" "nat" {
  for_each          = { http = 80, https = 443 }
  security_group_id = aws_security_group.nat.id
  description       = "${upper(each.key)} from private subnets to be forwarded"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
  cidr_ipv4         = var.vpc_cidr
}

resource "aws_vpc_security_group_egress_rule" "nat" {
  for_each          = { http = 80, https = 443 }
  security_group_id = aws_security_group.nat.id
  description       = "${upper(each.key)} to the internet for package mirrors, registries and AWS APIs"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_instance" "nat" {
  count                       = var.nat_mode == "instance" ? 1 : 0
  ami                         = var.ami_id
  instance_type               = var.nat_instance_type
  subnet_id                   = aws_subnet.public[0].id
  associate_public_ip_address = true
  source_dest_check           = false
  vpc_security_group_ids      = [aws_security_group.nat.id]
  iam_instance_profile        = var.nat_instance_profile
  user_data_base64            = base64gzip(templatefile("${path.module}/templates/nat.sh.tftpl", { vpc_cidr = var.vpc_cidr }))

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 8
    encrypted             = true
    delete_on_termination = true
    tags                  = merge(var.tags, { Name = "${var.prefix}-nat-root" })
  }

  tags = {
    Name = "${var.prefix}-nat"
    Role = "nat"
  }

  lifecycle {
    ignore_changes = [ami, user_data_base64]
  }
}

resource "aws_eip" "nat" {
  count  = var.nat_mode == "gateway" ? 1 : 0
  domain = "vpc"

  tags = {
    Name = "${var.prefix}-nat-eip"
  }
}

resource "aws_nat_gateway" "this" {
  count         = var.nat_mode == "gateway" ? 1 : 0
  allocation_id = aws_eip.nat[0].id
  subnet_id     = aws_subnet.public[0].id

  tags = {
    Name = "${var.prefix}-natgw"
  }

  depends_on = [aws_internet_gateway.this]
}

resource "aws_network_acl" "db" {
  vpc_id     = aws_vpc.this.id
  subnet_ids = aws_subnet.db[*].id

  tags = {
    Name = "${var.prefix}-nacl-db"
  }
}

resource "aws_network_acl_rule" "db_ingress" {
  for_each       = { for r in local.db_nacl_ingress : tostring(r.rule) => r }
  network_acl_id = aws_network_acl.db.id
  rule_number    = each.value.rule
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = each.value.cidr
  from_port      = each.value.from
  to_port        = each.value.to
}

resource "aws_network_acl_rule" "db_egress" {
  for_each       = { for r in local.db_nacl_egress : tostring(r.rule) => r }
  network_acl_id = aws_network_acl.db.id
  rule_number    = each.value.rule
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = each.value.cidr
  from_port      = each.value.from
  to_port        = each.value.to
}
