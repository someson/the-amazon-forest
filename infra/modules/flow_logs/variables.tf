variable "name" {
  description = "Prefix of every resource name in this module."
  type        = string
}

variable "vpc_id" {
  description = "VPC whose traffic is recorded."
  type        = string
}

variable "bucket_name" {
  description = "S3 bucket for the archive. Globally unique, so it carries a random suffix."
  type        = string
}

variable "cloudwatch_retention_days" {
  description = "Retention of the CloudWatch log group. Must be a value CloudWatch Logs accepts (7, 14, 30, 60, 90, ...)."
  type        = number
}

variable "s3_retention_days" {
  description = "How long the archived log objects are kept before they expire."
  type        = number
}

variable "tags" {
  description = "Tags applied to every resource of this module."
  type        = map(string)
  default     = {}
}
