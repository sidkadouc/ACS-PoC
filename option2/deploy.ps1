<#
.SYNOPSIS
    Option 2 — Deploy infrastructure and/or ACA apps.

.DESCRIPTION
    Modes:
      infra  — Terraform init + apply only (create/update Azure resources)
      code   — Build Docker images + update ACA apps only (infra must exist)
      full   — Both infra + code (default)

    Architecture:
      Blazor TestApp → SB queues → ACA Jobs (EmailSender/SmsSender) → ACS
      ACS → Event Grid → SB Topic → Subscriptions (EventHandler + Blazor)

.PARAMETER Mode
    Deployment mode: 'infra', 'code', or 'full' (default).

.PARAMETER TfVarsFile
    Path to a terraform.tfvars file. Used in 'infra' and 'full' modes.

.PARAMETER AutoApprove
    Skip Terraform apply confirmation prompt.

.EXAMPLE
    .\deploy.ps1                                    # full (infra + code)
    .\deploy.ps1 -Mode infra -AutoApprove           # infra only
    .\deploy.ps1 -Mode code                         # code deploy only
    .\deploy.ps1 -Mode full -TfVarsFile my.tfvars   # both with custom vars
#>

param(
    [ValidateSet("infra", "code", "full")]
    [string]$Mode = "full",
    [string]$TfVarsFile = "",
    [switch]$AutoApprove
)

$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot

$modeLabel = switch ($Mode) {
    "infra" { "Infrastructure only (Terraform)" }
    "code"  { "Code deployment only (ACR build + ACA update)" }
    "full"  { "Full (Infrastructure + Code)" }
}

Write-Host ""
Write-Host "╔══════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║  Option 2 — Service Bus-first (async decoupled)         ║" -ForegroundColor Cyan
Write-Host "║  Mode: $($modeLabel.PadRight(49))║" -ForegroundColor Cyan
Write-Host "╚══════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
Write-Host ""

# ──────────────────────────────────────────────
# Pre-flight checks
# ──────────────────────────────────────────────
$requiredTools = @("az")
if ($Mode -in @("infra", "full")) { $requiredTools += "terraform" }

foreach ($tool in $requiredTools) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        Write-Error "'$tool' is not installed or not in PATH."
        exit 1
    }
}

$account = az account show 2>$null | ConvertFrom-Json
if (-not $account) {
    Write-Error "Not logged in to Azure CLI. Run 'az login' first."
    exit 1
}
Write-Host "Azure account: $($account.name) ($($account.id))" -ForegroundColor Gray

# ══════════════════════════════════════════════
# INFRA: Terraform init + apply
# ══════════════════════════════════════════════
if ($Mode -in @("infra", "full")) {
    Write-Host ""
    Write-Host "=== Terraform init & apply ===" -ForegroundColor Yellow

    Push-Location "$Root/terraform"
    try {
        terraform init -upgrade

        $tfArgs = @("apply")
        if ($TfVarsFile) {
            $tfArgs += "-var-file=$TfVarsFile"
        }
        elseif (-not (Test-Path "terraform.tfvars")) {
            Write-Warning "No terraform.tfvars found. Using variable defaults. Copy terraform.tfvars.example to terraform.tfvars to customize."
        }

        if ($AutoApprove) { $tfArgs += "-auto-approve" }

        terraform @tfArgs
        if ($LASTEXITCODE -ne 0) { throw "Terraform apply failed." }
    }
    finally {
        Pop-Location
    }

    if ($Mode -eq "infra") {
        Write-Host ""
        Write-Host "Infrastructure provisioned. Run with -Mode code to deploy app images." -ForegroundColor Green
        exit 0
    }
}

# ══════════════════════════════════════════════
# Read Terraform outputs (needed for code deploy)
# ══════════════════════════════════════════════
Write-Host ""
Write-Host "Reading Terraform outputs..." -ForegroundColor Gray

Push-Location "$Root/terraform"
try {
    $acrName          = (terraform output -raw AZURE_CONTAINER_REGISTRY_NAME)
    $acrServer        = (terraform output -raw AZURE_CONTAINER_REGISTRY_ENDPOINT)
    $rgName           = (terraform output -raw AZURE_RESOURCE_GROUP)
    $testAppName      = (terraform output -raw SERVICE_TEST_APP_NAME)
    $emailSenderJob   = (terraform output -raw email_sender_job_name)
    $smsSenderJob     = (terraform output -raw sms_sender_job_name)
    $eventHandlerJob  = (terraform output -raw event_handler_job_name)
}
finally {
    Pop-Location
}

Write-Host "  ACR:               $acrServer" -ForegroundColor Gray
Write-Host "  RG:                $rgName" -ForegroundColor Gray
Write-Host "  TestApp:           $testAppName" -ForegroundColor Gray
Write-Host "  Email Sender Job:  $emailSenderJob" -ForegroundColor Gray
Write-Host "  SMS Sender Job:    $smsSenderJob" -ForegroundColor Gray
Write-Host "  Event Handler Job: $eventHandlerJob" -ForegroundColor Gray

# ══════════════════════════════════════════════
# CODE: Build & push images via ACR Tasks
# ══════════════════════════════════════════════
Write-Host ""
Write-Host "=== Build & push Docker images (ACR Tasks) ===" -ForegroundColor Yellow

Write-Host "Building TestApp (Blazor) image..." -ForegroundColor Gray
az acr build `
    --registry $acrName `
    --image acspoc-testapp:latest `
    --file "$Root/src/AcsPoc.TestApp/Dockerfile" `
    "$Root/src/AcsPoc.TestApp"

if ($LASTEXITCODE -ne 0) { throw "ACR build failed for TestApp." }
Write-Host "TestApp image pushed." -ForegroundColor Green

Write-Host "Building Email Sender image..." -ForegroundColor Gray
az acr build `
    --registry $acrName `
    --image acspoc-emailsender:latest `
    --file "$Root/src/AcsPoc.EmailSender/Dockerfile" `
    "$Root/src/AcsPoc.EmailSender"

if ($LASTEXITCODE -ne 0) { throw "ACR build failed for Email Sender." }
Write-Host "Email Sender image pushed." -ForegroundColor Green

Write-Host "Building SMS Sender image..." -ForegroundColor Gray
az acr build `
    --registry $acrName `
    --image acspoc-smssender:latest `
    --file "$Root/src/AcsPoc.SmsSender/Dockerfile" `
    "$Root/src/AcsPoc.SmsSender"

if ($LASTEXITCODE -ne 0) { throw "ACR build failed for SMS Sender." }
Write-Host "SMS Sender image pushed." -ForegroundColor Green

Write-Host "Building Event Handler image..." -ForegroundColor Gray
az acr build `
    --registry $acrName `
    --image acspoc-eventhandler-acajob:latest `
    --file "$Root/src/AcsPoc.EventHandler.AcaJob/Dockerfile" `
    "$Root/src/AcsPoc.EventHandler.AcaJob"

if ($LASTEXITCODE -ne 0) { throw "ACR build failed for Event Handler." }
Write-Host "Event Handler image pushed." -ForegroundColor Green

# ══════════════════════════════════════════════
# CODE: Update Container App & Jobs with new images
# ══════════════════════════════════════════════
Write-Host ""
Write-Host "=== Update Container App & Jobs ===" -ForegroundColor Yellow

Write-Host "Updating TestApp Container App..." -ForegroundColor Gray
az containerapp update `
    --name $testAppName `
    --resource-group $rgName `
    --image "$acrServer/acspoc-testapp:latest"

if ($LASTEXITCODE -ne 0) { throw "Failed to update TestApp Container App." }
Write-Host "TestApp updated." -ForegroundColor Green

Write-Host "Updating Email Sender ACA Job..." -ForegroundColor Gray
az containerapp job update `
    --name $emailSenderJob `
    --resource-group $rgName `
    --image "$acrServer/acspoc-emailsender:latest"

if ($LASTEXITCODE -ne 0) { throw "Failed to update Email Sender ACA Job." }
Write-Host "Email Sender ACA Job updated." -ForegroundColor Green

Write-Host "Updating SMS Sender ACA Job..." -ForegroundColor Gray
az containerapp job update `
    --name $smsSenderJob `
    --resource-group $rgName `
    --image "$acrServer/acspoc-smssender:latest"

if ($LASTEXITCODE -ne 0) { throw "Failed to update SMS Sender ACA Job." }
Write-Host "SMS Sender ACA Job updated." -ForegroundColor Green

Write-Host "Updating Event Handler ACA Job..." -ForegroundColor Gray
az containerapp job update `
    --name $eventHandlerJob `
    --resource-group $rgName `
    --image "$acrServer/acspoc-eventhandler-acajob:latest"

if ($LASTEXITCODE -ne 0) { throw "Failed to update Event Handler ACA Job." }
Write-Host "Event Handler ACA Job updated." -ForegroundColor Green

# ──────────────────────────────────────────────
# Done
# ──────────────────────────────────────────────
Write-Host ""
Write-Host "╔══════════════════════════════════════════════════════════╗" -ForegroundColor Green
Write-Host "║  Deployment complete (Option 2 — $($Mode.PadRight(28)))║" -ForegroundColor Green
Write-Host "╠══════════════════════════════════════════════════════════╣" -ForegroundColor Green

$testAppUrl = terraform -chdir="$Root/terraform" output -raw SERVICE_TEST_APP_URL 2>$null
if ($testAppUrl) {
    Write-Host "║  TestApp: $($testAppUrl.PadRight(46))║" -ForegroundColor Green
}

Write-Host "║                                                          ║" -ForegroundColor Green
Write-Host "║  Open the Blazor Test App to:                            ║" -ForegroundColor Green
Write-Host "║  - Send email via Service Bus                            ║" -ForegroundColor Green
Write-Host "║  - Send SMS via Service Bus                              ║" -ForegroundColor Green
Write-Host "║  - View real-time delivery reports                       ║" -ForegroundColor Green
Write-Host "╚══════════════════════════════════════════════════════════╝" -ForegroundColor Green
