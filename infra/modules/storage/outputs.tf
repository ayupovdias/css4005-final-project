output "bucket_name" {
  value = aws_s3_bucket.data.id
}

output "bucket_arn" {
  value = aws_s3_bucket.data.arn
}

output "alb_logs_bucket" {
  value = aws_s3_bucket_policy.data.bucket
}

output "manifest_count" {
  value = length(aws_s3_object.manifests)
}

output "dlm_policy_id" {
  value = aws_dlm_lifecycle_policy.mysql.id
}
