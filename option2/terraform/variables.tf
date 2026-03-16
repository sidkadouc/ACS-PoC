# ──────────────────────────────────────────────
# Input Variables
# ──────────────────────────────────────────────

variable "subscription_id" {
  description = "Azure subscription ID. Leave null when using azd (auto-set via ARM_SUBSCRIPTION_ID)."
  type        = string
  default     = null
}

variable "resource_group_name" {
  description = "Name of the resource group"
  type        = string
  default     = "rg-acspoc"
}

variable "location" {
  description = "Azure region for all resources"
  type        = string
  default     = "francecentral"
}

variable "prefix" {
  description = "Short prefix for resource names (no hyphens, alphanumeric)"
  type        = string
  default     = "acspoc"
}

variable "acs_data_location" {
  description = "ACS data residency location (e.g., Europe, United States, Asia Pacific)"
  type        = string
  default     = "Europe"
}

variable "custom_domain_name" {
  description = "Custom email domain (e.g., mail.devandrun.com). Set to empty string to use Azure-managed domain only."
  type        = string
  default     = "mail.devandrun.com"
}

variable "email_sender_username" {
  description = "MailFrom username (e.g., 'DoNotReply' → DoNotReply@domain)"
  type        = string
  default     = "DoNotReply"
}

variable "email_sender_display_name" {
  description = "Display name for the email sender"
  type        = string
  default     = "Do Not Reply"
}

variable "sms_sender_phone_number" {
  description = "ACS phone number for sending SMS (e.g., +18001234567). Must be purchased in ACS portal."
  type        = string
  default     = ""
}

variable "servicebus_sku" {
  description = "Service Bus SKU (Standard or Premium)"
  type        = string
  default     = "Standard"
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default = {
    project     = "acs-poc"
    environment = "dev"
    managedBy   = "terraform"
    option      = "option2-servicebus-first"
  }
}
