output "app_url" {
  value = "https://${module.loadbalancer.dns_name}"
}

output "alb_dns_name" {
  value = module.loadbalancer.dns_name
}

output "vpc_id" {
  value = module.network.vpc_id
}

output "subnets" {
  value = {
    public = module.network.public_subnet_cidrs
    app    = module.network.app_subnet_cidrs
    db     = module.network.db_subnet_cidrs
  }
}

output "k3s_server_instance_id" {
  value = module.cluster.server_instance_id
}

output "k3s_server_ip" {
  value = local.server_ip
}

output "agents_asg_name" {
  value = module.cluster.asg_name
}

output "mysql_instance_ids" {
  value = module.database.instance_ids
}

output "mysql_ips" {
  value = { primary = local.db_primary_ip, replica = local.db_replica_ip }
}

output "nat_instance_id" {
  value = module.network.nat_instance_id
}

output "bucket_name" {
  value = module.storage.bucket_name
}

output "secret_names" {
  value = module.secrets.names
}

output "ssm_parameters" {
  value = module.cluster.parameters
}

output "log_groups" {
  value = module.monitoring.log_groups
}

output "alarm_names" {
  value = module.monitoring.alarm_names
}

output "dashboard_url" {
  value = "https://${var.region}.console.aws.amazon.com/cloudwatch/home?region=${var.region}#dashboards/dashboard/${module.monitoring.dashboard_name}"
}

output "grafana_tunnel" {
  value = "aws ssm start-session --region ${var.region} --target ${module.cluster.server_instance_id} --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters host=${local.server_ip},portNumber=30300,localPortNumber=3000"
}
