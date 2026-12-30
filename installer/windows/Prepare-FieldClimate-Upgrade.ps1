$ErrorActionPreference = "Stop"

# Upgrade preparation: stop only FieldClimate-owned tasks and executables.
# Do not stop, restart, or modify PostgreSQL or any unrelated application.
$taskNames = @(
    "FieldClimate Local API",
    "FieldClimate Sync Worker"
)

foreach ($taskName in $taskNames) {
    $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    if ($task -and $task.State -eq "Running") {
        Stop-ScheduledTask -TaskName $taskName -ErrorAction Stop
    }
}

$processNames = @("FieldClimate.Api", "fieldclimate-sync-worker")
Get-Process -Name $processNames -ErrorAction SilentlyContinue |
    Stop-Process -Force -ErrorAction SilentlyContinue

$deadline = (Get-Date).AddSeconds(20)
do {
    $remaining = @(Get-Process -Name $processNames -ErrorAction SilentlyContinue)
    if ($remaining.Count -eq 0) {
        break
    }
    Start-Sleep -Seconds 1
} while ((Get-Date) -lt $deadline)

$remaining = @(Get-Process -Name $processNames -ErrorAction SilentlyContinue)
if ($remaining.Count -gt 0) {
    $names = ($remaining | Select-Object -ExpandProperty ProcessName -Unique) -join ", "
    throw "FieldClimate processes did not stop before upgrade: $names"
}

Write-Output "FIELDCLIMATE_UPGRADE_PROCESSES_STOPPED"
