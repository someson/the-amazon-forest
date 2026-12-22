output "log_group_name" {
  description = "CloudWatch log group receiving the flow logs."
  value       = aws_cloudwatch_log_group.this.name
}

output "bucket" {
  description = "Bucket holding the flow log archive."
  value       = aws_s3_bucket.this.bucket
}
