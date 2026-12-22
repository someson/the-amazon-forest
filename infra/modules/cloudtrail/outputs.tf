output "name" {
  description = "Name of the trail."
  value       = aws_cloudtrail.this.name
}

output "bucket" {
  description = "Bucket holding the log objects."
  value       = aws_s3_bucket.trail.bucket
}

output "kms_key_arn" {
  description = "ARN of the customer-managed key the log objects are encrypted with."
  value       = aws_kms_key.trail.arn
}
