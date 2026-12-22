# LearningSteps on AWS — root module.
#
# Phase 0 (foundations) creates the guardrails the rest of the project relies
# on: a tag-filtered budget, cost anomaly detection, and an audit trail.
# Later phases add the network, the data layer, the compute tier and the edge
# as sibling modules under infra/modules/.

module "budget" {
  source = "./modules/budget"

  name                  = "${local.prefix}-budget"
  limit_usd             = var.budget_limit_usd
  alert_thresholds      = var.budget_alert_thresholds
  subscriber_email      = var.student_email
  cost_filter_tag_key   = "Owner"
  cost_filter_tag_value = var.owner
  tags                  = local.tags
}

module "cloudtrail" {
  source = "./modules/cloudtrail"

  name               = local.prefix
  bucket_name        = "${local.bucket_prefix}trail-${random_string.suffix.result}"
  log_retention_days = var.cloudtrail_log_retention_days
  tags               = local.tags
}

module "network" {
  source = "./modules/network"

  name               = local.prefix
  vpc_cidr           = var.vpc_cidr
  availability_zones = var.availability_zones
  tags               = local.tags
}

module "flow_logs" {
  source = "./modules/flow_logs"

  name                      = local.prefix
  vpc_id                    = module.network.vpc_id
  bucket_name               = "${local.bucket_prefix}flow-${random_string.suffix.result}"
  cloudwatch_retention_days = var.flow_log_cloudwatch_retention_days
  s3_retention_days         = var.flow_log_s3_retention_days
  tags                      = local.tags
}
