# Who gets told. A rule with nobody attached fires silently.
resource "azurerm_monitor_action_group" "email" {
  name                = "ag-secure-app-tf"
  resource_group_name = azurerm_resource_group.app.name
  short_name          = "secureapp" # 12 characters at most, shown in the message
  tags                = local.tags

  email_receiver {
    name                    = "me"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }
}

# Visitors are getting errors. Counts failures, not a percentage, because one failure in three requests isn't an outage.
resource "azurerm_monitor_metric_alert" "failed_requests" {
  name                = "alert-failed-requests-tf"
  resource_group_name = azurerm_resource_group.app.name
  scopes              = [azurerm_container_app.app.id]
  description         = "5 or more failed requests in 5 minutes. Runbook: docs/runbook.md"
  severity            = 1
  frequency           = "PT1M" # check every minute
  window_size         = "PT5M" # over the last five
  tags                = local.tags

  criteria {
    metric_namespace = "Microsoft.App/containerapps"
    metric_name      = "Requests"
    aggregation      = "Total"
    operator         = "GreaterThanOrEqual"
    threshold        = 5

    # Without this it would count every request, good ones included
    dimension {
      name     = "statusCodeCategory"
      operator = "Include"
      values   = ["5xx"]
    }
  }

  action {
    action_group_id = azurerm_monitor_action_group.email.id
  }
}