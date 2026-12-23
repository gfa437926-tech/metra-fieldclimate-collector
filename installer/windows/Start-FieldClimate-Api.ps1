$ErrorActionPreference = "Stop"
$configPath = Join-Path $env:ProgramData "FieldClimate\config.dpapi"
$installRoot = Split-Path $PSScriptRoot -Parent
$logRoot = Join-Path $env:ProgramData "FieldClimate\logs"
New-Item -ItemType Directory -Force -Path $logRoot | Out-Null

if (-not (Test-Path $configPath)) { throw "FieldClimate setup configuration is missing." }
$encrypted = Get-Content -Raw -Path $configPath
$secure = ConvertTo-SecureString $encrypted
$pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
    $json = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
    $config = $json | ConvertFrom-Json
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
}

$env:ConnectionStrings__FieldClimate = $config.connectionString
$env:FIELDCLIMATE_POSTGRES = $config.postgresDsn
$exe = Join-Path $installRoot "api\FieldClimate.Api.exe"
if (-not (Test-Path $exe)) { throw "FieldClimate API executable was not found." }
Start-Process -FilePath $exe -WorkingDirectory (Join-Path $installRoot "api") -Wait -NoNewWindow -RedirectStandardOutput (Join-Path $logRoot "api.stdout.log") -RedirectStandardError (Join-Path $logRoot "api.stderr.log")
