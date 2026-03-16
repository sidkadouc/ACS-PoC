# ──────────────────────────────────────────────
# Azure Container Registry
# ──────────────────────────────────────────────

resource "azurerm_container_registry" "main" {
  name                = "acr${var.prefix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  sku                 = "Basic"
  admin_enabled       = false
  tags                = var.tags
}

# ──────────────────────────────────────────────
# Container Apps Environment
# ──────────────────────────────────────────────

resource "azurerm_container_app_environment" "main" {
  name                       = "cae-${var.prefix}"
  location                   = azurerm_resource_group.main.location
  resource_group_name        = azurerm_resource_group.main.name
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  tags                       = var.tags
}

# ──────────────────────────────────────────────
# Container App — Blazor Test App
#
# Interactive UI for sending emails/SMS (via SB queues)
# and viewing delivery reports (via SB topic subscription).
# ──────────────────────────────────────────────

resource "azurerm_container_app" "test_app" {
  name                         = "ca-${var.prefix}-testapp"
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.main.id
  revision_mode                = "Single"
  tags                         = var.tags

  identity {
    type = "SystemAssigned"
  }

  ingress {
    external_enabled = true
    target_port      = 8080

    traffic_weight {
      percentage      = 100
      latest_revision = true
    }
  }

  template {
    min_replicas = 0
    max_replicas = 3

    container {
      name   = "test-app"
      image  = "mcr.microsoft.com/azuredocs/containerapps-helloworld:latest"
      cpu    = 0.5
      memory = "1Gi"

      env {
        name  = "SERVICEBUS_NAMESPACE"
        value = "${azurerm_servicebus_namespace.main.name}.servicebus.windows.net"
      }

      env {
        name  = "SERVICEBUS_EMAIL_QUEUE"
        value = azurerm_servicebus_queue.email_outbound.name
      }

      env {
        name  = "SERVICEBUS_SMS_QUEUE"
        value = azurerm_servicebus_queue.sms_outbound.name
      }

      env {
        name  = "SERVICEBUS_TOPIC_NAME"
        value = azurerm_servicebus_topic.acs_events.name
      }

      env {
        name  = "SERVICEBUS_SUBSCRIPTION_NAME"
        value = azurerm_servicebus_subscription.blazor_app.name
      }
    }
  }

  lifecycle {
    ignore_changes = [
      template[0].container[0].image,
      registry
    ]
  }
}

# ──────────────────────────────────────────────
# Container App Job — Email Sender
# (KEDA: email-outbound queue → ACS Email)
#
# Picks up email requests from Service Bus and sends via ACS.
# ──────────────────────────────────────────────

resource "azurerm_container_app_job" "email_sender" {
  name                         = "job-${var.prefix}-emailsender"
  location                     = azurerm_resource_group.main.location
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.main.id
  replica_timeout_in_seconds   = 1800
  replica_retry_limit          = 3
  tags                         = var.tags

  identity {
    type = "SystemAssigned"
  }

  event_trigger_config {
    parallelism              = 1
    replica_completion_count = 1

    scale {
      min_executions              = 0
      max_executions              = 10
      polling_interval_in_seconds = 30

      rules {
        name             = "servicebus-outbound-rule"
        custom_rule_type = "azure-servicebus"

        metadata = {
          queueName    = azurerm_servicebus_queue.email_outbound.name
          namespace    = azurerm_servicebus_namespace.main.name
          messageCount = "1"
        }

        authentication {
          secret_name       = "sb-connection"
          trigger_parameter = "connection"
        }
      }
    }
  }

  secret {
    name  = "sb-connection"
    value = "${azurerm_servicebus_namespace.main.name}.servicebus.windows.net"
  }

  template {
    container {
      name   = "email-sender"
      image  = "${azurerm_container_registry.main.login_server}/acspoc-emailsender:latest"
      cpu    = 0.5
      memory = "1Gi"

      env {
        name  = "ACS_ENDPOINT"
        value = "https://${azurerm_communication_service.main.name}.communication.azure.com"
      }

      env {
        name  = "ACS_EMAIL_SENDER"
        value = "${var.email_sender_username}@${var.custom_domain_name != "" ? var.custom_domain_name : azurerm_email_communication_service_domain.azure_managed.mail_from_sender_domain}"
      }

      env {
        name  = "SERVICEBUS_NAMESPACE"
        value = "${azurerm_servicebus_namespace.main.name}.servicebus.windows.net"
      }

      env {
        name  = "SERVICEBUS_OUTBOUND_QUEUE"
        value = azurerm_servicebus_queue.email_outbound.name
      }
    }
  }

  registry {
    server   = azurerm_container_registry.main.login_server
    identity = "System"
  }

  lifecycle {
    ignore_changes = [
      template[0].container[0].image
    ]
  }
}

# ──────────────────────────────────────────────
# Container App Job — SMS Sender
# (KEDA: sms-outbound queue → ACS SMS)
#
# Picks up SMS requests from Service Bus and sends via ACS.
# ──────────────────────────────────────────────

resource "azurerm_container_app_job" "sms_sender" {
  name                         = "job-${var.prefix}-smssender"
  location                     = azurerm_resource_group.main.location
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.main.id
  replica_timeout_in_seconds   = 1800
  replica_retry_limit          = 3
  tags                         = var.tags

  identity {
    type = "SystemAssigned"
  }

  event_trigger_config {
    parallelism              = 1
    replica_completion_count = 1

    scale {
      min_executions              = 0
      max_executions              = 10
      polling_interval_in_seconds = 30

      rules {
        name             = "servicebus-sms-rule"
        custom_rule_type = "azure-servicebus"

        metadata = {
          queueName    = azurerm_servicebus_queue.sms_outbound.name
          namespace    = azurerm_servicebus_namespace.main.name
          messageCount = "1"
        }

        authentication {
          secret_name       = "sb-connection"
          trigger_parameter = "connection"
        }
      }
    }
  }

  secret {
    name  = "sb-connection"
    value = "${azurerm_servicebus_namespace.main.name}.servicebus.windows.net"
  }

  template {
    container {
      name   = "sms-sender"
      image  = "${azurerm_container_registry.main.login_server}/acspoc-smssender:latest"
      cpu    = 0.5
      memory = "1Gi"

      env {
        name  = "ACS_ENDPOINT"
        value = "https://${azurerm_communication_service.main.name}.communication.azure.com"
      }

      env {
        name  = "ACS_SMS_SENDER"
        value = var.sms_sender_phone_number
      }

      env {
        name  = "SERVICEBUS_NAMESPACE"
        value = "${azurerm_servicebus_namespace.main.name}.servicebus.windows.net"
      }

      env {
        name  = "SERVICEBUS_SMS_QUEUE"
        value = azurerm_servicebus_queue.sms_outbound.name
      }
    }
  }

  registry {
    server   = azurerm_container_registry.main.login_server
    identity = "System"
  }

  lifecycle {
    ignore_changes = [
      template[0].container[0].image
    ]
  }
}

# ──────────────────────────────────────────────
# Container App Job — Delivery Report Handler
# (KEDA: acs-events topic / event-handler subscription → log/process reports)
# ──────────────────────────────────────────────

resource "azurerm_container_app_job" "event_handler" {
  name                         = "job-${var.prefix}-eventhandler"
  location                     = azurerm_resource_group.main.location
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.main.id
  replica_timeout_in_seconds   = 1800
  replica_retry_limit          = 3
  tags                         = var.tags

  identity {
    type = "SystemAssigned"
  }

  event_trigger_config {
    parallelism              = 1
    replica_completion_count = 1

    scale {
      min_executions              = 0
      max_executions              = 10
      polling_interval_in_seconds = 30

      rules {
        name             = "servicebus-events-rule"
        custom_rule_type = "azure-servicebus"

        metadata = {
          topicName        = azurerm_servicebus_topic.acs_events.name
          subscriptionName = azurerm_servicebus_subscription.event_handler.name
          namespace        = azurerm_servicebus_namespace.main.name
          messageCount     = "1"
        }

        authentication {
          secret_name       = "sb-connection"
          trigger_parameter = "connection"
        }
      }
    }
  }

  secret {
    name  = "sb-connection"
    value = "${azurerm_servicebus_namespace.main.name}.servicebus.windows.net"
  }

  template {
    container {
      name   = "event-handler"
      image  = "${azurerm_container_registry.main.login_server}/acspoc-eventhandler-acajob:latest"
      cpu    = 0.5
      memory = "1Gi"

      env {
        name  = "SERVICEBUS_NAMESPACE"
        value = "${azurerm_servicebus_namespace.main.name}.servicebus.windows.net"
      }

      env {
        name  = "SERVICEBUS_TOPIC_NAME"
        value = azurerm_servicebus_topic.acs_events.name
      }

      env {
        name  = "SERVICEBUS_SUBSCRIPTION_NAME"
        value = azurerm_servicebus_subscription.event_handler.name
      }
    }
  }

  registry {
    server   = azurerm_container_registry.main.login_server
    identity = "System"
  }

  lifecycle {
    ignore_changes = [
      template[0].container[0].image
    ]
  }
}
