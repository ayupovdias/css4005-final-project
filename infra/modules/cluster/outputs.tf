output "server_instance_id" {
  value = aws_instance.server.id
}

output "server_private_ip" {
  value = aws_instance.server.private_ip
}

output "asg_name" {
  value = aws_autoscaling_group.agents.name
}

output "launch_template_id" {
  value = aws_launch_template.agent.id
}

output "parameters" {
  value = {
    image_tag   = aws_ssm_parameter.image_tag.name
    db_host     = aws_ssm_parameter.db_host.name
    k3s_version = aws_ssm_parameter.k3s_version.name
  }
}
