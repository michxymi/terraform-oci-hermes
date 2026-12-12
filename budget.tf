locals {
  create_budget = var.budget_alert_email != null
}

resource "oci_budget_budget" "this" {
  count = local.create_budget ? 1 : 0

  compartment_id = var.tenancy_ocid
  amount         = 1
  reset_period   = "MONTHLY"
  target_type    = "COMPARTMENT"
  targets        = [var.compartment_ocid]
  display_name   = "${var.name_prefix}-always-free-guardrail"
  description    = "Alerts when actual or forecasted monthly spend in the Target Compartment reaches $1 USD"
  freeform_tags  = var.freeform_tags
}

resource "oci_budget_alert_rule" "this" {
  count = local.create_budget ? 1 : 0

  budget_id      = oci_budget_budget.this[0].id
  type           = "ACTUAL"
  threshold      = 1
  threshold_type = "ABSOLUTE"
  recipients     = var.budget_alert_email
  display_name   = "${var.name_prefix}-always-free-alert"
  description    = "Alert rule for $1 actual monthly spend in the Target Compartment"
  message        = "Actual monthly OCI spend in compartment ${var.compartment_ocid} has reached $1 USD."
  freeform_tags  = var.freeform_tags
}

resource "oci_budget_alert_rule" "forecast" {
  count = local.create_budget ? 1 : 0

  budget_id      = oci_budget_budget.this[0].id
  type           = "FORECAST"
  threshold      = 1
  threshold_type = "ABSOLUTE"
  recipients     = var.budget_alert_email
  display_name   = "${var.name_prefix}-always-free-forecast-alert"
  description    = "Alert rule for $1 forecasted monthly spend in the Target Compartment"
  message        = "Forecasted monthly OCI spend in compartment ${var.compartment_ocid} has reached $1 USD."
  freeform_tags  = var.freeform_tags
}
