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
    "installer-credentials.pending.dpapi",
    "postgres-admin.bootstrap.dpapi"
)) {
    Remove-Item (Join-Path $dataRoot $fileName) -Force
}

Remove-Item (Join-Path $dataRoot "logs") -Recurse -Force
Remove-Item (Join-Path $dataRoot "postgres-bootstrap-*") -Recurse -Force

# Preserve installer-credentials.dpapi: it contains only DPAPI-protected PostgreSQL
# administration/runtime role credentials required to reconnect to the retained DB
# during a later reinstall. OAuth/API/worker runtime files are removed above.
# Deliberately preserve the PostgreSQL service and fieldclimate_local data directory.
