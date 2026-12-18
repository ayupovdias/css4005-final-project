locals {
  nodes = {
    primary = { az = var.azs[0], subnet_id = var.subnet_ids[0], ip = var.primary_ip, server_id = 1 }
    replica = { az = var.azs[1], subnet_id = var.subnet_ids[1], ip = var.replica_ip, server_id = 2 }
  }

  scripts = {
    "/usr/local/sbin/platform-lib"        = "platform-lib.sh"
    "/usr/local/sbin/mysql-bootstrap"     = "mysql-bootstrap.sh"
    "/usr/local/sbin/mysql-make-replica"  = "mysql-make-replica.sh"
    "/usr/local/sbin/mysql-promote"       = "mysql-promote.sh"
    "/usr/local/sbin/mysql-backup"        = "mysql-backup.sh"
    "/usr/local/sbin/mysql-metrics"       = "mysql-metrics.sh"
    "/usr/local/sbin/mysql-restore-test"  = "mysql-restore-test.sh"
    "/usr/local/sbin/mysql-policy-check"  = "mysql-policy-check.sh"
    "/usr/local/sbin/mysql-rotate-app-rw" = "mysql-rotate-app-rw.sh"
  }

  configs = {
    "/opt/platform/mysql.cnf"                   = "files/mysql.cnf"
    "/opt/platform/cwagent.json"                = "files/cwagent.json"
    "/opt/platform/units/mysql-backup.service"  = "files/units/mysql-backup.service"
    "/opt/platform/units/mysql-backup.timer"    = "files/units/mysql-backup.timer"
    "/opt/platform/units/mysql-metrics.service" = "files/units/mysql-metrics.service"
    "/opt/platform/units/mysql-metrics.timer"   = "files/units/mysql-metrics.timer"
    "/opt/platform/sql/policy.sql"              = "sql/policy.sql"
    "/opt/platform/sql/roles.sql"               = "sql/roles.sql"
    "/opt/platform/sql/schema.sql"              = "sql/schema.sql"
  }

  files = merge(
    { for dest, name in local.scripts : dest => { content = file("${path.module}/files/${name}"), mode = "0755" } },
    { for dest, name in local.configs : dest => { content = file("${path.module}/${name}"), mode = "0644" } },
  )

  common_env = {
    PREFIX                  = var.prefix
    REGION                  = var.region
    BUCKET                  = var.bucket_name
    DB_NAME                 = var.db_name
    PRIMARY_IP              = var.primary_ip
    REPLICA_IP              = var.replica_ip
    APP_HOST                = var.app_host_mask
    DB_HOST_MASK            = var.db_host_mask
    PASSWORD_MIN_LENGTH     = tostring(var.password_min_length)
    PASSWORD_REQUIRE_SYMBOL = tostring(var.password_require_symbol)
    RTO_MINUTES             = tostring(var.rto_minutes)
    BACKUP_ON_CALENDAR      = var.backup_on_calendar
    METRICS_NAMESPACE       = var.metrics_namespace
    LOG_GROUP_MYSQL         = var.log_group_mysql
    LOG_GROUP_SYSTEM        = var.log_group_system
    SECRET_DB_ADMIN         = var.secret_arns["admin"]
    SECRET_DB_APP_RW        = var.secret_arns["app_rw"]
    SECRET_DB_APP_RO        = var.secret_arns["app_ro"]
    SECRET_DB_REPL          = var.secret_arns["repl"]
    EGRESS_ROUTES           = var.nat_ready
  }
}

resource "aws_ebs_volume" "data" {
  for_each          = local.nodes
  availability_zone = each.value.az
  size              = var.data_volume_size
  type              = "gp3"
  encrypted         = true

  tags = {
    Name     = "${var.prefix}-mysql-${each.key}-data"
    Role     = "mysql-${each.key}"
    Snapshot = var.snapshot_tag_value
  }
}

resource "aws_instance" "mysql" {
  for_each               = local.nodes
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = each.value.subnet_id
  private_ip             = each.value.ip
  vpc_security_group_ids = [var.security_group_id]
  iam_instance_profile   = var.instance_profile

  user_data_base64 = base64gzip(templatefile("${path.module}/templates/userdata.sh.tftpl", {
    env = merge(local.common_env, {
      ROLE           = each.key
      SERVER_ID      = tostring(each.value.server_id)
      DATA_VOLUME_ID = aws_ebs_volume.data[each.key].id
    })
    files     = local.files
    bootstrap = "/usr/local/sbin/mysql-bootstrap"
  }))

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    encrypted             = true
    delete_on_termination = true
    tags                  = merge(var.tags, { Name = "${var.prefix}-mysql-${each.key}-root" })
  }

  tags = {
    Name = "${var.prefix}-mysql-${each.key}"
    Role = "mysql-${each.key}"
  }

  lifecycle {
    ignore_changes = [ami, user_data_base64]
  }
}

resource "aws_volume_attachment" "data" {
  for_each                       = local.nodes
  device_name                    = "/dev/sdf"
  volume_id                      = aws_ebs_volume.data[each.key].id
  instance_id                    = aws_instance.mysql[each.key].id
  stop_instance_before_detaching = true
}
