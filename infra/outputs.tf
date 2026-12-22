output "state_bucket" {
  description = "Bucket holding the Terraform state (created by scripts/bootstrap-state.sh)."
  value       = "see infra/backend.hcl"
}

output "cloudtrail_trail" {
  description = "Name of the CloudTrail trail."
  value       = module.cloudtrail.name
}

output "cloudtrail_bucket" {
  description = "Bucket holding the CloudTrail log objects."
  value       = module.cloudtrail.bucket
}

output "budget_name" {
  description = "Name of the cost budget."
  value       = module.budget.name
}

output "vpc_id" {
  description = "ID of the VPC."
  value       = module.network.vpc_id
}

output "flow_log_group" {
  description = "CloudWatch log group receiving the VPC Flow Logs."
  value       = module.flow_logs.log_group_name
}

output "flow_log_bucket" {
  description = "Bucket holding the VPC Flow Logs archive."
  value       = module.flow_logs.bucket
}
