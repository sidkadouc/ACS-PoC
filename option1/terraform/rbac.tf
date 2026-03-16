# ──────────────────────────────────────────────────────────────────────
# RBAC Role Assignments — All Managed Identity (zero access keys)
# ──────────────────────────────────────────────────────────────────────

# ════════════════════════════════════════════════
# ACA Job MI → Service Bus
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "acajob_sb_receiver" {
  scope                = azurerm_servicebus_namespace.main.id
  role_definition_name = "Azure Service Bus Data Receiver"
  principal_id         = azurerm_container_app_job.event_handler.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "acajob_sb_sender" {
  scope                = azurerm_servicebus_namespace.main.id
  role_definition_name = "Azure Service Bus Data Sender"
  principal_id         = azurerm_container_app_job.event_handler.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# ACA Job MI → ACR Pull
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "acajob_acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_container_app_job.event_handler.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# CommsApi Container App MI → ACS (send emails)
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "commsapi_acs_contributor" {
  scope                = azurerm_communication_service.main.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_container_app.comms_api.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# ════════════════════════════════════════════════
# CommsApi Container App MI → ACR Pull
# ════════════════════════════════════════════════

resource "azurerm_role_assignment" "commsapi_acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_container_app.comms_api.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}
