# ──────────────────────────────────────────────
# Event Grid System Topic (on ACS resource)
# ──────────────────────────────────────────────

resource "azurerm_eventgrid_system_topic" "acs" {
  name                   = "evgt-acs-${var.prefix}"
  location               = "global"
  resource_group_name    = azurerm_resource_group.main.name
  source_resource_id     = azurerm_communication_service.main.id
  topic_type             = "Microsoft.Communication.CommunicationServices"
  tags                   = var.tags

  identity {
    type = "SystemAssigned"
  }
}

# ──────────────────────────────────────────────
# RBAC: Event Grid System Topic MI → Service Bus Data Sender
# ──────────────────────────────────────────────

resource "azurerm_role_assignment" "eventgrid_sb_sender" {
  scope                = azurerm_servicebus_namespace.main.id
  role_definition_name = "Azure Service Bus Data Sender"
  principal_id         = azurerm_eventgrid_system_topic.acs.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ──────────────────────────────────────────────
# Event Grid Subscription → Service Bus Topic (MI delivery)
# ──────────────────────────────────────────────

resource "azurerm_eventgrid_system_topic_event_subscription" "email_delivery_reports" {
  name                = "esub-email-delivery-reports"
  system_topic        = azurerm_eventgrid_system_topic.acs.name
  resource_group_name = azurerm_resource_group.main.name

  service_bus_topic_endpoint_id = azurerm_servicebus_topic.acs_events.id

  delivery_identity {
    type = "SystemAssigned"
  }

  included_event_types = [
    "Microsoft.Communication.EmailDeliveryReportReceived",
    "Microsoft.Communication.SMSDeliveryReportReceived"
  ]

  retry_policy {
    max_delivery_attempts = 30
    event_time_to_live    = 1440
  }

  depends_on = [azurerm_role_assignment.eventgrid_sb_sender]
}

# ──────────────────────────────────────────────
# Event Grid Diagnostic Settings → Log Analytics
# ──────────────────────────────────────────────

resource "azurerm_monitor_diagnostic_setting" "eventgrid" {
  name                       = "diag-eventgrid"
  target_resource_id         = azurerm_eventgrid_system_topic.acs.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id

  enabled_log {
    category = "DeliveryFailures"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
