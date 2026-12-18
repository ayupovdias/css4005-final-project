resource "aws_security_group" "alb" {
  name        = "${var.prefix}-alb"
  description = "Public ALB: only HTTP and HTTPS from the internet"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.prefix}-alb"
  }
}

resource "aws_security_group" "nodes" {
  name        = "${var.prefix}-k3s-nodes"
  description = "k3s server and agents in the private app subnets"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.prefix}-k3s-nodes"
  }
}

resource "aws_security_group" "db" {
  name        = "${var.prefix}-mysql"
  description = "Self-hosted MySQL primary and replica in the private db subnets"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.prefix}-mysql"
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_public" {
  for_each          = { http = 80, https = 443 }
  security_group_id = aws_security_group.alb.id
  description       = "${upper(each.key)} from the internet"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_nodes" {
  security_group_id            = aws_security_group.alb.id
  description                  = "ALB to Traefik ingress on the k3s nodes"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.nodes.id
}

resource "aws_vpc_security_group_ingress_rule" "nodes_from_alb" {
  security_group_id            = aws_security_group.nodes.id
  description                  = "Traefik ingress from the ALB only"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.alb.id
}

resource "aws_vpc_security_group_ingress_rule" "nodes_self" {
  security_group_id            = aws_security_group.nodes.id
  description                  = "k3s node to node: API 6443, kubelet 10250, flannel VXLAN 8472"
  ip_protocol                  = "-1"
  referenced_security_group_id = aws_security_group.nodes.id
}

resource "aws_vpc_security_group_egress_rule" "nodes_self" {
  security_group_id            = aws_security_group.nodes.id
  description                  = "k3s node to node traffic"
  ip_protocol                  = "-1"
  referenced_security_group_id = aws_security_group.nodes.id
}

resource "aws_vpc_security_group_egress_rule" "nodes_to_db" {
  security_group_id            = aws_security_group.nodes.id
  description                  = "App pods to MySQL"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = aws_security_group.db.id
}

resource "aws_vpc_security_group_egress_rule" "nodes_internet" {
  for_each          = { http = 80, https = 443 }
  security_group_id = aws_security_group.nodes.id
  description       = "${upper(each.key)} through the NAT to AWS APIs, ECR, registries and package mirrors"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "db_from_nodes" {
  security_group_id            = aws_security_group.db.id
  description                  = "MySQL from the app tier only"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = aws_security_group.nodes.id
}

resource "aws_vpc_security_group_ingress_rule" "db_replication" {
  security_group_id            = aws_security_group.db.id
  description                  = "MySQL replication between primary and replica"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = aws_security_group.db.id
}

resource "aws_vpc_security_group_egress_rule" "db_replication" {
  security_group_id            = aws_security_group.db.id
  description                  = "MySQL replication client to the other database node"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = aws_security_group.db.id
}

resource "aws_vpc_security_group_egress_rule" "db_internet" {
  for_each          = { http = 80, https = 443 }
  security_group_id = aws_security_group.db.id
  description       = "${upper(each.key)} through the NAT to Secrets Manager, S3, CloudWatch and package mirrors"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
  cidr_ipv4         = "0.0.0.0/0"
}
