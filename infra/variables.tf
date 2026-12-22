variable "project" {
  description = "Semantic project name. Used in tags, not in resource names."
  type        = string
  default     = "learningsteps"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,24}$", var.project))
    error_message = "project must be 3-25 lowercase alphanumeric characters starting with a letter."
  }
}

variable "owner" {
  description = "Owner of the environment. The Cybersteps account is shared with the whole cohort, so every name and every tag carries it."
  type        = string
  default     = "vladi"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,15}$", var.owner))
    error_message = "owner must be 2-16 lowercase alphanumeric characters starting with a letter."
  }
}

variable "environment" {
  description = "Environment suffix (dev, staging, prod)."
  type        = string
  default     = "dev"
}

variable "region" {
  description = "AWS region. The course requires eu-central-1 (Frankfurt): it is where the Cybersteps account is located and where the cheapest instance types are priced."
  type        = string
  default     = "eu-central-1"
}

variable "student_email" {
  description = <<-EOT
    Address that receives the budget and anomaly notifications.

    Deliberately without a default: this repository is public, and a default
    value would publish the address of whoever cloned it. Supply it in
    terraform.tfvars (git-ignored) or through TF_VAR_student_email in CI.

    Never a shared mailbox: in an account shared with the whole cohort an
    unfiltered alarm is somebody else's problem.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.student_email))
    error_message = "student_email must be a valid e-mail address."
  }
}

variable "budget_limit_usd" {
  description = "Monthly budget threshold in USD. The environment costs about 37 USD/month at list price; the threshold is a guardrail, not a target."
  type        = number
  default     = 40
}

variable "budget_alert_thresholds" {
  description = "Percentage thresholds at which the budget notifies."
  type        = list(number)
  default     = [50, 80, 100]
}

variable "cloudtrail_log_retention_days" {
  description = "How long the CloudTrail log objects are kept before they expire."
  type        = number
  default     = 90
}

variable "vpc_cidr" {
  description = "Address range of the VPC. Must not collide with the other VPCs of the shared account."
  type        = string
  default     = "10.20.0.0/16"
}

variable "availability_zones" {
  description = "Availability zones of the subnets. RDS requires at least two."
  type        = list(string)
  default     = ["eu-central-1a", "eu-central-1b"]
}

variable "flow_log_cloudwatch_retention_days" {
  description = "Retention of the VPC Flow Logs in CloudWatch Logs, where they are queried."
  type        = number
  default     = 30
}

variable "flow_log_s3_retention_days" {
  description = "Retention of the VPC Flow Logs archive in S3."
  type        = number
  default     = 90
}

variable "tags" {
  description = "Extra tags applied to every resource, on top of the mandatory ones."
  type        = map(string)
  default     = {}
}
