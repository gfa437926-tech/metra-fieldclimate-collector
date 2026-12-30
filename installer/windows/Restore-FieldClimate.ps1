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
$psql = $config.psqlPath
$pgRestore = Join-Path $pgBin "pg_restore.exe"
if (-not (Test-Path $pgRestore)) { throw "لم يتم العثور على pg_restore.exe بجانب أدوات PostgreSQL." }

$dialog = New-Object System.Windows.Forms.OpenFileDialog
$dialog.Title = "اختر نسخة FieldClimate الاحتياطية"
$dialog.Filter = "PostgreSQL custom backup (*.backup)|*.backup|All files (*.*)|*.*"
$dialog.CheckFileExists = $true
try {
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { exit 0 }
    $backupPath = $dialog.FileName
} finally {
    $dialog.Dispose()
}

$previousPassword = $env:PGPASSWORD
$tempGrantFile = $null
$targetDatabase = "fieldclimate_restore_" + (Get-Date).ToString("yyyyMMdd_HHmmss") + "_" + [Guid]::NewGuid().ToString("N").Substring(0, 6)
$adminUser = if ([string]::IsNullOrWhiteSpace($config.postgresAdminUser)) { "postgres" } else { $config.postgresAdminUser }

try {
    # Validate the archive before creating any database.
    $env:PGPASSWORD = $config.schemaOwnerPassword
    & $pgRestore --list $backupPath | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "ملف النسخة الاحتياطية غير صالح أو غير قابل للقراءة." }

    $decision = [System.Windows.Forms.MessageBox]::Show(
        ("ستتم استعادة النسخة إلى قاعدة تحقق جديدة باسم:" + [Environment]::NewLine + $targetDatabase + [Environment]::NewLine + [Environment]::NewLine + "لن يتم حذف قاعدة FieldClimate الحالية أو استبدالها. هل تريد المتابعة؟"),
        "استعادة تحقق آمنة - FieldClimate",
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Warning
    )
    if ($decision -ne [System.Windows.Forms.DialogResult]::Yes) { exit 0 }

    # Create a new database only. Never drop or overwrite an existing database.
    $env:PGPASSWORD = $config.postgresAdminPassword
    $createSql = "CREATE DATABASE $targetDatabase OWNER fieldclimate_app ENCODING 'UTF8' TEMPLATE template0"
    & $psql --host $config.postgresHost --port $config.postgresPort --username $adminUser --dbname "postgres" --set "ON_ERROR_STOP=1" --command $createSql
    if ($LASTEXITCODE -ne 0) { throw "تعذر إنشاء قاعدة التحقق الجديدة." }

    $env:PGPASSWORD = $config.schemaOwnerPassword
    & $pgRestore --host $config.postgresHost --port $config.postgresPort --username "fieldclimate_app" --dbname $targetDatabase --no-owner --no-acl --exit-on-error $backupPath
    if ($LASTEXITCODE -ne 0) { throw "فشلت استعادة البيانات إلى قاعدة التحقق $targetDatabase." }

    # Apply reviewed runtime grants after substituting only the generated database name.
    $installRoot = Split-Path $PSScriptRoot -Parent
    $permissionSource = Join-Path $installRoot "database\postgresql\002_runtime_permissions.sql"
    if (-not (Test-Path $permissionSource)) { throw "ملف صلاحيات PostgreSQL غير موجود." }
    $permissionSql = (Get-Content -Raw -Path $permissionSource).Replace("fieldclimate_local", $targetDatabase)
    $tempGrantFile = Join-Path $env:TEMP ("fieldclimate-restore-grants-" + [Guid]::NewGuid().ToString("N") + ".sql")
    Set-Content -Path $tempGrantFile -Value $permissionSql -Encoding UTF8

    $env:PGPASSWORD = $config.postgresAdminPassword
    & $psql --host $config.postgresHost --port $config.postgresPort --username $adminUser --dbname $targetDatabase --set "ON_ERROR_STOP=1" --file $tempGrantFile
    if ($LASTEXITCODE -ne 0) { throw "تمت استعادة البيانات لكن تعذر تطبيق صلاحيات قاعدة التحقق." }

    $env:PGPASSWORD = $config.apiPassword
    $countOutput = & $psql --host $config.postgresHost --port $config.postgresPort --username "fieldclimate_api" --dbname $targetDatabase --no-align --tuples-only --command "select count(*) from fieldclimate.stations"
    if ($LASTEXITCODE -ne 0) { throw "تمت الاستعادة لكن فشل اختبار قراءة المحطات بدور API." }
    $stationCount = ($countOutput -join "").Trim()

    [System.Windows.Forms.MessageBox]::Show(
        ("نجحت استعادة نسخة التحقق." + [Environment]::NewLine + "قاعدة التحقق: " + $targetDatabase + [Environment]::NewLine + "عدد المحطات المقروءة بدور API: " + $stationCount + [Environment]::NewLine + [Environment]::NewLine + "لم يتم تغيير قاعدة FieldClimate الحالية."),
        "استعادة تحقق - FieldClimate",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    ) | Out-Null
} catch {
    [System.Windows.Forms.MessageBox]::Show(
        ($_.Exception.Message + [Environment]::NewLine + [Environment]::NewLine + "إذا كانت قاعدة التحقق قد أُنشئت، فقد تُركت كما هي للفحص؛ لم يتم حذف أي قاعدة تلقائياً."),
        "تعذر إكمال استعادة FieldClimate",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
    exit 1
} finally {
    $env:PGPASSWORD = $previousPassword
    if ($tempGrantFile) { Remove-Item $tempGrantFile -Force -ErrorAction SilentlyContinue }
    $config = $null
}
