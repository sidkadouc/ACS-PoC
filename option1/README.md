# Option 1 — Direct HTTP API → ACS Email

## Architecture

```
Client App
    │
    ▼
┌────────────────────────┐
│  CommsApi (Container   │  POST /api/email/send
│  App, HTTP ingress)    │──── Managed Identity ────▶ ACS Email SDK
└────────────────────────┘
                                     │
                                     ▼ (delivery report)
                              ACS → Event Grid
                                     │
                                     ▼
                              Service Bus [acs-events]
                                     │ (KEDA triggered)
                                     ▼
                          ┌─────────────────────┐
                          │  ACA Job:            │
                          │  DeliveryReportHandler│
                          │  (logs status)       │
                          └─────────────────────┘
```

## Components

| Resource | Purpose |
|----------|---------|
| **CommsApi** (Container App) | HTTP API — receives email requests, calls ACS directly via Managed Identity |
| **ACA Job** (EventHandler) | Processes delivery reports from Service Bus queue |
| **Service Bus** | `acs-events` queue for delivery report events |
| **Event Grid** | Routes ACS delivery reports to Service Bus |
| **ACS + Email Service** | Sends emails (Azure-managed + custom domain) |
| **ACR** | Container images (built via ACR Tasks — no local Docker needed) |
| **Log Analytics** | Centralized logging and diagnostics |

## Prerequisites

- Azure CLI (`az login`)
- Terraform >= 1.5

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
resource_group_name   = "rg-acspoc"
location              = "francecentral"
prefix                = "acspoc"
custom_domain_name    = "mail.devandrun.com"
email_sender_username = "DoNotReply"
```

## Test

```bash
curl -X POST https://<comms-api-fqdn>/api/email/send \
  -H "Content-Type: application/json" \
  -d '{"to":"user@example.com","subject":"Test","body":"Hello from Option 1"}'
```

## Destroy

```powershell
.\destroy.ps1
```
