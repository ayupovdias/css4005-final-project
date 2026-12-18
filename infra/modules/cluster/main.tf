locals {
  common_scripts = {
    "/usr/local/sbin/platform-lib"  = "platform-lib.sh"
    "/usr/local/sbin/k3s-bootstrap" = "k3s-bootstrap.sh"
  }

  server_scripts = {
    "/usr/local/sbin/platform-sync-secrets"   = "platform-sync-secrets.sh"
    "/usr/local/sbin/platform-ecr-secret"     = "platform-ecr-secret.sh"
    "/usr/local/sbin/platform-apply"          = "platform-apply.sh"
    "/usr/local/sbin/platform-deploy"         = "platform-deploy.sh"
    "/usr/local/sbin/platform-rollback"       = "platform-rollback.sh"
    "/usr/local/sbin/platform-initial-deploy" = "platform-initial-deploy.sh"
    "/usr/local/sbin/platform-switch-db"      = "platform-switch-db.sh"
    "/usr/local/sbin/platform-node-cleanup"   = "platform-node-cleanup.sh"
    "/usr/local/sbin/platform-db-role-check"  = "platform-db-role-check.sh"
  }

  server_configs = {
    "/opt/platform/units/platform-ecr-secret.service"   = "files/units/platform-ecr-secret.service"
    "/opt/platform/units/platform-ecr-secret.timer"     = "files/units/platform-ecr-secret.timer"
    "/opt/platform/units/platform-sync-secrets.service" = "files/units/platform-sync-secrets.service"
    "/opt/platform/units/platform-sync-secrets.timer"   = "files/units/platform-sync-secrets.timer"
    "/opt/platform/units/platform-node-cleanup.service" = "files/units/platform-node-cleanup.service"
    "/opt/platform/units/platform-node-cleanup.timer"   = "files/units/platform-node-cleanup.timer"
    "/opt/platform/jobs/db-role-check.yaml"             = "files/jobs/db-role-check.yaml"
  }

  common_files = merge(
    { for path, name in local.common_scripts : path => { content = file("${path.module}/files/${name}"), mode = "0755" } },
    { "/opt/platform/cwagent.json" = { content = file("${path.module}/files/cwagent.json"), mode = "0644" } },
  )

  server_files = merge(
    local.common_files,
    { for path, name in local.server_scripts : path => { content = file("${path.module}/files/${name}"), mode = "0755" } },
    { for path, name in local.server_configs : path => { content = file("${path.module}/${name}"), mode = "0644" } },
  )

  common_env = {
    PREFIX            = var.prefix
    REGION            = var.region
    SERVER_IP         = var.server_ip
    K3S_CHANNEL       = var.k3s_channel
    PARAM_K3S_VERSION = aws_ssm_parameter.k3s_version.name
    SECRET_K3S_TOKEN  = var.secret_arns["k3s_token"]
    LOG_GROUP_SYSTEM  = var.log_group_system
    EGRESS_ROUTES     = var.nat_ready
  }

  server_env = merge(local.common_env, {
    NODE_ROLE               = "server"
    BUCKET                  = var.bucket_name
    ECR_REPOSITORY_URL      = var.ecr_repository_url
    ECR_REPOSITORY_NAME     = var.ecr_repository_name
    ECR_REGISTRY            = split("/", var.ecr_repository_url)[0]
    APP_NAMESPACE           = var.app_namespace
    APP_NAME                = var.app_name
    DB_NAME                 = var.db_name
    DB_PRIMARY_IP           = var.db_primary_ip
    DB_REPLICA_IP           = var.db_replica_ip
    VPC_CIDR                = var.vpc_cidr
    HPA_CPU_TARGET          = tostring(var.hpa_cpu_target)
    HPA_MIN_REPLICAS        = tostring(var.hpa_min_replicas)
    HPA_MAX_REPLICAS        = tostring(var.hpa_max_replicas)
    PASSWORD_MIN_LENGTH     = tostring(var.password_min_length)
    PASSWORD_REQUIRE_SYMBOL = tostring(var.password_require_symbol)
    PRESIGN_EXPIRES         = tostring(var.presign_expires)
    GRAFANA_NODE_PORT       = tostring(var.grafana_node_port)
    LOG_GROUP_APP           = var.log_group_app
    LOG_GROUP_INGRESS       = var.log_group_ingress
    PARAM_IMAGE_TAG         = aws_ssm_parameter.image_tag.name
    PARAM_DB_HOST           = aws_ssm_parameter.db_host.name
    SECRET_APP_KEY          = var.secret_arns["secret_key"]
    SECRET_DB_APP_RW        = var.secret_arns["app_rw"]
    SECRET_DB_APP_RO        = var.secret_arns["app_ro"]
    SECRET_GRAFANA          = var.secret_arns["grafana"]
    MANIFEST_COUNT          = tostring(var.manifest_count)
  })

  agent_env = merge(local.common_env, {
    NODE_ROLE = "agent"
  })

  node_tags = merge(var.tags, { Name = "${var.prefix}-k3s-agent", Role = "k3s-agent" })
}

resource "aws_ssm_parameter" "image_tag" {
  name        = "/${var.prefix}/app/image_tag"
  description = "Last image tag that passed the rollout (written by the deploy script)"
  type        = "String"
  value       = "none"

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_ssm_parameter" "db_host" {
  name        = "/${var.prefix}/app/db_host"
  description = "MySQL host the app uses (changed by the failover drill)"
  type        = "String"
  value       = var.db_primary_ip

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_ssm_parameter" "k3s_version" {
  name        = "/${var.prefix}/k3s/version"
  description = "Exact k3s version of the server, agents install the same one"
  type        = "String"
  value       = "pending"

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_instance" "server" {
  ami                    = var.ami_id
  instance_type          = var.server_instance_type
  subnet_id              = var.app_subnet_ids[0]
  private_ip             = var.server_ip
  vpc_security_group_ids = [var.security_group_id]
  iam_instance_profile   = var.server_instance_profile

  user_data_base64 = base64gzip(templatefile("${path.module}/templates/userdata.sh.tftpl", {
    env       = local.server_env
    files     = local.server_files
    bootstrap = "/usr/local/sbin/k3s-bootstrap"
  }))

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    encrypted             = true
    delete_on_termination = true
    tags                  = merge(var.tags, { Name = "${var.prefix}-k3s-server-root" })
  }

  tags = {
    Name = "${var.prefix}-k3s-server"
    Role = "k3s-server"
  }

  lifecycle {
    ignore_changes = [ami, user_data_base64]
  }
}

resource "aws_launch_template" "agent" {
  name                   = "${var.prefix}-k3s-agent"
  description            = "k3s agent nodes, join the server at boot with the token from Secrets Manager"
  image_id               = var.ami_id
  instance_type          = var.agent_instance_type
  vpc_security_group_ids = [var.security_group_id]
  update_default_version = true

  user_data = base64gzip(templatefile("${path.module}/templates/userdata.sh.tftpl", {
    env       = local.agent_env
    files     = local.common_files
    bootstrap = "/usr/local/sbin/k3s-bootstrap"
  }))

  iam_instance_profile {
    name = var.agent_instance_profile
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  block_device_mappings {
    device_name = var.root_device_name

    ebs {
      volume_type           = "gp3"
      volume_size           = var.root_volume_size
      encrypted             = true
      delete_on_termination = true
    }
  }

  monitoring {
    enabled = false
  }

  tag_specifications {
    resource_type = "instance"
    tags          = local.node_tags
  }

  tag_specifications {
    resource_type = "volume"
    tags          = merge(local.node_tags, { Name = "${var.prefix}-k3s-agent-root" })
  }

  lifecycle {
    ignore_changes = [image_id]
  }
}

resource "aws_autoscaling_group" "agents" {
  name                      = "${var.prefix}-k3s-agents"
  min_size                  = var.agent_min_size
  max_size                  = var.agent_max_size
  desired_capacity          = var.agent_min_size
  vpc_zone_identifier       = var.app_subnet_ids
  health_check_type         = "EC2"
  health_check_grace_period = 300
  default_instance_warmup   = 300
  target_group_arns         = [var.target_group_arn]
  enabled_metrics           = ["GroupDesiredCapacity", "GroupInServiceInstances", "GroupMinSize", "GroupMaxSize", "GroupTotalInstances"]

  launch_template {
    id      = aws_launch_template.agent.id
    version = aws_launch_template.agent.latest_version
  }

  instance_refresh {
    strategy = "Rolling"

    preferences {
      min_healthy_percentage = 50
    }
  }

  dynamic "tag" {
    for_each = local.node_tags

    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  lifecycle {
    ignore_changes = [desired_capacity]
  }

  depends_on = [aws_instance.server]
}

resource "aws_autoscaling_policy" "agents_cpu" {
  name                      = "${var.prefix}-agents-cpu-target"
  autoscaling_group_name    = aws_autoscaling_group.agents.name
  policy_type               = "TargetTrackingScaling"
  estimated_instance_warmup = 300

  target_tracking_configuration {
    target_value     = var.node_cpu_target
    disable_scale_in = false

    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
  }
}
