output "arns" {
  value      = { for k, s in aws_secretsmanager_secret.this : k => s.arn }
  depends_on = [aws_secretsmanager_secret_version.db, aws_secretsmanager_secret_version.token]
}

output "names" {
  value = { for k, s in aws_secretsmanager_secret.this : k => s.name }
}
