$ErrorActionPreference = "SilentlyContinue"

foreach ($taskName in @("FieldClimate Local API", "FieldClimate Sync Worker")) {
    Stop-ScheduledTask -TaskName $taskName
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
}

Get-Process -Name "FieldClimate.Api", "fieldclimate-sync-worker" | Stop-Process -Force

$dataRoot = Join-Path $env:ProgramData "FieldClimate"
foreach ($fileName in @(
    "config.dpapi",
    "api-config.dpapi",
    "worker-config.dpapi",
    "installer-credentials.dpapi",
    "installer-credentials.pending.dpapi",
    "postgres-admin.bootstrap.dpapi"
)) {
    Remove-Item (Join-Path $dataRoot $fileName) -Force
}

Remove-Item (Join-Path $dataRoot "logs") -Recurse -Force
Remove-Item (Join-Path $dataRoot "postgres-bootstrap-*") -Recurse -Force

# Deliberately preserve the PostgreSQL service and fieldclimate_local data directory.
