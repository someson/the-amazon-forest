variable "name" {
  description = "Name of the trail. Account-wide unique, so it carries the project prefix."
  type        = string
}

variable "bucket_name" {
  description = "S3 bucket for the log objects. Globally unique, so it carries a random suffix."
  type        = string
}

variable "log_retention_days" {
  description = "How long the log objects are kept before they expire."
  type        = number
  default     = 90
}

variable "tags" {
  description = "Tags applied to every resource of this module."
  type        = map(string)
  default     = {}
}
