$ErrorActionPreference = "SilentlyContinue"
foreach ($taskName in @("FieldClimate Local API", "FieldClimate Sync Worker")) {
    Stop-ScheduledTask -TaskName $taskName
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
}
Get-Process -Name "FieldClimate.Api", "fieldclimate-sync-worker" | Stop-Process -Force
$configPath = Join-Path $env:ProgramData "FieldClimate\config.dpapi"
Remove-Item $configPath -Force
$logPath = Join-Path $env:ProgramData "FieldClimate\logs"
Remove-Item $logPath -Recurse -Force
