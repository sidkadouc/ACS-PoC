# ──────────────────────────────────────────────────────────────────────
# RBAC Role Assignments — All Managed Identity (zero access keys)
# ──────────────────────────────────────────────────────────────────────

# ════════════════════════════════════════════════
# Blazor TestApp MI → Service Bus Data Sender
# (enqueues email/SMS requests to outbound queues)
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "testapp_sb_sender" {
  scope                = azurerm_servicebus_namespace.main.id
  role_definition_name = "Azure Service Bus Data Sender"
  principal_id         = azurerm_container_app.test_app.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# Blazor TestApp MI → Service Bus Data Receiver
# (reads delivery reports from acs-events topic / blazor-app subscription)
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "testapp_sb_receiver" {
  scope                = azurerm_servicebus_namespace.main.id
  role_definition_name = "Azure Service Bus Data Receiver"
  principal_id         = azurerm_container_app.test_app.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# Blazor TestApp MI → ACR Pull
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "testapp_acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_container_app.test_app.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# Email Sender ACA Job MI → ACS (send emails)
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "emailsender_acs_contributor" {
  scope                = azurerm_communication_service.main.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_container_app_job.email_sender.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# Email Sender ACA Job MI → Service Bus
# (reads from email-outbound queue)
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "emailsender_sb_receiver" {
  scope                = azurerm_servicebus_namespace.main.id
  role_definition_name = "Azure Service Bus Data Receiver"
  principal_id         = azurerm_container_app_job.email_sender.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "emailsender_sb_sender" {
  scope                = azurerm_servicebus_namespace.main.id
  role_definition_name = "Azure Service Bus Data Sender"
  principal_id         = azurerm_container_app_job.email_sender.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# Email Sender ACA Job MI → ACR Pull
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "emailsender_acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_container_app_job.email_sender.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# SMS Sender ACA Job MI → ACS (send SMS)
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "smssender_acs_contributor" {
  scope                = azurerm_communication_service.main.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_container_app_job.sms_sender.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# SMS Sender ACA Job MI → Service Bus
# (reads from sms-outbound queue)
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "smssender_sb_receiver" {
  scope                = azurerm_servicebus_namespace.main.id
  role_definition_name = "Azure Service Bus Data Receiver"
  principal_id         = azurerm_container_app_job.sms_sender.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "smssender_sb_sender" {
  scope                = azurerm_servicebus_namespace.main.id
  role_definition_name = "Azure Service Bus Data Sender"
  principal_id         = azurerm_container_app_job.sms_sender.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# SMS Sender ACA Job MI → ACR Pull
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "smssender_acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_container_app_job.sms_sender.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# Delivery Report Handler ACA Job MI → Service Bus
# (reads from acs-events topic / event-handler subscription)
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "eventhandler_sb_receiver" {
  scope                = azurerm_servicebus_namespace.main.id
  role_definition_name = "Azure Service Bus Data Receiver"
  principal_id         = azurerm_container_app_job.event_handler.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "eventhandler_sb_sender" {
  scope                = azurerm_servicebus_namespace.main.id
  role_definition_name = "Azure Service Bus Data Sender"
  principal_id         = azurerm_container_app_job.event_handler.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# Delivery Report Handler ACA Job MI → ACR Pull
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "eventhandler_acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_container_app_job.event_handler.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}
