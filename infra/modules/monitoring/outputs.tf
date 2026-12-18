output "log_groups" {
  value = { for k, g in aws_cloudwatch_log_group.this : k => g.name }
}

output "sns_topic_arn" {
  value = aws_sns_topic.alerts.arn
}

output "dashboard_name" {
  value = aws_cloudwatch_dashboard.this.dashboard_name
}

output "alarm_names" {
  value = concat(
    [for a in aws_cloudwatch_metric_alarm.cpu : a.alarm_name],
    [for a in aws_cloudwatch_metric_alarm.mysql_disk : a.alarm_name],
    [
      aws_cloudwatch_metric_alarm.alb_5xx.alarm_name,
      aws_cloudwatch_metric_alarm.unhealthy_targets.alarm_name,
      aws_cloudwatch_metric_alarm.latency_p95.alarm_name,
      aws_cloudwatch_metric_alarm.replication_lag.alarm_name,
    ],
  )
}

output "budget_name" {
  value = aws_budgets_budget.monthly.name
}
