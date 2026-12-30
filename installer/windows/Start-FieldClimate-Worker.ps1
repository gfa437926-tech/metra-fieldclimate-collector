$ErrorActionPreference = "Stop"
$configPath = Join-Path $env:ProgramData "FieldClimate\worker-config.dpapi"
$installRoot = Split-Path $PSScriptRoot -Parent
$logRoot = Join-Path $env:ProgramData "FieldClimate\logs"
New-Item -ItemType Directory -Force -Path $logRoot | Out-Null

if (-not (Test-Path $configPath)) { throw "FieldClimate worker configuration is missing." }
$encrypted = (Get-Content -Raw -Path $configPath).Trim()
$secure = ConvertTo-SecureString $encrypted
$pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
    $json = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
    $config = $json | ConvertFrom-Json
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    $secure.Dispose()
}

$env:FIELDCLIMATE_CLIENT_ID = $config.clientId
$env:FIELDCLIMATE_CLIENT_SECRET = $config.clientSecret
$env:FIELDCLIMATE_POSTGRES = $config.postgresDsn
$env:FIELDCLIMATE_TOKEN_URL = $config.tokenUrl
$env:FIELDCLIMATE_API_BASE = $config.apiBase
$env:SYNC_GROUPS = "hourly,daily"
$env:FIELDCLIMATE_DATA_ACCESS_DAYS = [string]$config.dataAccessDays
$env:SYNC_LOOKBACK_DAYS = [string]$config.lookbackDays
$env:FIELDCLIMATE_FETCH_CHUNK_DAYS = [string]$config.fetchChunkDays
$env:SYNC_INTERVAL_SECONDS = [string]$config.syncIntervalSeconds
$env:TIMEZONE_CACHE_DAYS = [string]$config.timezoneCacheDays
$json = $null
$config = $null

$exe = Join-Path $installRoot "worker\fieldclimate-sync-worker.exe"
if (-not (Test-Path $exe)) { throw "FieldClimate synchronization worker was not found." }
Start-Process -FilePath $exe -WorkingDirectory (Join-Path $installRoot "worker") -Wait -NoNewWindow -RedirectStandardOutput (Join-Path $logRoot "worker.stdout.log") -RedirectStandardError (Join-Path $logRoot "worker.stderr.log")
