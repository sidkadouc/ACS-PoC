# ──────────────────────────────────────────────
# Service Bus Namespace + Queues + Topic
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

# ──────────────────────────────────────────────
# Queue: email-outbound
# Blazor app enqueues email requests here.
# ACA Job (EmailSender) picks them up and sends via ACS.
# ──────────────────────────────────────────────

resource "azurerm_servicebus_queue" "email_outbound" {
  name         = "email-outbound"
  namespace_id = azurerm_servicebus_namespace.main.id

  max_delivery_count                   = 10
  lock_duration                        = "PT5M"
  default_message_ttl                  = "P7D"
  dead_lettering_on_message_expiration = true
  max_size_in_megabytes                = 1024
  requires_session                     = false
}

# ──────────────────────────────────────────────
# Queue: sms-outbound
# Blazor app enqueues SMS requests here.
# ACA Job (SmsSender) picks them up and sends via ACS.
# ──────────────────────────────────────────────

resource "azurerm_servicebus_queue" "sms_outbound" {
  name         = "sms-outbound"
  namespace_id = azurerm_servicebus_namespace.main.id

  max_delivery_count                   = 10
  lock_duration                        = "PT5M"
  default_message_ttl                  = "P7D"
  dead_lettering_on_message_expiration = true
  max_size_in_megabytes                = 1024
  requires_session                     = false
}

# ──────────────────────────────────────────────
# Topic: acs-events
# ACS delivery reports arrive here via Event Grid.
# Two subscriptions: one for the ACA Job handler, one for the Blazor app.
# ──────────────────────────────────────────────

resource "azurerm_servicebus_topic" "acs_events" {
  name         = "acs-events"
  namespace_id = azurerm_servicebus_namespace.main.id

  default_message_ttl   = "P7D"
  max_size_in_megabytes = 1024
  support_ordering      = false
}

# Subscription: event-handler (ACA Job processes delivery reports)
resource "azurerm_servicebus_subscription" "event_handler" {
  name               = "event-handler"
  topic_id           = azurerm_servicebus_topic.acs_events.id
  max_delivery_count = 10
  lock_duration      = "PT5M"
  default_message_ttl = "P7D"
  dead_lettering_on_message_expiration = true
}

# Subscription: blazor-app (Blazor TestApp displays delivery reports)
resource "azurerm_servicebus_subscription" "blazor_app" {
  name               = "blazor-app"
  topic_id           = azurerm_servicebus_topic.acs_events.id
  max_delivery_count = 10
  lock_duration      = "PT5M"
  default_message_ttl = "P7D"
  dead_lettering_on_message_expiration = true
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
