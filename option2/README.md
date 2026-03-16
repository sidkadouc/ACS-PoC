# Option 2 — Service Bus-first (Async Decoupled) with Blazor Test App

## Architecture

```
┌──────────────────────────────────────────────────────────────────────┐
│  Blazor TestApp (Container App)                                      │
│                                                                      │
│  /email  ──▶  SB Queue [email-outbound] ──▶  ACA Job: EmailSender   │
│  /sms    ──▶  SB Queue [sms-outbound]   ──▶  ACA Job: SmsSender     │
│                                                                      │
│  /delivery-reports  ◀──  SB Topic [acs-events]                       │
│                          Subscription: blazor-app                    │
└──────────────────────────────────────────────────────────────────────┘

                        ┌───────────────────────────────┐
  SB Queue              │  ACA Job: EmailSender         │
  [email-outbound] ─────▶  (reads from SB, sends via   │──▶ ACS Email
  (KEDA triggered)      │   ACS Email SDK + MI)         │
                        └───────────────────────────────┘

                        ┌───────────────────────────────┐
  SB Queue              │  ACA Job: SmsSender           │
  [sms-outbound] ───────▶  (reads from SB, sends via   │──▶ ACS SMS
  (KEDA triggered)      │   ACS SMS SDK + MI)           │
                        └───────────────────────────────┘

  ACS ──▶ Event Grid ──▶ SB Topic [acs-events]
                              │
                              ├──▶ Subscription: event-handler ──▶ ACA Job: DeliveryReportHandler
                              └──▶ Subscription: blazor-app    ──▶ Blazor TestApp (real-time display)
```

## Components

| Resource | Purpose |
|----------|---------|
| **Blazor TestApp** (Container App) | Interactive UI: send emails/SMS, view delivery reports |
| **ACA Job** (EmailSender) | Reads from `email-outbound` queue, sends via ACS Email |
| **ACA Job** (SmsSender) | Reads from `sms-outbound` queue, sends via ACS SMS |
| **ACA Job** (EventHandler) | Processes delivery reports from `acs-events` topic |
| **Service Bus** | 2 queues (`email-outbound`, `sms-outbound`) + 1 topic (`acs-events`) with 2 subscriptions |
| **Event Grid** | Routes ACS delivery reports (email + SMS) to Service Bus topic |
| **ACS + Email + SMS** | Sends emails and SMS messages |
| **ACR** | Container images (built via ACR Tasks — no local Docker needed) |
| **Log Analytics** | Centralized logging |

## Key Differences from Option 1

| Aspect | Option 1 | Option 2 |
|--------|----------|----------|
| **Send path** | HTTP API → ACS (sync) | Blazor → SB → ACA Job → ACS (async) |
| **UI** | None (API only) | Blazor Server with interactive pages |
| **Channels** | Email only | Email + SMS |
| **Delivery reports** | Queue (single consumer) | Topic with 2 subscriptions (fan-out) |
| **Decoupling** | API coupled to ACS | Fully decoupled via Service Bus |
| **Retry** | Client must retry | Service Bus handles retries automatically |
| **SB resources** | 1 queue | 2 queues + 1 topic |
| **ACA Jobs** | 1 (delivery reports) | 3 (email sender + SMS sender + delivery reports) |

## Prerequisites

- Azure CLI (`az login`)
- Terraform >= 1.5
- ACS phone number (for SMS — purchase in Azure Portal)

## Deploy

```powershell
# Full deploy (infra + code)
.\deploy.ps1

# Infra only
.\deploy.ps1 -Mode infra -AutoApprove

# Code only (after infra is provisioned)
.\deploy.ps1 -Mode code

# With custom tfvars
.\deploy.ps1 -Mode full -TfVarsFile my.tfvars
```

## Terraform Variables

Copy `terraform/terraform.tfvars.example` to `terraform/terraform.tfvars` and customize:

```hcl
resource_group_name     = "rg-acspoc"
location                = "francecentral"
prefix                  = "acspoc"
custom_domain_name      = "mail.devandrun.com"
sms_sender_phone_number = "+18001234567"  # from ACS portal
```

## Test

Open the deployed Blazor TestApp URL (shown after deploy) to:

1. **Send Email** — fill in recipient, subject, and body → enqueues to Service Bus
2. **Send SMS** — fill in phone number and message → enqueues to Service Bus
3. **Delivery Reports** — view real-time delivery status from ACS via Event Grid

## Destroy

```powershell
.\destroy.ps1
```
