variable "name" {
  description = "Prefix of every resource name in this module."
  type        = string
}

variable "vpc_cidr" {
  description = "Address range of the VPC. The subnets are /24 blocks when this is a /16."
  type        = string
}

variable "availability_zones" {
  description = "Availability zones to spread the subnets over. RDS requires at least two."
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) >= 2 && length(var.availability_zones) <= 10
    error_message = "Between 2 and 10 availability zones are supported."
  }
}

variable "tags" {
  description = "Tags applied to every resource of this module."
  type        = map(string)
  default     = {}
}
