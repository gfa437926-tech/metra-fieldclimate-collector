$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "FieldClimate-Dpapi.ps1")
$configPath = Join-Path $env:ProgramData "FieldClimate\api-config.dpapi"
$installRoot = Split-Path $PSScriptRoot -Parent
$logRoot = Join-Path $env:ProgramData "FieldClimate\logs"
New-Item -ItemType Directory -Force -Path $logRoot | Out-Null

if (-not (Test-Path $configPath)) { throw "FieldClimate API configuration is missing." }
. (Join-Path $PSScriptRoot "FieldClimate-Dpapi.ps1")
$json = Unprotect-DpapiText -Path $configPath
if ([string]::IsNullOrWhiteSpace($json)) { throw "FieldClimate API configuration is missing or empty." }
$config = $json | ConvertFrom-Json
$json = $null

$env:ASPNETCORE_ENVIRONMENT = "Production"
$env:ConnectionStrings__FieldClimate = $config.connectionString
$json = $null
$config = $null
$exe = Join-Path $installRoot "api\FieldClimate.Api.exe"
if (-not (Test-Path $exe)) { throw "FieldClimate API executable was not found." }
$process = Start-Process -FilePath $exe -WorkingDirectory (Join-Path $installRoot "api") -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $logRoot "api.stdout.log") -RedirectStandardError (Join-Path $logRoot "api.stderr.log")
$exitCode = $process.ExitCode
$process.Dispose()
if ($exitCode -ne 0) {
    throw "FieldClimate API exited unexpectedly with code $exitCode."
}
