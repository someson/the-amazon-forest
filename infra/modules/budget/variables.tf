variable "name" {
  description = "Name of the budget. Account-wide unique, so it carries the project prefix."
  type        = string
}

variable "limit_usd" {
  description = "Monthly limit in USD."
  type        = number
}

variable "alert_thresholds" {
  description = "Percentages of the limit at which a notification is sent."
  type        = list(number)
}

variable "subscriber_email" {
  description = "Address that receives the notifications."
  type        = string
}

variable "cost_filter_tag_key" {
  description = "Tag the budget filters on. Every resource of this project carries it, so the budget follows the project and not the shared account."
  type        = string
  default     = "Owner"
}

variable "anomaly_threshold_usd" {
  description = "Absolute anomaly impact, in USD, that triggers a cost anomaly notification. The whole environment costs about 37 USD/month, so this only fires on a real mistake."
  type        = number
  default     = 10
}

variable "cost_filter_tag_value" {
  description = "Value of the tag the budget filters on."
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource of this module."
  type        = map(string)
  default     = {}
}
