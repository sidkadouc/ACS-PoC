<#
.SYNOPSIS
    Option 2 — Tear down all infrastructure.

.PARAMETER AutoApprove
    Skip Terraform destroy confirmation prompt.

.EXAMPLE
    .\destroy.ps1
    .\destroy.ps1 -AutoApprove
#>

param(
    [string]$TfVarsFile = "",
    [switch]$AutoApprove
)

$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot

Write-Host ""
Write-Host "╔══════════════════════════════════════════════════════════╗" -ForegroundColor Red
Write-Host "║  Option 2 — DESTROY all infrastructure                   ║" -ForegroundColor Red
Write-Host "╚══════════════════════════════════════════════════════════╝" -ForegroundColor Red
Write-Host ""

Push-Location "$Root/terraform"
try {
    $tfArgs = @("destroy")
    if ($TfVarsFile) { $tfArgs += "-var-file=$TfVarsFile" }
    if ($AutoApprove) { $tfArgs += "-auto-approve" }

    terraform @tfArgs
    if ($LASTEXITCODE -ne 0) { throw "Terraform destroy failed." }
}
finally {
    Pop-Location
}

Write-Host ""
Write-Host "Infrastructure destroyed." -ForegroundColor Green
