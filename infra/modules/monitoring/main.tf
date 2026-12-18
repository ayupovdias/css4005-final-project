locals {
  log_groups = toset(["app", "ingress", "mysql", "system"])
  actions    = [aws_sns_topic.alerts.arn]
  alb        = var.alb_arn_suffix
  tg         = var.target_group_arn_suffix
  primary    = var.mysql_instance_ids["primary"]
  replica    = var.mysql_instance_ids["replica"]

  cpu_targets = merge(
    { agents = { dimensions = tomap({ AutoScalingGroupName = var.asg_name }), label = "k3s agents (group average)" } },
    { server = { dimensions = tomap({ InstanceId = var.server_instance_id }), label = "k3s server" } },
    { for k, id in var.mysql_instance_ids : "mysql-${k}" => { dimensions = tomap({ InstanceId = id }), label = "MySQL ${k}" } },
  )

  widgets = [
    {
      type   = "text"
      x      = 0
      y      = 0
      width  = 24
      height = 1
      properties = {
        markdown = "## ${var.prefix} · ${var.app_name} · CPU alarm ${var.alert_cpu_pct}% · 5xx alarm ${var.alert_5xx_per_min}/min"
      }
    },
    {
      type   = "metric"
      x      = 0
      y      = 1
      width  = 6
      height = 6
      properties = {
        title  = "ALB requests per minute"
        region = var.region
        view   = "timeSeries"
        stat   = "Sum"
        period = 60
        metrics = [
          ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", local.alb],
        ]
      }
    },
    {
      type   = "metric"
      x      = 6
      y      = 1
      width  = 6
      height = 6
      properties = {
        title  = "ALB 5xx per minute"
        region = var.region
        view   = "timeSeries"
        stat   = "Sum"
        period = 60
        metrics = [
          ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", local.alb],
          ["AWS/ApplicationELB", "HTTPCode_ELB_5XX_Count", "LoadBalancer", local.alb],
        ]
        annotations = { horizontal = [{ label = "alarm", value = var.alert_5xx_per_min }] }
      }
    },
    {
      type   = "metric"
      x      = 12
      y      = 1
      width  = 6
      height = 6
      properties = {
        title  = "ALB latency (seconds)"
        region = var.region
        view   = "timeSeries"
        period = 60
        metrics = [
          ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", local.alb, { stat = "p50", label = "p50" }],
          ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", local.alb, { stat = "p95", label = "p95" }],
        ]
      }
    },
    {
      type   = "metric"
      x      = 18
      y      = 1
      width  = 6
      height = 6
      properties = {
        title  = "Healthy and unhealthy targets"
        region = var.region
        view   = "timeSeries"
        stat   = "Maximum"
        period = 60
        metrics = [
          ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", local.tg, "LoadBalancer", local.alb],
          ["AWS/ApplicationELB", "UnHealthyHostCount", "TargetGroup", local.tg, "LoadBalancer", local.alb],
        ]
      }
    },
    {
      type   = "metric"
      x      = 0
      y      = 7
      width  = 8
      height = 6
      properties = {
        title  = "Node CPU %"
        region = var.region
        view   = "timeSeries"
        stat   = "Average"
        period = 300
        metrics = [
          ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", var.asg_name, { label = "agents (average)" }],
          ["AWS/EC2", "CPUUtilization", "InstanceId", var.server_instance_id, { label = "server" }],
        ]
        annotations = { horizontal = [{ label = "alarm", value = var.alert_cpu_pct }, { label = "scale out", value = var.node_cpu_target }] }
      }
    },
    {
      type   = "metric"
      x      = 8
      y      = 7
      width  = 8
      height = 6
      properties = {
        title  = "Node memory % (CloudWatch agent)"
        region = var.region
        view   = "timeSeries"
        period = 60
        metrics = [
          [{ expression = "SEARCH('{CWAgent,InstanceId} MetricName=\"mem_used_percent\"', 'Average', 60)", id = "mem", label = "" }],
        ]
      }
    },
    {
      type   = "metric"
      x      = 16
      y      = 7
      width  = 8
      height = 6
      properties = {
        title  = "Agent group size"
        region = var.region
        view   = "timeSeries"
        stat   = "Maximum"
        period = 60
        metrics = [
          ["AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", var.asg_name],
          ["AWS/AutoScaling", "GroupDesiredCapacity", "AutoScalingGroupName", var.asg_name],
        ]
      }
    },
    {
      type   = "metric"
      x      = 0
      y      = 13
      width  = 6
      height = 6
      properties = {
        title  = "MySQL replication lag (s)"
        region = var.region
        view   = "timeSeries"
        stat   = "Maximum"
        period = 60
        metrics = [
          [var.metrics_namespace, "ReplicationLagSeconds", "InstanceId", local.replica, { label = "replica" }],
        ]
        annotations = { horizontal = [{ label = "alarm", value = 60 }] }
      }
    },
    {
      type   = "metric"
      x      = 6
      y      = 13
      width  = 6
      height = 6
      properties = {
        title  = "MySQL connections"
        region = var.region
        view   = "timeSeries"
        stat   = "Maximum"
        period = 60
        metrics = [
          [var.metrics_namespace, "ThreadsConnected", "InstanceId", local.primary, { label = "primary" }],
          [var.metrics_namespace, "ThreadsConnected", "InstanceId", local.replica, { label = "replica" }],
        ]
      }
    },
    {
      type   = "metric"
      x      = 12
      y      = 13
      width  = 6
      height = 6
      properties = {
        title  = "MySQL data disk used %"
        region = var.region
        view   = "timeSeries"
        stat   = "Maximum"
        period = 300
        metrics = [
          ["CWAgent", "disk_used_percent", "InstanceId", local.primary, "path", "/var/lib/mysql", "fstype", "ext4", { label = "primary" }],
          ["CWAgent", "disk_used_percent", "InstanceId", local.replica, "path", "/var/lib/mysql", "fstype", "ext4", { label = "replica" }],
        ]
      }
    },
    {
      type   = "metric"
      x      = 18
      y      = 13
      width  = 6
      height = 6
      properties = {
        title  = "MySQL CPU %"
        region = var.region
        view   = "timeSeries"
        stat   = "Average"
        period = 300
        metrics = [
          ["AWS/EC2", "CPUUtilization", "InstanceId", local.primary, { label = "primary" }],
          ["AWS/EC2", "CPUUtilization", "InstanceId", local.replica, { label = "replica" }],
        ]
      }
    },
    {
      type   = "log"
      x      = 0
      y      = 19
      width  = 24
      height = 6
      properties = {
        title  = "Latest app requests"
        region = var.region
        view   = "table"
        query  = "SOURCE '${aws_cloudwatch_log_group.this["app"].name}' | fields @timestamp, request_id, method, path, status, duration_ms, kubernetes.pod_name | filter msg = 'request' | sort @timestamp desc | limit 20"
      }
    },
  ]
}

resource "aws_cloudwatch_log_group" "this" {
  for_each          = local.log_groups
  name              = "/${var.prefix}/${each.key}"
  retention_in_days = var.log_retention_days
}

resource "aws_sns_topic" "alerts" {
  name = "${var.prefix}-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_metric_alarm" "cpu" {
  for_each            = local.cpu_targets
  alarm_name          = "${var.prefix}-cpu-${each.key}"
  alarm_description   = "CPU above ${var.alert_cpu_pct}% on ${each.value.label}"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = each.value.dimensions
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 1
  threshold           = var.alert_cpu_pct
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.actions
  ok_actions          = local.actions
}

resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "${var.prefix}-alb-5xx"
  alarm_description   = "More than ${var.alert_5xx_per_min} HTTP 5xx responses per minute (targets and load balancer)"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  threshold           = var.alert_5xx_per_min
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.actions
  ok_actions          = local.actions

  metric_query {
    id          = "total"
    expression  = "FILL(target, 0) + FILL(elb, 0)"
    label       = "5xx per minute"
    return_data = true
  }

  metric_query {
    id = "target"

    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_Target_5XX_Count"
      period      = 60
      stat        = "Sum"
      dimensions  = { LoadBalancer = local.alb }
    }
  }

  metric_query {
    id = "elb"

    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_ELB_5XX_Count"
      period      = 60
      stat        = "Sum"
      dimensions  = { LoadBalancer = local.alb }
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "unhealthy_targets" {
  alarm_name          = "${var.prefix}-alb-unhealthy-targets"
  alarm_description   = "At least one k3s node fails the /readyz health check"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "UnHealthyHostCount"
  dimensions          = { LoadBalancer = local.alb, TargetGroup = local.tg }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.actions
  ok_actions          = local.actions
}

resource "aws_cloudwatch_metric_alarm" "latency_p95" {
  alarm_name          = "${var.prefix}-alb-p95-latency"
  alarm_description   = "p95 response time above ${var.latency_p95_seconds} s for 3 minutes"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "TargetResponseTime"
  dimensions          = { LoadBalancer = local.alb }
  extended_statistic  = "p95"
  period              = 60
  evaluation_periods  = 3
  threshold           = var.latency_p95_seconds
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.actions
  ok_actions          = local.actions
}

resource "aws_cloudwatch_metric_alarm" "replication_lag" {
  alarm_name          = "${var.prefix}-mysql-replication-lag"
  alarm_description   = "Replica is more than 60 s behind, or replication stopped (no data = alarm)"
  namespace           = var.metrics_namespace
  metric_name         = "ReplicationLagSeconds"
  dimensions          = { InstanceId = local.replica }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 60
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = local.actions
  ok_actions          = local.actions
}

resource "aws_cloudwatch_metric_alarm" "mysql_disk" {
  for_each            = var.mysql_instance_ids
  alarm_name          = "${var.prefix}-mysql-${each.key}-disk"
  alarm_description   = "MySQL data disk of the ${each.key} is more than 80% full"
  namespace           = "CWAgent"
  metric_name         = "disk_used_percent"
  dimensions          = { InstanceId = each.value, path = "/var/lib/mysql", fstype = "ext4" }
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.actions
  ok_actions          = local.actions
}

resource "aws_cloudwatch_dashboard" "this" {
  dashboard_name = "${var.prefix}-platform"
  dashboard_body = jsonencode({ widgets = local.widgets })
}

resource "aws_cloudwatch_query_definition" "follow_request" {
  name            = "${var.prefix}/follow-request-id"
  log_group_names = [aws_cloudwatch_log_group.this["ingress"].name, aws_cloudwatch_log_group.this["app"].name]

  query_string = <<-EOT
    fields @timestamp, @log, request_id, `request_X-Amzn-Trace-Id`, RequestMethod, RequestPath, DownstreamStatus, Duration, method, path, status, duration_ms, kubernetes.pod_name
    | filter request_id like "PASTE_REQUEST_ID" or `request_X-Amzn-Trace-Id` like "PASTE_REQUEST_ID"
    | sort @timestamp asc
  EOT
}

resource "aws_cloudwatch_query_definition" "app_errors" {
  name            = "${var.prefix}/app-5xx"
  log_group_names = [aws_cloudwatch_log_group.this["app"].name]

  query_string = <<-EOT
    fields @timestamp, request_id, method, path, status, duration_ms, kubernetes.pod_name
    | filter status >= 500
    | sort @timestamp desc
    | limit 50
  EOT
}

resource "aws_cloudwatch_query_definition" "slow_requests" {
  name            = "${var.prefix}/slow-requests"
  log_group_names = [aws_cloudwatch_log_group.this["app"].name]

  query_string = <<-EOT
    fields @timestamp, request_id, method, path, status, duration_ms
    | filter duration_ms > 500
    | sort duration_ms desc
    | limit 50
  EOT
}

resource "aws_cloudwatch_query_definition" "mysql_errors" {
  name            = "${var.prefix}/mysql-errors"
  log_group_names = [aws_cloudwatch_log_group.this["mysql"].name]

  query_string = <<-EOT
    fields @timestamp, @logStream, @message
    | filter @message like /ERROR|Warning/
    | sort @timestamp desc
    | limit 50
  EOT
}

resource "aws_budgets_budget" "monthly" {
  name         = "${var.prefix}-monthly"
  budget_type  = "COST"
  limit_amount = format("%.1f", var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  dynamic "notification" {
    for_each = [50, 80, 100]

    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.alert_email]
    }
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.alert_email]
  }
}
