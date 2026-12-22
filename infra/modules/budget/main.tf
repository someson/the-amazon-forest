# Cost guardrails for a shared account.
#
# The AWS provider v6 rewrote this resource: the limit is now a pair of
# attributes instead of a block, the cost filter is a structured
# `filter_expression` with typed dimensions, and the notification takes
# `subscriber_email_addresses`. The tag filter is what keeps the budget on
# this project's resources — in an account shared with the whole cohort an
# unfiltered budget would track everybody's spending and alarm on it.

resource "aws_budgets_budget" "this" {
  name         = var.name
  budget_type  = "COST"
  time_unit    = "MONTHLY"
  limit_amount = tostring(var.limit_usd)
  limit_unit   = "USD"
  metrics      = ["BlendedCost"]

  # Only resources carrying the tag count towards the limit. AWS matches the
  # tag of the resource that produced the cost, so this is what makes the
  # number attributable to this project.
  filter_expression {
    tags {
      key           = var.cost_filter_tag_key
      values        = [var.cost_filter_tag_value]
      match_options = ["EQUALS"]
    }
  }

  dynamic "notification" {
    for_each = var.alert_thresholds
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.subscriber_email]
    }
  }
}

# Anomaly detection is account-wide by nature — AWS analyses the whole
# account's spend, not one project's. The monitor is still worth having: the
# notification goes to the student, and a service-level anomaly of the size
# configured here means something went wrong rather than that a cohort
# colleague bought a bigger database.
resource "aws_ce_anomaly_monitor" "this" {
  name              = "${var.name}-anomaly"
  monitor_type      = "DIMENSIONAL"
  monitor_dimension = "SERVICE"
  tags              = var.tags
}

resource "aws_ce_anomaly_subscription" "this" {
  name             = "${var.name}-anomaly"
  monitor_arn_list = [aws_ce_anomaly_monitor.this.arn]
  tags             = var.tags

  # Cost Explorer accepts only SNSTopic subscribers for an IMMEDIATE
  # frequency; an e-mail subscriber requires DAILY. The real-time guardrail
  # is the budget notification above, so a daily digest of the anomalies is
  # enough here — and it avoids creating an SNS topic in a shared account.
  frequency = "DAILY"

  subscriber {
    address = var.subscriber_email
    type    = "EMAIL"
  }

  # The threshold is the absolute anomaly impact, in USD: a service whose
  # spend deviates from its forecast by at least this much is reported.
  # Cost Explorer accepts only GREATER_THAN_OR_EQUAL here.
  threshold_expression {
    dimension {
      key           = "ANOMALY_TOTAL_IMPACT_ABSOLUTE"
      values        = [tostring(var.anomaly_threshold_usd)]
      match_options = ["GREATER_THAN_OR_EQUAL"]
    }
  }
}
