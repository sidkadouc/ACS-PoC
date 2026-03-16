# ──────────────────────────────────────────────
# Azure Communication Services
# ──────────────────────────────────────────────

resource "azurerm_communication_service" "main" {
  name                = "acs-${var.prefix}"
  resource_group_name = azurerm_resource_group.main.name
  data_location       = var.acs_data_location
  tags                = var.tags
}

# ──────────────────────────────────────────────
# Email Communication Service
# ──────────────────────────────────────────────

resource "azurerm_email_communication_service" "main" {
  name                = "email-${var.prefix}"
  resource_group_name = azurerm_resource_group.main.name
  data_location       = var.acs_data_location
  tags                = var.tags
}

# ──────────────────────────────────────────────
# Azure-Managed Email Domain (always created — for dev/test fallback)
# ──────────────────────────────────────────────

resource "azurerm_email_communication_service_domain" "azure_managed" {
  name              = "AzureManagedDomain"
  email_service_id  = azurerm_email_communication_service.main.id
  domain_management = "AzureManaged"
}

# ──────────────────────────────────────────────
# Custom Email Domain (optional)
# ──────────────────────────────────────────────

resource "azurerm_email_communication_service_domain" "custom" {
  count             = var.custom_domain_name != "" ? 1 : 0
  name              = var.custom_domain_name
  email_service_id  = azurerm_email_communication_service.main.id
  domain_management = "CustomerManaged"
}

# ──────────────────────────────────────────────
# Link email domain(s) to ACS resource
# ──────────────────────────────────────────────

resource "azurerm_communication_service_email_domain_association" "azure_managed" {
  communication_service_id = azurerm_communication_service.main.id
  email_service_domain_id  = azurerm_email_communication_service_domain.azure_managed.id
}

resource "azurerm_communication_service_email_domain_association" "custom" {
  count                    = var.custom_domain_name != "" ? 1 : 0
  communication_service_id = azurerm_communication_service.main.id
  email_service_domain_id  = azurerm_email_communication_service_domain.custom[0].id
}

# ──────────────────────────────────────────────
# ACS Diagnostic Settings → Log Analytics
# ──────────────────────────────────────────────

resource "azurerm_monitor_diagnostic_setting" "acs" {
  name                       = "diag-acs"
  target_resource_id         = azurerm_communication_service.main.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id

  enabled_log {
    category = "EmailSendMailOperational"
  }

  enabled_log {
    category = "EmailStatusUpdateOperational"
  }

  enabled_log {
    category = "EmailUserEngagementOperational"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
