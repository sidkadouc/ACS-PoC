# ──────────────────────────────────────────────
# Outputs
# ──────────────────────────────────────────────

# azd-required outputs
output "AZURE_CONTAINER_REGISTRY_ENDPOINT" {
  value = azurerm_container_registry.main.login_server
}

output "AZURE_CONTAINER_REGISTRY_NAME" {
  value = azurerm_container_registry.main.name
}

output "AZURE_RESOURCE_GROUP" {
  value = azurerm_resource_group.main.name
}

output "SERVICE_COMMS_API_NAME" {
  value = azurerm_container_app.comms_api.name
}

output "SERVICE_COMMS_API_ENDPOINTS" {
  value = azurerm_container_app.comms_api.latest_revision_fqdn != "" ? ["https://${azurerm_container_app.comms_api.latest_revision_fqdn}"] : []
}

# Informational outputs
output "acs_endpoint" {
  value = "https://${azurerm_communication_service.main.name}.communication.azure.com"
}

output "azure_managed_domain" {
  value = azurerm_email_communication_service_domain.azure_managed.mail_from_sender_domain
}

output "custom_domain_name" {
  value = var.custom_domain_name != "" ? var.custom_domain_name : "not configured"
}

output "servicebus_namespace" {
  value = azurerm_servicebus_namespace.main.name
}

output "servicebus_queue" {
  value = azurerm_servicebus_queue.acs_events.name
}

output "acr_login_server" {
  value = azurerm_container_registry.main.login_server
}

output "container_app_job_name" {
  value = azurerm_container_app_job.event_handler.name
}

output "log_analytics_workspace" {
  value = azurerm_log_analytics_workspace.main.name
}
