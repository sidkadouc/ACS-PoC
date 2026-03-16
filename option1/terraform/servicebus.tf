# ──────────────────────────────────────────────
# Service Bus Namespace + Queue
# ──────────────────────────────────────────────

resource "azurerm_servicebus_namespace" "main" {
  name                = "sb-${var.prefix}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = var.servicebus_sku
  tags                = var.tags

  identity {
    type = "SystemAssigned"
  }
}

# Queue for ACS delivery report events (Event Grid → SB → ACA Job)
resource "azurerm_servicebus_queue" "acs_events" {
  name         = "acs-events"
  namespace_id = azurerm_servicebus_namespace.main.id

  max_delivery_count                   = 10
  lock_duration                        = "PT5M"
  default_message_ttl                  = "P7D"
  dead_lettering_on_message_expiration = true
  max_size_in_megabytes                = 1024
  requires_session                     = false
}

# ──────────────────────────────────────────────
# Service Bus Diagnostic Settings → Log Analytics
# ──────────────────────────────────────────────

resource "azurerm_monitor_diagnostic_setting" "servicebus" {
  name                       = "diag-servicebus"
  target_resource_id         = azurerm_servicebus_namespace.main.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id

  enabled_log {
    category = "OperationalLogs"
  }

  enabled_log {
    category = "RuntimeAuditLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
