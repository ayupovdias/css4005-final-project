output "instance_ids" {
  value = { for k, i in aws_instance.mysql : k => i.id }
}

output "private_ips" {
  value = { for k, i in aws_instance.mysql : k => i.private_ip }
}

output "data_volume_ids" {
  value = { for k, v in aws_ebs_volume.data : k => v.id }
}
