output "name" {
  description = "Name of the budget."
  value       = aws_budgets_budget.this.name
}

output "anomaly_monitor" {
  description = "Name of the cost anomaly detection monitor."
  value       = aws_ce_anomaly_monitor.this.name
}
