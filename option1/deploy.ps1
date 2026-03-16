<#
.SYNOPSIS
    Option 1 — Deploy infrastructure and/or ACA apps.

.DESCRIPTION
    Modes:
      infra  — Terraform init + apply only (create/update Azure resources)
      code   — Build Docker images + update ACA apps only (infra must exist)
      full   — Both infra + code (default)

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
Write-Host "║  Option 1 — Direct HTTP API → ACS Email                 ║" -ForegroundColor Cyan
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
    $acrName      = (terraform output -raw AZURE_CONTAINER_REGISTRY_NAME)
    $acrServer    = (terraform output -raw AZURE_CONTAINER_REGISTRY_ENDPOINT)
    $rgName       = (terraform output -raw AZURE_RESOURCE_GROUP)
    $commsApiName = (terraform output -raw SERVICE_COMMS_API_NAME)
    $jobName      = (terraform output -raw container_app_job_name)
}
finally {
    Pop-Location
}

Write-Host "  ACR:        $acrServer" -ForegroundColor Gray
Write-Host "  RG:         $rgName" -ForegroundColor Gray
Write-Host "  CommsApi:   $commsApiName" -ForegroundColor Gray
Write-Host "  ACA Job:    $jobName" -ForegroundColor Gray

# ══════════════════════════════════════════════
# CODE: Build & push images via ACR Tasks
# ══════════════════════════════════════════════
Write-Host ""
Write-Host "=== Build & push Docker images (ACR Tasks) ===" -ForegroundColor Yellow

Write-Host "Building CommsApi image..." -ForegroundColor Gray
az acr build `
    --registry $acrName `
    --image acspoc-commsapi:latest `
    --file "$Root/src/AcsPoc.CommsApi/Dockerfile" `
    "$Root/src/AcsPoc.CommsApi"

if ($LASTEXITCODE -ne 0) { throw "ACR build failed for CommsApi." }
Write-Host "CommsApi image pushed." -ForegroundColor Green

Write-Host "Building Event Handler ACA Job image..." -ForegroundColor Gray
az acr build `
    --registry $acrName `
    --image acspoc-eventhandler-acajob:latest `
    --file "$Root/src/AcsPoc.EventHandler.AcaJob/Dockerfile" `
    "$Root/src/AcsPoc.EventHandler.AcaJob"

if ($LASTEXITCODE -ne 0) { throw "ACR build failed for Event Handler ACA Job." }
Write-Host "Event Handler image pushed." -ForegroundColor Green

# ══════════════════════════════════════════════
# CODE: Update Container App & Job with new images
# ══════════════════════════════════════════════
Write-Host ""
Write-Host "=== Update Container App & Job images ===" -ForegroundColor Yellow

Write-Host "Updating CommsApi Container App..." -ForegroundColor Gray
az containerapp update `
    --name $commsApiName `
    --resource-group $rgName `
    --image "$acrServer/acspoc-commsapi:latest"

if ($LASTEXITCODE -ne 0) { throw "Failed to update CommsApi Container App." }
Write-Host "CommsApi updated." -ForegroundColor Green

Write-Host "Updating Event Handler ACA Job..." -ForegroundColor Gray
az containerapp job update `
    --name $jobName `
    --resource-group $rgName `
    --image "$acrServer/acspoc-eventhandler-acajob:latest"

if ($LASTEXITCODE -ne 0) { throw "Failed to update Event Handler ACA Job." }
Write-Host "Event Handler ACA Job updated." -ForegroundColor Green

# ──────────────────────────────────────────────
# Done
# ──────────────────────────────────────────────
Write-Host ""
Write-Host "╔══════════════════════════════════════════════════════════╗" -ForegroundColor Green
Write-Host "║  Deployment complete (Option 1 — $($Mode.PadRight(28)))║" -ForegroundColor Green
Write-Host "╠══════════════════════════════════════════════════════════╣" -ForegroundColor Green

$commsApiEndpoints = terraform -chdir="$Root/terraform" output -json SERVICE_COMMS_API_ENDPOINTS 2>$null | ConvertFrom-Json
if ($commsApiEndpoints -and $commsApiEndpoints.Count -gt 0) {
    Write-Host "║  CommsApi: $($commsApiEndpoints[0])" -ForegroundColor Green
}

Write-Host "║                                                          ║" -ForegroundColor Green
Write-Host "║  Test:                                                   ║" -ForegroundColor Green
Write-Host '║  curl -X POST <endpoint>/api/email/send \               ║' -ForegroundColor Green
Write-Host '║    -H "Content-Type: application/json" \                ║' -ForegroundColor Green
Write-Host '║    -d "{\"to\":\"user@test.com\",\"subject\":\"Hi\"}"   ║' -ForegroundColor Green
Write-Host "╚══════════════════════════════════════════════════════════╝" -ForegroundColor Green
