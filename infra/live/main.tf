data "aws_caller_identity" "current" {}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_ecr_repository" "app" {
  name = "${var.prefix}/${var.app_name}"
}

locals {
  account_id        = data.aws_caller_identity.current.account_id
  bucket_name       = "${var.prefix}-data-${local.account_id}"
  metrics_namespace = "${var.prefix}/MySQL"
  snapshot_tag      = "${var.prefix}-mysql-data"
  server_ip         = cidrhost(module.network.app_subnet_cidrs[0], 10)
  db_primary_ip     = cidrhost(module.network.db_subnet_cidrs[0], 10)
  db_replica_ip     = cidrhost(module.network.db_subnet_cidrs[1], 10)
  app_host_mask     = "${cidrhost(module.network.app_tier_cidr, 0)}/${cidrnetmask(module.network.app_tier_cidr)}"
  db_host_mask      = "${cidrhost(module.network.db_tier_cidr, 0)}/${cidrnetmask(module.network.db_tier_cidr)}"

  tags = {
    Project   = var.prefix
    Owner     = var.owner
    StudentId = var.student_id
    Theme     = var.theme
    Course    = "CSS4005"
    ManagedBy = "terraform"
    Stack     = "live"
  }
}

check "snapshot_schedule_meets_rpo" {
  assert {
    condition     = var.snapshot_interval_hours < var.rpo_hours
    error_message = "The snapshot interval must be shorter than the RPO."
  }
}

module "secrets" {
  source                  = "../modules/secrets"
  prefix                  = var.prefix
  password_min_length     = var.password_min_length
  password_require_symbol = var.password_require_symbol
}

module "iam" {
  source             = "../modules/iam"
  prefix             = var.prefix
  region             = var.region
  account_id         = local.account_id
  bucket_name        = local.bucket_name
  ecr_repository_arn = data.aws_ecr_repository.app.arn
  secret_arns        = module.secrets.arns
  metrics_namespace  = local.metrics_namespace
}

module "network" {
  source               = "../modules/network"
  prefix               = var.prefix
  region               = var.region
  vpc_cidr             = var.vpc_cidr
  azs                  = var.azs
  nat_mode             = var.nat_mode
  nat_instance_type    = var.nat_instance_type
  ami_id               = data.aws_ami.ubuntu.id
  nat_instance_profile = module.iam.instance_profiles["nat"]
  tags                 = local.tags
}

module "security" {
  source = "../modules/security"
  prefix = var.prefix
  vpc_id = module.network.vpc_id
}

module "storage" {
  source                  = "../modules/storage"
  prefix                  = var.prefix
  bucket_name             = local.bucket_name
  backup_retention_days   = var.backup_retention_days
  snapshot_interval_hours = var.snapshot_interval_hours
  snapshot_tag_value      = local.snapshot_tag
  dlm_role_arn            = module.iam.dlm_role_arn
  manifests_dir           = "${path.root}/../../k8s"
  log_retention_days      = var.log_retention_days
}

module "loadbalancer" {
  source             = "../modules/loadbalancer"
  prefix             = var.prefix
  app_name           = var.app_name
  vpc_id             = module.network.vpc_id
  public_subnet_ids  = module.network.public_subnet_ids
  security_group_id  = module.security.alb_sg_id
  access_logs_bucket = module.storage.alb_logs_bucket
}

module "database" {
  source                  = "../modules/database"
  prefix                  = var.prefix
  region                  = var.region
  azs                     = var.azs
  subnet_ids              = module.network.db_subnet_ids
  primary_ip              = local.db_primary_ip
  replica_ip              = local.db_replica_ip
  app_host_mask           = local.app_host_mask
  db_host_mask            = local.db_host_mask
  ami_id                  = data.aws_ami.ubuntu.id
  instance_type           = var.db_instance_type
  security_group_id       = module.security.db_sg_id
  instance_profile        = module.iam.instance_profiles["mysql"]
  bucket_name             = module.storage.bucket_name
  db_name                 = var.db_name
  password_min_length     = var.password_min_length
  password_require_symbol = var.password_require_symbol
  rto_minutes             = var.rto_minutes
  backup_on_calendar      = var.logical_backup_schedule
  snapshot_tag_value      = local.snapshot_tag
  metrics_namespace       = local.metrics_namespace
  log_group_mysql         = module.monitoring.log_groups["mysql"]
  log_group_system        = module.monitoring.log_groups["system"]
  secret_arns             = module.secrets.arns
  tags                    = local.tags
  nat_ready               = module.network.nat_ready
}

module "cluster" {
  source                  = "../modules/cluster"
  prefix                  = var.prefix
  region                  = var.region
  ami_id                  = data.aws_ami.ubuntu.id
  root_device_name        = data.aws_ami.ubuntu.root_device_name
  server_instance_type    = var.server_instance_type
  agent_instance_type     = var.agent_instance_type
  app_subnet_ids          = module.network.app_subnet_ids
  server_ip               = local.server_ip
  security_group_id       = module.security.nodes_sg_id
  server_instance_profile = module.iam.instance_profiles["k3s-server"]
  agent_instance_profile  = module.iam.instance_profiles["k3s-agent"]
  target_group_arn        = module.loadbalancer.target_group_arn
  agent_min_size          = var.agent_min_size
  agent_max_size          = var.agent_max_size
  node_cpu_target         = var.node_cpu_target
  k3s_channel             = var.k3s_channel
  bucket_name             = module.storage.bucket_name
  ecr_repository_url      = data.aws_ecr_repository.app.repository_url
  ecr_repository_name     = data.aws_ecr_repository.app.name
  secret_arns             = module.secrets.arns
  db_primary_ip           = local.db_primary_ip
  db_replica_ip           = local.db_replica_ip
  db_name                 = var.db_name
  app_namespace           = var.namespace
  app_name                = var.app_name
  vpc_cidr                = var.vpc_cidr
  hpa_cpu_target          = var.hpa_cpu_target
  password_min_length     = var.password_min_length
  password_require_symbol = var.password_require_symbol
  log_group_app           = module.monitoring.log_groups["app"]
  log_group_ingress       = module.monitoring.log_groups["ingress"]
  log_group_system        = module.monitoring.log_groups["system"]
  manifest_count          = module.storage.manifest_count
  tags                    = local.tags
  nat_ready               = module.network.nat_ready
}

module "monitoring" {
  source                  = "../modules/monitoring"
  prefix                  = var.prefix
  region                  = var.region
  app_name                = var.app_name
  alert_email             = var.alert_email
  alert_cpu_pct           = var.alert_cpu_pct
  alert_5xx_per_min       = var.alert_5xx_per_min
  node_cpu_target         = var.node_cpu_target
  monthly_budget_usd      = var.monthly_budget_usd
  log_retention_days      = var.log_retention_days
  metrics_namespace       = local.metrics_namespace
  asg_name                = module.cluster.asg_name
  server_instance_id      = module.cluster.server_instance_id
  mysql_instance_ids      = module.database.instance_ids
  alb_arn_suffix          = module.loadbalancer.arn_suffix
  target_group_arn_suffix = module.loadbalancer.target_group_arn_suffix
}
