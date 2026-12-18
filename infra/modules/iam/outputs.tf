output "instance_profiles" {
  value = { for k, p in aws_iam_instance_profile.ec2 : k => p.name }
}

output "role_arns" {
  value = merge({ for k, r in aws_iam_role.ec2 : k => r.arn }, { dlm = aws_iam_role.dlm.arn })
}

output "dlm_role_arn" {
  value = aws_iam_role.dlm.arn
}
