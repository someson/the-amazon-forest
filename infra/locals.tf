data "aws_caller_identity" "current" {}

# A random suffix for the resources whose names are globally unique (S3 bucket
# names) or account-wide (IAM roles, ECR repositories, CloudTrail trails).
# The Evolution project needed the same trick for the ACR name.
resource "random_string" "suffix" {
  length  = 6
  lower   = true
  upper   = false
  numeric = true
  special = false
}

locals {
  # Every resource name starts with the same prefix, so that a glance at the
  # AWS console is enough to tell whose resources are whose.
  prefix = "ls-${var.owner}-${var.environment}"

  # S3 bucket names are globally unique across all AWS accounts, so the
  # suffix is mandatory there.
  bucket_prefix = "${local.prefix}-"

  tags = merge(var.tags, {
    Project     = var.project
    Owner       = var.owner
    Environment = var.environment
    ManagedBy   = "terraform"
    Course      = "cybersteps-aws"
  })
}
