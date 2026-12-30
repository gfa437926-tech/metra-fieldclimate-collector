$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Windows.Forms
. (Join-Path $PSScriptRoot "FieldClimate-Dpapi.ps1")

$isAdministrator = [Security.Principal.WindowsPrincipal]::new(
    [Security.Principal.WindowsIdentity]::GetCurrent()
).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdministrator) {
    $powershellExe = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
    $arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"'
    $elevated = Start-Process -FilePath $powershellExe -ArgumentList $arguments -Verb RunAs -Wait -PassThru
    if ($null -eq $elevated) { exit 1 }
    exit $elevated.ExitCode
}

function Get-InstallerCredentials {
    $path = Join-Path $env:ProgramData "FieldClimate\installer-credentials.dpapi"
    if (-not (Test-Path $path)) { throw "بيانات إعداد قاعدة البيانات غير متاحة. شغّل مثبت FieldClimate لإكمال الإعداد." }
    $json = Unprotect-DpapiText -Path $path
    if ([string]::IsNullOrWhiteSpace($json)) {
        throw "ملف بيانات اعتماد قاعدة FieldClimate فارغ أو غير متاح."
    }
    try {
        return ($json | ConvertFrom-Json)
    } finally {
        $json = $null
    }
}

$config = Get-InstallerCredentials
$pgBin = Split-Path $config.psqlPath -Parent
$pgDump = Join-Path $pgBin "pg_dump.exe"
if (-not (Test-Path $pgDump)) { throw "لم يتم العثور على pg_dump.exe بجانب أدوات PostgreSQL." }

$dialog = New-Object System.Windows.Forms.SaveFileDialog
$dialog.Title = "حفظ نسخة احتياطية من FieldClimate"
$dialog.Filter = "PostgreSQL custom backup (*.backup)|*.backup|All files (*.*)|*.*"
$dialog.FileName = "fieldclimate-$((Get-Date).ToString('yyyyMMdd-HHmmss')).backup"
$dialog.OverwritePrompt = $true
try {
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { exit 0 }
    $backupPath = $dialog.FileName
} finally {
    $dialog.Dispose()
}

$previousPassword = $env:PGPASSWORD
try {
    $env:PGPASSWORD = $config.schemaOwnerPassword
    & $pgDump --host $config.postgresHost --port $config.postgresPort --username "fieldclimate_app" --dbname "fieldclimate_local" --format custom --no-owner --no-acl --file $backupPath
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $backupPath) -or (Get-Item $backupPath).Length -le 0) {
        throw "فشل إنشاء النسخة الاحتياطية. لم يتم تأكيد اكتمال الملف."
    }
    [System.Windows.Forms.MessageBox]::Show(
        ("تم إنشاء النسخة الاحتياطية بنجاح:" + [Environment]::NewLine + $backupPath + [Environment]::NewLine + [Environment]::NewLine + "النسخة بصيغة PostgreSQL custom، ولا تحتوي على كلمات مرور الاتصال."),
        "نسخ احتياطي - FieldClimate",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    ) | Out-Null
} finally {
    $env:PGPASSWORD = $previousPassword
    $config = $null
}
