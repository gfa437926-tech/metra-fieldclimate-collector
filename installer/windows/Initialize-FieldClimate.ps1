param(
    [string]$PostgresHost = "127.0.0.1",
    [int]$PostgresPort = 5432,
    [string]$PostgresAdmin = "postgres"
)

$ErrorActionPreference = "Stop"
$script:InstallerLogPath = Join-Path $env:ProgramData "FieldClimate\logs\installer-setup.log"
function Write-InstallerStage([string]$Stage) {
    # Accept fixed stage identifiers only; never write credentials, URLs, DSNs or exception text.
    if ([string]::IsNullOrWhiteSpace($Stage) -or $Stage -notmatch '^[A-Z0-9_ -]{1,80}
Add-Type -AssemblyName System.Drawing
. (Join-Path $PSScriptRoot "FieldClimate-Dpapi.ps1")
Write-InstallerStage "WINFORMS_AND_DPAPI_READY"

function Read-TextDialog([string]$title, [string]$label, [string]$initialValue = "") {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = $title
    $form.Size = New-Object System.Drawing.Size(470, 180)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $caption = New-Object System.Windows.Forms.Label
    $caption.Text = $label
    $caption.AutoSize = $true
    $caption.Location = New-Object System.Drawing.Point(18, 18)
    $form.Controls.Add($caption)

    $input = New-Object System.Windows.Forms.TextBox
    $input.Location = New-Object System.Drawing.Point(18, 48)
    $input.Size = New-Object System.Drawing.Size(415, 25)
    $input.Text = $initialValue
    $form.Controls.Add($input)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = "متابعة"
    $ok.Location = New-Object System.Drawing.Point(270, 92)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $form.Controls.Add($ok)

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = "إلغاء"
    $cancel.Location = New-Object System.Drawing.Point(355, 92)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.Controls.Add($cancel)
    $form.AcceptButton = $ok
    $form.CancelButton = $cancel

    $result = $form.ShowDialog()
    $value = if ($result -eq [System.Windows.Forms.DialogResult]::OK) { $input.Text.Trim() } else { $null }
    $input.Clear()
    $form.Dispose()
    return $value
}

function Read-ApiTierDialog([int]$CurrentDays = 31) {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = "مستوى اشتراك FieldClimate API"
    $form.Size = New-Object System.Drawing.Size(540, 245)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $caption = New-Object System.Windows.Forms.Label
    $caption.Text = "اختر الطبقة المفعّلة في حساب FieldClimate. الاختيار لا يغيّر الاشتراك لدى المزود:"
    $caption.AutoSize = $true
    $caption.Location = New-Object System.Drawing.Point(18, 18)
    $form.Controls.Add($caption)

    $combo = New-Object System.Windows.Forms.ComboBox
    $combo.DropDownStyle = "DropDownList"
    $combo.Location = New-Object System.Drawing.Point(18, 55)
    $combo.Size = New-Object System.Drawing.Size(490, 28)
    [void]$combo.Items.Add("Tier 1 — آخر 31 يوماً — حتى 48 طلباً يومياً لكل محطة")
    [void]$combo.Items.Add("Tier 2 — آخر 365 يوماً — حتى 500 طلب يومياً لكل محطة")
    [void]$combo.Items.Add("Tier 3 — كامل السجل — حتى 1500 طلب يومياً لكل محطة")
    if ($CurrentDays -gt 365) {
        $combo.SelectedIndex = 2
    } elseif ($CurrentDays -gt 31) {
        $combo.SelectedIndex = 1
    } else {
        $combo.SelectedIndex = 0
    }
    $form.Controls.Add($combo)

    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = "سيُقسّم الجلب التاريخي تلقائياً إلى طلبات متتابعة لا تتجاوز 60 يوماً."
    $hint.AutoSize = $true
    $hint.Location = New-Object System.Drawing.Point(18, 98)
    $form.Controls.Add($hint)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = "متابعة"
    $ok.Location = New-Object System.Drawing.Point(350, 145)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $form.Controls.Add($ok)

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = "إلغاء"
    $cancel.Location = New-Object System.Drawing.Point(430, 145)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.Controls.Add($cancel)
    $form.AcceptButton = $ok
    $form.CancelButton = $cancel

    try {
        if ($form.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
            return $null
        }
        switch ($combo.SelectedIndex) {
            0 {
                return [pscustomobject]@{
                    Name = "Tier 1"
                    DataAccessDays = 31
                    LookbackDays = 30
                    FetchChunkDays = 31
                    IntervalSeconds = 7200
                }
            }
            1 {
                return [pscustomobject]@{
                    Name = "Tier 2"
                    DataAccessDays = 365
                    LookbackDays = 365
                    FetchChunkDays = 60
                    IntervalSeconds = 7200
                }
            }
            2 {
                return [pscustomobject]@{
                    Name = "Tier 3"
                    DataAccessDays = 36500
                    LookbackDays = 36500
                    FetchChunkDays = 60
                    IntervalSeconds = 7200
                }
            }
        }
    } finally {
        $form.Dispose()
    }
}

function Read-SecretDialog([string]$title, [string]$label, [bool]$masked = $true) {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = $title
    $form.Size = New-Object System.Drawing.Size(470, 180)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $caption = New-Object System.Windows.Forms.Label
    $caption.Text = $label
    $caption.AutoSize = $true
    $caption.Location = New-Object System.Drawing.Point(18, 18)
    $form.Controls.Add($caption)

    $input = New-Object System.Windows.Forms.TextBox
    $input.Location = New-Object System.Drawing.Point(18, 48)
    $input.Size = New-Object System.Drawing.Size(415, 25)
    $input.UseSystemPasswordChar = $masked
    $form.Controls.Add($input)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = "متابعة"
    $ok.Location = New-Object System.Drawing.Point(270, 92)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $form.Controls.Add($ok)

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = "إلغاء"
    $cancel.Location = New-Object System.Drawing.Point(355, 92)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.Controls.Add($cancel)
    $form.AcceptButton = $ok
    $form.CancelButton = $cancel

    $result = $form.ShowDialog()
    $value = if ($result -eq [System.Windows.Forms.DialogResult]::OK) { $input.Text } else { $null }
    $input.Clear()
    $form.Dispose()
    return $value
}

function New-RandomDatabasePassword {
    $bytes = New-Object byte[] 36
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    return [Convert]::ToBase64String($bytes).TrimEnd("=").Replace("+", "-").Replace("/", "_")
}

function Invoke-Psql([string]$Executable, [string]$Database, [string]$User, [string]$Password, [string[]]$Arguments) {
    $previousPassword = $env:PGPASSWORD
    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $env:PGPASSWORD = $Password

        # Windows PowerShell 5.1 converts native stderr (including PostgreSQL NOTICE)
        # into ErrorRecord objects. Do not let the script-wide Stop preference abort
        # a successful psql command; decide success by the native process exit code.
        $ErrorActionPreference = "Continue"
        $output = & $Executable -h $PostgresHost -p $PostgresPort -U $User -d $Database @Arguments 2>&1
        $exitCode = $LASTEXITCODE

        if ($exitCode -ne 0) {
            throw "PostgreSQL command failed (exit $exitCode): $($output -join [Environment]::NewLine)"
        }
        return $output
    } finally {
        $ErrorActionPreference = $previousErrorActionPreference
        $env:PGPASSWORD = $previousPassword
    }
}

try {
    Write-InstallerStage "DATA_DIRECTORY_PREPARATION"
    $dataRoot = Join-Path $env:ProgramData "FieldClimate"
    New-Item -ItemType Directory -Force -Path $dataRoot | Out-Null
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($identity, "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule("SYSTEM", "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule([System.Security.Principal.SecurityIdentifier]::new("S-1-5-32-544"), "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    Set-Acl -Path $dataRoot -AclObject $acl
    Write-InstallerStage "DATA_DIRECTORY_READY"
    Write-InstallerStage "PROTECTED_CONFIGURATION_READ_START"

    $bootstrapSecretPath = Join-Path $dataRoot "postgres-admin.bootstrap.dpapi"
    $installerCredentialsPath = Join-Path $dataRoot "installer-credentials.dpapi"
    $pendingInstallerCredentialsPath = Join-Path $dataRoot "installer-credentials.pending.dpapi"
    $apiConfigPath = Join-Path $dataRoot "api-config.dpapi"
    $workerConfigPath = Join-Path $dataRoot "worker-config.dpapi"

    $existingInstallerCredentials = $null
    foreach ($credentialsPath in @($installerCredentialsPath, $pendingInstallerCredentialsPath)) {
        if (-not (Test-Path $credentialsPath)) { continue }
        try {
            $stored = Unprotect-DpapiText $credentialsPath
            if ($stored) {
                $existingInstallerCredentials = $stored | ConvertFrom-Json
                break
            }
        } catch {
            $existingInstallerCredentials = $null
        }
    }

    $apiTier = $null
    $existingWorkerConfig = $null
    if (Test-Path $workerConfigPath) {
        try {
            $stored = Unprotect-DpapiText $workerConfigPath
            if ($stored) { $existingWorkerConfig = $stored | ConvertFrom-Json }
        } catch {
            $existingWorkerConfig = $null
        }
    }

    Write-InstallerStage "PROTECTED_CONFIGURATION_READ_COMPLETE"
    Write-InstallerStage "POSTGRESQL_DISCOVERY_START"
    $postgresBootstrap = & (Join-Path $PSScriptRoot "Ensure-PostgreSQL.ps1") -PostgresHost $PostgresHost -PreferredPort $PostgresPort
    if (-not $postgresBootstrap -or -not $postgresBootstrap.PsqlPath) {
        throw "تعذر تجهيز PostgreSQL المحلي."
    }
    $PostgresPort = [int]$postgresBootstrap.Port
    $psqlPath = $postgresBootstrap.PsqlPath
    Write-InstallerStage "POSTGRESQL_DISCOVERY_COMPLETE"

    if ($postgresBootstrap.Installed) {
        $PostgresAdmin = "postgres"
        $adminPassword = $postgresBootstrap.AdminPassword
        Protect-DpapiText $bootstrapSecretPath $adminPassword
    } else {
        if ($existingInstallerCredentials -and $existingInstallerCredentials.postgresAdminUser) {
            $PostgresAdmin = $existingInstallerCredentials.postgresAdminUser
        } else {
            Write-InstallerStage "PROMPT_POSTGRES_ADMIN_USERNAME"
            $PostgresAdmin = Read-TextDialog "إعداد قاعدة FieldClimate" "أدخل اسم مستخدم PostgreSQL الإداري:" "postgres"
            if ([string]::IsNullOrWhiteSpace($PostgresAdmin)) { throw "اسم مستخدم PostgreSQL الإداري مطلوب." }
        }

        if ($existingInstallerCredentials -and $existingInstallerCredentials.postgresAdminPassword) {
            $adminPassword = $existingInstallerCredentials.postgresAdminPassword
        } elseif (Test-Path $bootstrapSecretPath) {
            $adminPassword = Unprotect-DpapiText $bootstrapSecretPath
        } else {
            Write-InstallerStage "PROMPT_POSTGRES_ADMIN_PASSWORD"
            $adminPassword = Read-SecretDialog "إعداد قاعدة FieldClimate" "أدخل كلمة مرور مستخدم PostgreSQL الإداري ($PostgresAdmin):"
            if ([string]::IsNullOrWhiteSpace($adminPassword)) { exit 2 }
        }
    }

    Write-InstallerStage "POSTGRES_CREDENTIAL_VERIFICATION_START"
    try {
        Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-c", "select 1") | Out-Null
    } catch {
        Write-InstallerStage "PROMPT_POSTGRES_ADMIN_PASSWORD_RETRY"
        $adminPassword = Read-SecretDialog "إعادة التحقق من PostgreSQL" "تعذر استخدام كلمة المرور المحفوظة. أدخل كلمة مرور مستخدم PostgreSQL الإداري ($PostgresAdmin):"
        if ([string]::IsNullOrWhiteSpace($adminPassword)) { throw "لم يتم توفير كلمة مرور PostgreSQL الإدارية." }
        Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-c", "select 1") | Out-Null
    }
    Write-InstallerStage "POSTGRES_CREDENTIALS_VERIFIED"

    $serverVersionOutput = Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @(
        "-t", "-A", "-c", "SHOW server_version_num"
    )
    $serverVersionText = ($serverVersionOutput -join "").Trim()
    $serverVersionNumber = 0
    if (-not [int]::TryParse($serverVersionText, [ref]$serverVersionNumber)) {
        throw "تعذر تحديد إصدار خادم PostgreSQL الحالي؛ لم يتم تعديل قاعدة البيانات."
    }
    if ($serverVersionNumber -lt 150000) {
        $detectedMajor = [Math]::Floor($serverVersionNumber / 10000)
        throw "يتطلب التطبيق PostgreSQL 15 أو أحدث. الخادم الحالي هو PostgreSQL $detectedMajor. لن تتم ترقية الخادم أو تعديل قاعدة البيانات تلقائياً."
    }

    Write-InstallerStage "POSTGRES_VERSION_VERIFIED"
    if ($existingWorkerConfig -and $existingWorkerConfig.clientId -and $existingWorkerConfig.clientSecret) {
        $clientId = $existingWorkerConfig.clientId
        $clientSecret = $existingWorkerConfig.clientSecret
    } else {
        Write-InstallerStage "PROMPT_OAUTH_CLIENT_ID"
        $clientId = Read-SecretDialog "بيانات FieldClimate" "أدخل OAuth Client ID:" $false
        if ([string]::IsNullOrWhiteSpace($clientId)) { throw "OAuth Client ID مطلوب." }
        Write-InstallerStage "PROMPT_OAUTH_CLIENT_SECRET"
        $clientSecret = Read-SecretDialog "بيانات FieldClimate" "أدخل OAuth Client Secret:"
        if ([string]::IsNullOrWhiteSpace($clientSecret)) { throw "OAuth Client Secret مطلوب." }
    }

    Write-InstallerStage "OAUTH_CONFIGURATION_READY"
    $currentAccessDays = 31
    if ($existingWorkerConfig -and $existingWorkerConfig.dataAccessDays) {
        $currentAccessDays = [int]$existingWorkerConfig.dataAccessDays
    } elseif ($existingInstallerCredentials -and $existingInstallerCredentials.apiDataAccessDays) {
        $currentAccessDays = [int]$existingInstallerCredentials.apiDataAccessDays
    }
    Write-InstallerStage "PROMPT_API_TIER"
    $apiTier = Read-ApiTierDialog $currentAccessDays
    if (-not $apiTier) { throw "تم إلغاء اختيار طبقة API." }
    Write-InstallerStage "API_TIER_SELECTED"

    # Refuse to take over an unrelated database or an orphaned set of service roles.
    Write-InstallerStage "DATABASE_INSPECTION_START"
    $databaseExists = Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @(
        "-t", "-A", "-c",
        "select 1 from pg_database where datname='fieldclimate_local'"
    )
    $databasePresent = (($databaseExists -join "").Trim() -eq "1")
    $databaseState = "missing"
    if ($databasePresent) {
        $migrationTableResult = Invoke-Psql $psqlPath "fieldclimate_local" $PostgresAdmin $adminPassword @(
            "-t", "-A", "-c",
            "select coalesce(to_regclass('fieldclimate.schema_migrations')::text, '')"
        )
        $migrationTableExists = -not [string]::IsNullOrWhiteSpace(($migrationTableResult -join "").Trim())

        if ($migrationTableExists) {
            $databaseStateResult = Invoke-Psql $psqlPath "fieldclimate_local" $PostgresAdmin $adminPassword @(
                "-t", "-A", "-c",
                "select case when exists (select 1 from fieldclimate.schema_migrations where version='001_initial_schema') and to_regclass('fieldclimate.stations') is not null and to_regclass('fieldclimate.readings') is not null and to_regclass('fieldclimate.sync_runs') is not null and to_regclass('fieldclimate.sync_state') is not null then 'managed' else 'occupied' end"
            )
        } else {
            $databaseStateResult = Invoke-Psql $psqlPath "fieldclimate_local" $PostgresAdmin $adminPassword @(
                "-t", "-A", "-c",
                "select case when to_regnamespace('fieldclimate') is not null or exists (select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname not in ('pg_catalog','information_schema','pg_toast') and c.relkind in ('r','p','v','m','S','f') and c.relname not like 'pg_%') then 'occupied' else 'empty' end"
            )
        }

        $databaseState = (($databaseStateResult -join "").Trim())
        if ($databaseState -eq "occupied") {
            throw "قاعدة fieldclimate_local موجودة وتحتوي على مخطط أو جداول غير معروفة أو ناقصة. لن يتم تغيير ملكيتها أو صلاحياتها تلقائياً."
        }
        if ($databaseState -eq "managed" -and -not $existingInstallerCredentials) {
            throw "قاعدة FieldClimate موجودة، لكن ملف بيانات اعتماد التثبيت غير متاح. أوقفنا التعديل لحماية البيانات؛ يلزم استعادة بيانات اعتماد التثبيت أو مراجعتها."
        }
    }

    $existingRoleCount = Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @(
        "-t", "-A", "-c",
        "select count(*) from pg_roles where rolname in ('fieldclimate_app','fieldclimate_api','fieldclimate_worker')"
    )
    $roleCount = [int](($existingRoleCount -join "").Trim())
    if ($roleCount -gt 0 -and -not $existingInstallerCredentials) {
        throw "تم العثور على أدوار قاعدة بيانات تحمل أسماء FieldClimate دون ملف اعتماد محمي معروف. أوقفنا تدوير كلمات المرور التلقائي لحمايتها."
    }

    Write-InstallerStage "DATABASE_INSPECTION_COMPLETE"
    $appPassword = if ($existingInstallerCredentials -and $existingInstallerCredentials.schemaOwnerPassword) {
        $existingInstallerCredentials.schemaOwnerPassword
    } else { New-RandomDatabasePassword }
    $apiPassword = if ($existingInstallerCredentials -and $existingInstallerCredentials.apiPassword) {
        $existingInstallerCredentials.apiPassword
    } else { New-RandomDatabasePassword }
    $workerPassword = if ($existingInstallerCredentials -and $existingInstallerCredentials.workerPassword) {
        $existingInstallerCredentials.workerPassword
    } else { New-RandomDatabasePassword }

    Write-InstallerStage "DATABASE_CONFIGURATION_PREPARED"
    # Persist role credentials before changing PostgreSQL so a failed first install can resume safely.
    $pendingInstallerCredentials = @{
        postgresAdminPassword = $adminPassword
        schemaOwnerPassword = $appPassword
        apiPassword = $apiPassword
        workerPassword = $workerPassword
        postgresHost = $PostgresHost
        postgresPort = $PostgresPort
        postgresAdminUser = $PostgresAdmin
        postgresServerVersion = $serverVersionNumber
        psqlPath = $psqlPath
        database = "fieldclimate_local"
        apiTierName = $apiTier.Name
        apiDataAccessDays = $apiTier.DataAccessDays
        apiLookbackDays = $apiTier.LookbackDays
        apiFetchChunkDays = $apiTier.FetchChunkDays
        apiSyncIntervalSeconds = $apiTier.IntervalSeconds
    } | ConvertTo-Json -Compress
    Protect-DpapiText $pendingInstallerCredentialsPath $pendingInstallerCredentials
    $pendingInstallerCredentials = $null
    Write-InstallerStage "PENDING_CREDENTIALS_SAVED"

    $dataRoot = Join-Path $env:ProgramData "FieldClimate"
    New-Item -ItemType Directory -Force -Path $dataRoot | Out-Null
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($identity, "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule("SYSTEM", "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule([System.Security.Principal.SecurityIdentifier]::new("S-1-5-32-544"), "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    Set-Acl -Path $dataRoot -AclObject $acl

    Write-InstallerStage "DATABASE_SCHEMA_AND_ROLES_APPLY_START"
    $roleSql = @'
DO $roles$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'fieldclimate_app') THEN
        EXECUTE format('ALTER ROLE fieldclimate_app WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__APP_PASSWORD__');
    ELSE
        EXECUTE format('CREATE ROLE fieldclimate_app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__APP_PASSWORD__');
    END IF;

    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'fieldclimate_api') THEN
        EXECUTE format('ALTER ROLE fieldclimate_api WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__API_PASSWORD__');
    ELSE
        EXECUTE format('CREATE ROLE fieldclimate_api LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__API_PASSWORD__');
    END IF;

    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'fieldclimate_worker') THEN
        EXECUTE format('ALTER ROLE fieldclimate_worker WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__WORKER_PASSWORD__');
    ELSE
        EXECUTE format('CREATE ROLE fieldclimate_worker LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__WORKER_PASSWORD__');
    END IF;
END
$roles$;
'@
    $roleSql = $roleSql.Replace("__APP_PASSWORD__", $appPassword)
    $roleSql = $roleSql.Replace("__API_PASSWORD__", $apiPassword)
    $roleSql = $roleSql.Replace("__WORKER_PASSWORD__", $workerPassword)
    $roleFile = Join-Path $dataRoot ("bootstrap-role-" + [Guid]::NewGuid().ToString("N") + ".sql")
    Set-Content -Path $roleFile -Value $roleSql -Encoding ASCII
    try {
        Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-f", $roleFile) | Out-Null
    } finally {
        Remove-Item $roleFile -Force -ErrorAction SilentlyContinue
    }

    if (-not $databasePresent) {
        Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-c", "CREATE DATABASE fieldclimate_local OWNER fieldclimate_app ENCODING 'UTF8' TEMPLATE template0") | Out-Null
    } elseif ($databaseState -eq "empty" -or $databaseState -eq "managed") {
        Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-c", "ALTER DATABASE fieldclimate_local OWNER TO fieldclimate_app") | Out-Null
    } else {
        throw "حالة قاعدة fieldclimate_local غير معروفة؛ تم إيقاف إعدادها."
    }

    $installRoot = Split-Path $PSScriptRoot -Parent
    $migration = Join-Path $installRoot "database\postgresql\001_initial_schema.sql"
    if (-not (Test-Path $migration)) { throw "ملف مخطط PostgreSQL غير موجود." }

    Invoke-Psql $psqlPath "fieldclimate_local" "fieldclimate_app" $appPassword @(
        "-v", "ON_ERROR_STOP=1", "-f", $migration
    ) | Out-Null

    $permissionsScript = Join-Path $installRoot "database\postgresql\002_runtime_permissions.sql"
    if (-not (Test-Path $permissionsScript)) { throw "ملف صلاحيات PostgreSQL غير موجود." }
    Invoke-Psql $psqlPath "fieldclimate_local" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-f", $permissionsScript) | Out-Null
    Write-InstallerStage "DATABASE_SCHEMA_AND_PERMISSIONS_APPLIED"

    $workerDsn = "postgresql://fieldclimate_worker:" + $workerPassword + "@" + $PostgresHost + ":" + $PostgresPort + "/fieldclimate_local"
    $apiConnectionString = "Host=$PostgresHost;Port=$PostgresPort;Database=fieldclimate_local;Username=fieldclimate_api;Password=$apiPassword;Pooling=true"
    # Split app runtime secrets so the API launcher never reads worker/OAuth/admin credentials.
    $apiConfiguration = @{
        connectionString = $apiConnectionString
    } | ConvertTo-Json -Compress

    $workerConfiguration = @{
        postgresDsn = $workerDsn
        clientId = $clientId
        clientSecret = $clientSecret
        tokenUrl = "https://oauth.fieldclimate.com/token"
        apiBase = "https://api.fieldclimate.com/v2"
        dataAccessDays = $apiTier.DataAccessDays
        lookbackDays = $apiTier.LookbackDays
        fetchChunkDays = $apiTier.FetchChunkDays
        syncIntervalSeconds = $apiTier.IntervalSeconds
        timezoneCacheDays = 7
    } | ConvertTo-Json -Compress

    $installerCredentials = @{
        postgresAdminPassword = $adminPassword
        schemaOwnerPassword = $appPassword
        apiPassword = $apiPassword
        workerPassword = $workerPassword
        postgresHost = $PostgresHost
        postgresPort = $PostgresPort
        postgresAdminUser = $PostgresAdmin
        psqlPath = $psqlPath
        database = "fieldclimate_local"
        apiTierName = $apiTier.Name
        apiDataAccessDays = $apiTier.DataAccessDays
        apiLookbackDays = $apiTier.LookbackDays
        apiFetchChunkDays = $apiTier.FetchChunkDays
        apiSyncIntervalSeconds = $apiTier.IntervalSeconds
    } | ConvertTo-Json -Compress

    Write-InstallerStage "RUNTIME_CONFIGURATION_PROTECT_START"
    Protect-DpapiText $apiConfigPath $apiConfiguration
    Protect-DpapiText $workerConfigPath $workerConfiguration
    Protect-DpapiText $installerCredentialsPath $installerCredentials
    Write-InstallerStage "RUNTIME_CONFIGURATION_PROTECTED"
    Remove-Item $pendingInstallerCredentialsPath -Force -ErrorAction SilentlyContinue
    Remove-Item $bootstrapSecretPath -Force -ErrorAction SilentlyContinue
    $adminPassword = $null
    $appPassword = $null
    $apiPassword = $null
    $workerPassword = $null
    $workerDsn = $null
    $apiConnectionString = $null
    $clientSecret = $null
    $apiConfiguration = $null
    $workerConfiguration = $null
    $installerCredentials = $null
    $existingInstallerCredentials = $null
    $existingWorkerConfig = $null

    Write-InstallerStage "SCHEDULED_TASK_REGISTRATION_START"
    $powershell = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
    $apiLauncher = Join-Path $PSScriptRoot "Start-FieldClimate-Api.ps1"
    $workerLauncher = Join-Path $PSScriptRoot "Start-FieldClimate-Worker.ps1"
    $trigger = New-ScheduledTaskTrigger -AtStartup
    $principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet -RestartCount 5 -RestartInterval (New-TimeSpan -Minutes 1) -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries

    $apiAction = New-ScheduledTaskAction -Execute $powershell -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $apiLauncher + '"')
    $workerAction = New-ScheduledTaskAction -Execute $powershell -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $workerLauncher + '"')
    Register-ScheduledTask -TaskName "FieldClimate Local API" -Action $apiAction -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
    Register-ScheduledTask -TaskName "FieldClimate Sync Worker" -Action $workerAction -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
    Start-ScheduledTask -TaskName "FieldClimate Local API"
    Start-ScheduledTask -TaskName "FieldClimate Sync Worker"
    Write-InstallerStage "SCHEDULED_TASKS_STARTED"

    Write-InstallerStage "API_HEALTH_CHECK_START"
    $apiHealthy = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        try {
            $health = Invoke-RestMethod -Uri "http://127.0.0.1:5187/api/v1/health" -TimeoutSec 2
            if ($health.status -eq "healthy" -and $health.database -eq "fieldclimate_local") {
                $apiHealthy = $true
                break
            }
        } catch {
            Start-Sleep -Seconds 1
        }
    }
    if (-not $apiHealthy) {
        throw "تم إعداد قاعدة البيانات، لكن API المحلية لم تبدأ بنجاح. راجع سجل FieldClimate."
    }

    Write-InstallerStage "API_HEALTHY"
    Write-InstallerStage "WEB_ROOT_CHECK_START"
    try {
        $webResponse = Invoke-WebRequest -Uri "http://127.0.0.1:5187/" -TimeoutSec 5 -UseBasicParsing
        if ($webResponse.StatusCode -ne 200 -or $webResponse.Content -notmatch "flutter_bootstrap") {
            throw "Flutter web root did not return its expected entry page."
        }
    } catch {
        throw "بدأت API لكن لم يتم تقديم تطبيق الويب المحلي بصورة صحيحة. تحقق من ملفات wwwroot داخل حزمة التثبيت."
    }

    Write-InstallerStage "WEB_ROOT_HEALTHY"
    Write-InstallerStage "ANDROID_INSTALL_CHECK_START"
    $androidInstaller = Join-Path $PSScriptRoot "Install-FieldClimate-Android.ps1"
    if (Test-Path $androidInstaller) {
        & $powershell -NoProfile -ExecutionPolicy Bypass -File $androidInstaller -QuietIfNoDevice
        if ($LASTEXITCODE -ne 0) {
            [System.Windows.Forms.MessageBox]::Show(
                "اكتمل إعداد قاعدة البيانات وخادم Windows، لكن لم يكتمل تثبيت APK على الهاتف. يمكنك إعادة المحاولة من اختصار تثبيت Android في قائمة ابدأ.",
                "FieldClimate - تثبيت Android",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning
            ) | Out-Null
        }
    }

    Write-InstallerStage "INITIALIZATION_SUCCEEDED"
    [System.Windows.Forms.MessageBox]::Show(
        "تم إنشاء قاعدة FieldClimate المحلية وحفظ بيانات الاتصال بصورة مشفرة. سيبدأ خادما التطبيق والمزامنة تلقائياً عند تشغيل Windows، دون الحاجة إلى تسجيل دخول حساب Administrator. إذا لم يكن هاتف Android متصلاً ومصرحاً به عبر USB أثناء الإعداد، استخدم اختصار تثبيت Android من قائمة ابدأ لاحقاً.",
        "FieldClimate",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    ) | Out-Null
} catch {
    $failureLine = 0
    try { $failureLine = [int]$_.InvocationInfo.ScriptLineNumber } catch { }
    Write-InstallerStage ("INITIALIZATION_FAILED_AT_LINE_{0}" -f $failureLine)
    [System.Windows.Forms.MessageBox]::Show(
        $_.Exception.Message,
        "تعذر إكمال إعداد FieldClimate",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
    exit 1
}
) {
        return
    }
    try {
        $logDirectory = Split-Path -Parent $script:InstallerLogPath
        New-Item -ItemType Directory -Force -Path $logDirectory | Out-Null
        $line = "{0} {1}{2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"), $Stage, [Environment]::NewLine
        [System.IO.File]::AppendAllText(
            $script:InstallerLogPath,
            $line,
            [System.Text.UTF8Encoding]::new($false)
        )
    } catch {
        # Diagnostics must never prevent installation from proceeding.
    }
}
Write-InstallerStage "INITIALIZER_STARTED"

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
. (Join-Path $PSScriptRoot "FieldClimate-Dpapi.ps1")

function Read-TextDialog([string]$title, [string]$label, [string]$initialValue = "") {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = $title
    $form.Size = New-Object System.Drawing.Size(470, 180)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $caption = New-Object System.Windows.Forms.Label
    $caption.Text = $label
    $caption.AutoSize = $true
    $caption.Location = New-Object System.Drawing.Point(18, 18)
    $form.Controls.Add($caption)

    $input = New-Object System.Windows.Forms.TextBox
    $input.Location = New-Object System.Drawing.Point(18, 48)
    $input.Size = New-Object System.Drawing.Size(415, 25)
    $input.Text = $initialValue
    $form.Controls.Add($input)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = "متابعة"
    $ok.Location = New-Object System.Drawing.Point(270, 92)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $form.Controls.Add($ok)

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = "إلغاء"
    $cancel.Location = New-Object System.Drawing.Point(355, 92)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.Controls.Add($cancel)
    $form.AcceptButton = $ok
    $form.CancelButton = $cancel

    $result = $form.ShowDialog()
    $value = if ($result -eq [System.Windows.Forms.DialogResult]::OK) { $input.Text.Trim() } else { $null }
    $input.Clear()
    $form.Dispose()
    return $value
}

function Read-ApiTierDialog([int]$CurrentDays = 31) {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = "مستوى اشتراك FieldClimate API"
    $form.Size = New-Object System.Drawing.Size(540, 245)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $caption = New-Object System.Windows.Forms.Label
    $caption.Text = "اختر الطبقة المفعّلة في حساب FieldClimate. الاختيار لا يغيّر الاشتراك لدى المزود:"
    $caption.AutoSize = $true
    $caption.Location = New-Object System.Drawing.Point(18, 18)
    $form.Controls.Add($caption)

    $combo = New-Object System.Windows.Forms.ComboBox
    $combo.DropDownStyle = "DropDownList"
    $combo.Location = New-Object System.Drawing.Point(18, 55)
    $combo.Size = New-Object System.Drawing.Size(490, 28)
    [void]$combo.Items.Add("Tier 1 — آخر 31 يوماً — حتى 48 طلباً يومياً لكل محطة")
    [void]$combo.Items.Add("Tier 2 — آخر 365 يوماً — حتى 500 طلب يومياً لكل محطة")
    [void]$combo.Items.Add("Tier 3 — كامل السجل — حتى 1500 طلب يومياً لكل محطة")
    if ($CurrentDays -gt 365) {
        $combo.SelectedIndex = 2
    } elseif ($CurrentDays -gt 31) {
        $combo.SelectedIndex = 1
    } else {
        $combo.SelectedIndex = 0
    }
    $form.Controls.Add($combo)

    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = "سيُقسّم الجلب التاريخي تلقائياً إلى طلبات متتابعة لا تتجاوز 60 يوماً."
    $hint.AutoSize = $true
    $hint.Location = New-Object System.Drawing.Point(18, 98)
    $form.Controls.Add($hint)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = "متابعة"
    $ok.Location = New-Object System.Drawing.Point(350, 145)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $form.Controls.Add($ok)

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = "إلغاء"
    $cancel.Location = New-Object System.Drawing.Point(430, 145)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.Controls.Add($cancel)
    $form.AcceptButton = $ok
    $form.CancelButton = $cancel

    try {
        if ($form.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
            return $null
        }
        switch ($combo.SelectedIndex) {
            0 {
                return [pscustomobject]@{
                    Name = "Tier 1"
                    DataAccessDays = 31
                    LookbackDays = 30
                    FetchChunkDays = 31
                    IntervalSeconds = 7200
                }
            }
            1 {
                return [pscustomobject]@{
                    Name = "Tier 2"
                    DataAccessDays = 365
                    LookbackDays = 365
                    FetchChunkDays = 60
                    IntervalSeconds = 7200
                }
            }
            2 {
                return [pscustomobject]@{
                    Name = "Tier 3"
                    DataAccessDays = 36500
                    LookbackDays = 36500
                    FetchChunkDays = 60
                    IntervalSeconds = 7200
                }
            }
        }
    } finally {
        $form.Dispose()
    }
}

function Read-SecretDialog([string]$title, [string]$label, [bool]$masked = $true) {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = $title
    $form.Size = New-Object System.Drawing.Size(470, 180)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $caption = New-Object System.Windows.Forms.Label
    $caption.Text = $label
    $caption.AutoSize = $true
    $caption.Location = New-Object System.Drawing.Point(18, 18)
    $form.Controls.Add($caption)

    $input = New-Object System.Windows.Forms.TextBox
    $input.Location = New-Object System.Drawing.Point(18, 48)
    $input.Size = New-Object System.Drawing.Size(415, 25)
    $input.UseSystemPasswordChar = $masked
    $form.Controls.Add($input)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = "متابعة"
    $ok.Location = New-Object System.Drawing.Point(270, 92)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $form.Controls.Add($ok)

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = "إلغاء"
    $cancel.Location = New-Object System.Drawing.Point(355, 92)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.Controls.Add($cancel)
    $form.AcceptButton = $ok
    $form.CancelButton = $cancel

    $result = $form.ShowDialog()
    $value = if ($result -eq [System.Windows.Forms.DialogResult]::OK) { $input.Text } else { $null }
    $input.Clear()
    $form.Dispose()
    return $value
}

function New-RandomDatabasePassword {
    $bytes = New-Object byte[] 36
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    return [Convert]::ToBase64String($bytes).TrimEnd("=").Replace("+", "-").Replace("/", "_")
}

function Invoke-Psql([string]$Executable, [string]$Database, [string]$User, [string]$Password, [string[]]$Arguments) {
    $previousPassword = $env:PGPASSWORD
    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $env:PGPASSWORD = $Password

        # Windows PowerShell 5.1 converts native stderr (including PostgreSQL NOTICE)
        # into ErrorRecord objects. Do not let the script-wide Stop preference abort
        # a successful psql command; decide success by the native process exit code.
        $ErrorActionPreference = "Continue"
        $output = & $Executable -h $PostgresHost -p $PostgresPort -U $User -d $Database @Arguments 2>&1
        $exitCode = $LASTEXITCODE

        if ($exitCode -ne 0) {
            throw "PostgreSQL command failed (exit $exitCode): $($output -join [Environment]::NewLine)"
        }
        return $output
    } finally {
        $ErrorActionPreference = $previousErrorActionPreference
        $env:PGPASSWORD = $previousPassword
    }
}

try {
    $dataRoot = Join-Path $env:ProgramData "FieldClimate"
    New-Item -ItemType Directory -Force -Path $dataRoot | Out-Null
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($identity, "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule("SYSTEM", "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule([System.Security.Principal.SecurityIdentifier]::new("S-1-5-32-544"), "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    Set-Acl -Path $dataRoot -AclObject $acl

    $bootstrapSecretPath = Join-Path $dataRoot "postgres-admin.bootstrap.dpapi"
    $installerCredentialsPath = Join-Path $dataRoot "installer-credentials.dpapi"
    $pendingInstallerCredentialsPath = Join-Path $dataRoot "installer-credentials.pending.dpapi"
    $apiConfigPath = Join-Path $dataRoot "api-config.dpapi"
    $workerConfigPath = Join-Path $dataRoot "worker-config.dpapi"

    $existingInstallerCredentials = $null
    foreach ($credentialsPath in @($installerCredentialsPath, $pendingInstallerCredentialsPath)) {
        if (-not (Test-Path $credentialsPath)) { continue }
        try {
            $stored = Unprotect-DpapiText $credentialsPath
            if ($stored) {
                $existingInstallerCredentials = $stored | ConvertFrom-Json
                break
            }
        } catch {
            $existingInstallerCredentials = $null
        }
    }

    $apiTier = $null
    $existingWorkerConfig = $null
    if (Test-Path $workerConfigPath) {
        try {
            $stored = Unprotect-DpapiText $workerConfigPath
            if ($stored) { $existingWorkerConfig = $stored | ConvertFrom-Json }
        } catch {
            $existingWorkerConfig = $null
        }
    }

    $postgresBootstrap = & (Join-Path $PSScriptRoot "Ensure-PostgreSQL.ps1") -PostgresHost $PostgresHost -PreferredPort $PostgresPort
    if (-not $postgresBootstrap -or -not $postgresBootstrap.PsqlPath) {
        throw "تعذر تجهيز PostgreSQL المحلي."
    }
    $PostgresPort = [int]$postgresBootstrap.Port
    $psqlPath = $postgresBootstrap.PsqlPath

    if ($postgresBootstrap.Installed) {
        $PostgresAdmin = "postgres"
        $adminPassword = $postgresBootstrap.AdminPassword
        Protect-DpapiText $bootstrapSecretPath $adminPassword
    } else {
        if ($existingInstallerCredentials -and $existingInstallerCredentials.postgresAdminUser) {
            $PostgresAdmin = $existingInstallerCredentials.postgresAdminUser
        } else {
            $PostgresAdmin = Read-TextDialog "إعداد قاعدة FieldClimate" "أدخل اسم مستخدم PostgreSQL الإداري:" "postgres"
            if ([string]::IsNullOrWhiteSpace($PostgresAdmin)) { throw "اسم مستخدم PostgreSQL الإداري مطلوب." }
        }

        if ($existingInstallerCredentials -and $existingInstallerCredentials.postgresAdminPassword) {
            $adminPassword = $existingInstallerCredentials.postgresAdminPassword
        } elseif (Test-Path $bootstrapSecretPath) {
            $adminPassword = Unprotect-DpapiText $bootstrapSecretPath
        } else {
            $adminPassword = Read-SecretDialog "إعداد قاعدة FieldClimate" "أدخل كلمة مرور مستخدم PostgreSQL الإداري ($PostgresAdmin):"
            if ([string]::IsNullOrWhiteSpace($adminPassword)) { exit 2 }
        }
    }

    try {
        Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-c", "select 1") | Out-Null
    } catch {
        $adminPassword = Read-SecretDialog "إعادة التحقق من PostgreSQL" "تعذر استخدام كلمة المرور المحفوظة. أدخل كلمة مرور مستخدم PostgreSQL الإداري ($PostgresAdmin):"
        if ([string]::IsNullOrWhiteSpace($adminPassword)) { throw "لم يتم توفير كلمة مرور PostgreSQL الإدارية." }
        Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-c", "select 1") | Out-Null
    }

    $serverVersionOutput = Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @(
        "-t", "-A", "-c", "SHOW server_version_num"
    )
    $serverVersionText = ($serverVersionOutput -join "").Trim()
    $serverVersionNumber = 0
    if (-not [int]::TryParse($serverVersionText, [ref]$serverVersionNumber)) {
        throw "تعذر تحديد إصدار خادم PostgreSQL الحالي؛ لم يتم تعديل قاعدة البيانات."
    }
    if ($serverVersionNumber -lt 150000) {
        $detectedMajor = [Math]::Floor($serverVersionNumber / 10000)
        throw "يتطلب التطبيق PostgreSQL 15 أو أحدث. الخادم الحالي هو PostgreSQL $detectedMajor. لن تتم ترقية الخادم أو تعديل قاعدة البيانات تلقائياً."
    }

    if ($existingWorkerConfig -and $existingWorkerConfig.clientId -and $existingWorkerConfig.clientSecret) {
        $clientId = $existingWorkerConfig.clientId
        $clientSecret = $existingWorkerConfig.clientSecret
    } else {
        $clientId = Read-SecretDialog "بيانات FieldClimate" "أدخل OAuth Client ID:" $false
        if ([string]::IsNullOrWhiteSpace($clientId)) { throw "OAuth Client ID مطلوب." }
        $clientSecret = Read-SecretDialog "بيانات FieldClimate" "أدخل OAuth Client Secret:"
        if ([string]::IsNullOrWhiteSpace($clientSecret)) { throw "OAuth Client Secret مطلوب." }
    }

    $currentAccessDays = 31
    if ($existingWorkerConfig -and $existingWorkerConfig.dataAccessDays) {
        $currentAccessDays = [int]$existingWorkerConfig.dataAccessDays
    } elseif ($existingInstallerCredentials -and $existingInstallerCredentials.apiDataAccessDays) {
        $currentAccessDays = [int]$existingInstallerCredentials.apiDataAccessDays
    }
    $apiTier = Read-ApiTierDialog $currentAccessDays
    if (-not $apiTier) { throw "تم إلغاء اختيار طبقة API." }

    # Refuse to take over an unrelated database or an orphaned set of service roles.
    $databaseExists = Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @(
        "-t", "-A", "-c",
        "select 1 from pg_database where datname='fieldclimate_local'"
    )
    $databasePresent = (($databaseExists -join "").Trim() -eq "1")
    $databaseState = "missing"
    if ($databasePresent) {
        $migrationTableResult = Invoke-Psql $psqlPath "fieldclimate_local" $PostgresAdmin $adminPassword @(
            "-t", "-A", "-c",
            "select coalesce(to_regclass('fieldclimate.schema_migrations')::text, '')"
        )
        $migrationTableExists = -not [string]::IsNullOrWhiteSpace(($migrationTableResult -join "").Trim())

        if ($migrationTableExists) {
            $databaseStateResult = Invoke-Psql $psqlPath "fieldclimate_local" $PostgresAdmin $adminPassword @(
                "-t", "-A", "-c",
                "select case when exists (select 1 from fieldclimate.schema_migrations where version='001_initial_schema') and to_regclass('fieldclimate.stations') is not null and to_regclass('fieldclimate.readings') is not null and to_regclass('fieldclimate.sync_runs') is not null and to_regclass('fieldclimate.sync_state') is not null then 'managed' else 'occupied' end"
            )
        } else {
            $databaseStateResult = Invoke-Psql $psqlPath "fieldclimate_local" $PostgresAdmin $adminPassword @(
                "-t", "-A", "-c",
                "select case when to_regnamespace('fieldclimate') is not null or exists (select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname not in ('pg_catalog','information_schema','pg_toast') and c.relkind in ('r','p','v','m','S','f') and c.relname not like 'pg_%') then 'occupied' else 'empty' end"
            )
        }

        $databaseState = (($databaseStateResult -join "").Trim())
        if ($databaseState -eq "occupied") {
            throw "قاعدة fieldclimate_local موجودة وتحتوي على مخطط أو جداول غير معروفة أو ناقصة. لن يتم تغيير ملكيتها أو صلاحياتها تلقائياً."
        }
        if ($databaseState -eq "managed" -and -not $existingInstallerCredentials) {
            throw "قاعدة FieldClimate موجودة، لكن ملف بيانات اعتماد التثبيت غير متاح. أوقفنا التعديل لحماية البيانات؛ يلزم استعادة بيانات اعتماد التثبيت أو مراجعتها."
        }
    }

    $existingRoleCount = Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @(
        "-t", "-A", "-c",
        "select count(*) from pg_roles where rolname in ('fieldclimate_app','fieldclimate_api','fieldclimate_worker')"
    )
    $roleCount = [int](($existingRoleCount -join "").Trim())
    if ($roleCount -gt 0 -and -not $existingInstallerCredentials) {
        throw "تم العثور على أدوار قاعدة بيانات تحمل أسماء FieldClimate دون ملف اعتماد محمي معروف. أوقفنا تدوير كلمات المرور التلقائي لحمايتها."
    }

    $appPassword = if ($existingInstallerCredentials -and $existingInstallerCredentials.schemaOwnerPassword) {
        $existingInstallerCredentials.schemaOwnerPassword
    } else { New-RandomDatabasePassword }
    $apiPassword = if ($existingInstallerCredentials -and $existingInstallerCredentials.apiPassword) {
        $existingInstallerCredentials.apiPassword
    } else { New-RandomDatabasePassword }
    $workerPassword = if ($existingInstallerCredentials -and $existingInstallerCredentials.workerPassword) {
        $existingInstallerCredentials.workerPassword
    } else { New-RandomDatabasePassword }

    # Persist role credentials before changing PostgreSQL so a failed first install can resume safely.
    $pendingInstallerCredentials = @{
        postgresAdminPassword = $adminPassword
        schemaOwnerPassword = $appPassword
        apiPassword = $apiPassword
        workerPassword = $workerPassword
        postgresHost = $PostgresHost
        postgresPort = $PostgresPort
        postgresAdminUser = $PostgresAdmin
        postgresServerVersion = $serverVersionNumber
        psqlPath = $psqlPath
        database = "fieldclimate_local"
        apiTierName = $apiTier.Name
        apiDataAccessDays = $apiTier.DataAccessDays
        apiLookbackDays = $apiTier.LookbackDays
        apiFetchChunkDays = $apiTier.FetchChunkDays
        apiSyncIntervalSeconds = $apiTier.IntervalSeconds
    } | ConvertTo-Json -Compress
    Protect-DpapiText $pendingInstallerCredentialsPath $pendingInstallerCredentials
    $pendingInstallerCredentials = $null

    $dataRoot = Join-Path $env:ProgramData "FieldClimate"
    New-Item -ItemType Directory -Force -Path $dataRoot | Out-Null
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($identity, "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule("SYSTEM", "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule([System.Security.Principal.SecurityIdentifier]::new("S-1-5-32-544"), "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    Set-Acl -Path $dataRoot -AclObject $acl

    $roleSql = @'
DO $roles$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'fieldclimate_app') THEN
        EXECUTE format('ALTER ROLE fieldclimate_app WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__APP_PASSWORD__');
    ELSE
        EXECUTE format('CREATE ROLE fieldclimate_app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__APP_PASSWORD__');
    END IF;

    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'fieldclimate_api') THEN
        EXECUTE format('ALTER ROLE fieldclimate_api WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__API_PASSWORD__');
    ELSE
        EXECUTE format('CREATE ROLE fieldclimate_api LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__API_PASSWORD__');
    END IF;

    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'fieldclimate_worker') THEN
        EXECUTE format('ALTER ROLE fieldclimate_worker WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__WORKER_PASSWORD__');
    ELSE
        EXECUTE format('CREATE ROLE fieldclimate_worker LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD %L', '__WORKER_PASSWORD__');
    END IF;
END
$roles$;
'@
    $roleSql = $roleSql.Replace("__APP_PASSWORD__", $appPassword)
    $roleSql = $roleSql.Replace("__API_PASSWORD__", $apiPassword)
    $roleSql = $roleSql.Replace("__WORKER_PASSWORD__", $workerPassword)
    $roleFile = Join-Path $dataRoot ("bootstrap-role-" + [Guid]::NewGuid().ToString("N") + ".sql")
    Set-Content -Path $roleFile -Value $roleSql -Encoding ASCII
    try {
        Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-f", $roleFile) | Out-Null
    } finally {
        Remove-Item $roleFile -Force -ErrorAction SilentlyContinue
    }

    if (-not $databasePresent) {
        Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-c", "CREATE DATABASE fieldclimate_local OWNER fieldclimate_app ENCODING 'UTF8' TEMPLATE template0") | Out-Null
    } elseif ($databaseState -eq "empty" -or $databaseState -eq "managed") {
        Invoke-Psql $psqlPath "postgres" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-c", "ALTER DATABASE fieldclimate_local OWNER TO fieldclimate_app") | Out-Null
    } else {
        throw "حالة قاعدة fieldclimate_local غير معروفة؛ تم إيقاف إعدادها."
    }

    $installRoot = Split-Path $PSScriptRoot -Parent
    $migration = Join-Path $installRoot "database\postgresql\001_initial_schema.sql"
    if (-not (Test-Path $migration)) { throw "ملف مخطط PostgreSQL غير موجود." }

    Invoke-Psql $psqlPath "fieldclimate_local" "fieldclimate_app" $appPassword @(
        "-v", "ON_ERROR_STOP=1", "-f", $migration
    ) | Out-Null

    $permissionsScript = Join-Path $installRoot "database\postgresql\002_runtime_permissions.sql"
    if (-not (Test-Path $permissionsScript)) { throw "ملف صلاحيات PostgreSQL غير موجود." }
    Invoke-Psql $psqlPath "fieldclimate_local" $PostgresAdmin $adminPassword @("-v", "ON_ERROR_STOP=1", "-f", $permissionsScript) | Out-Null

    $workerDsn = "postgresql://fieldclimate_worker:" + $workerPassword + "@" + $PostgresHost + ":" + $PostgresPort + "/fieldclimate_local"
    $apiConnectionString = "Host=$PostgresHost;Port=$PostgresPort;Database=fieldclimate_local;Username=fieldclimate_api;Password=$apiPassword;Pooling=true"
    # Split app runtime secrets so the API launcher never reads worker/OAuth/admin credentials.
    $apiConfiguration = @{
        connectionString = $apiConnectionString
    } | ConvertTo-Json -Compress

    $workerConfiguration = @{
        postgresDsn = $workerDsn
        clientId = $clientId
        clientSecret = $clientSecret
        tokenUrl = "https://oauth.fieldclimate.com/token"
        apiBase = "https://api.fieldclimate.com/v2"
        dataAccessDays = $apiTier.DataAccessDays
        lookbackDays = $apiTier.LookbackDays
        fetchChunkDays = $apiTier.FetchChunkDays
        syncIntervalSeconds = $apiTier.IntervalSeconds
        timezoneCacheDays = 7
    } | ConvertTo-Json -Compress

    $installerCredentials = @{
        postgresAdminPassword = $adminPassword
        schemaOwnerPassword = $appPassword
        apiPassword = $apiPassword
        workerPassword = $workerPassword
        postgresHost = $PostgresHost
        postgresPort = $PostgresPort
        postgresAdminUser = $PostgresAdmin
        psqlPath = $psqlPath
        database = "fieldclimate_local"
        apiTierName = $apiTier.Name
        apiDataAccessDays = $apiTier.DataAccessDays
        apiLookbackDays = $apiTier.LookbackDays
        apiFetchChunkDays = $apiTier.FetchChunkDays
        apiSyncIntervalSeconds = $apiTier.IntervalSeconds
    } | ConvertTo-Json -Compress

    Protect-DpapiText $apiConfigPath $apiConfiguration
    Protect-DpapiText $workerConfigPath $workerConfiguration
    Protect-DpapiText $installerCredentialsPath $installerCredentials
    Remove-Item $pendingInstallerCredentialsPath -Force -ErrorAction SilentlyContinue
    Remove-Item $bootstrapSecretPath -Force -ErrorAction SilentlyContinue
    $adminPassword = $null
    $appPassword = $null
    $apiPassword = $null
    $workerPassword = $null
    $workerDsn = $null
    $apiConnectionString = $null
    $clientSecret = $null
    $apiConfiguration = $null
    $workerConfiguration = $null
    $installerCredentials = $null
    $existingInstallerCredentials = $null
    $existingWorkerConfig = $null

    $powershell = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
    $apiLauncher = Join-Path $PSScriptRoot "Start-FieldClimate-Api.ps1"
    $workerLauncher = Join-Path $PSScriptRoot "Start-FieldClimate-Worker.ps1"
    $trigger = New-ScheduledTaskTrigger -AtStartup
    $principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet -RestartCount 5 -RestartInterval (New-TimeSpan -Minutes 1) -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries

    $apiAction = New-ScheduledTaskAction -Execute $powershell -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $apiLauncher + '"')
    $workerAction = New-ScheduledTaskAction -Execute $powershell -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $workerLauncher + '"')
    Register-ScheduledTask -TaskName "FieldClimate Local API" -Action $apiAction -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
    Register-ScheduledTask -TaskName "FieldClimate Sync Worker" -Action $workerAction -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
    Start-ScheduledTask -TaskName "FieldClimate Local API"
    Start-ScheduledTask -TaskName "FieldClimate Sync Worker"

    $apiHealthy = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        try {
            $health = Invoke-RestMethod -Uri "http://127.0.0.1:5187/api/v1/health" -TimeoutSec 2
            if ($health.status -eq "healthy" -and $health.database -eq "fieldclimate_local") {
                $apiHealthy = $true
                break
            }
        } catch {
            Start-Sleep -Seconds 1
        }
    }
    if (-not $apiHealthy) {
        throw "تم إعداد قاعدة البيانات، لكن API المحلية لم تبدأ بنجاح. راجع سجل FieldClimate."
    }

    try {
        $webResponse = Invoke-WebRequest -Uri "http://127.0.0.1:5187/" -TimeoutSec 5 -UseBasicParsing
        if ($webResponse.StatusCode -ne 200 -or $webResponse.Content -notmatch "flutter_bootstrap") {
            throw "Flutter web root did not return its expected entry page."
        }
    } catch {
        throw "بدأت API لكن لم يتم تقديم تطبيق الويب المحلي بصورة صحيحة. تحقق من ملفات wwwroot داخل حزمة التثبيت."
    }

    $androidInstaller = Join-Path $PSScriptRoot "Install-FieldClimate-Android.ps1"
    if (Test-Path $androidInstaller) {
        & $powershell -NoProfile -ExecutionPolicy Bypass -File $androidInstaller -QuietIfNoDevice
        if ($LASTEXITCODE -ne 0) {
            [System.Windows.Forms.MessageBox]::Show(
                "اكتمل إعداد قاعدة البيانات وخادم Windows، لكن لم يكتمل تثبيت APK على الهاتف. يمكنك إعادة المحاولة من اختصار تثبيت Android في قائمة ابدأ.",
                "FieldClimate - تثبيت Android",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning
            ) | Out-Null
        }
    }

    [System.Windows.Forms.MessageBox]::Show(
        "تم إنشاء قاعدة FieldClimate المحلية وحفظ بيانات الاتصال بصورة مشفرة. سيبدأ خادما التطبيق والمزامنة تلقائياً عند تشغيل Windows، دون الحاجة إلى تسجيل دخول حساب Administrator. إذا لم يكن هاتف Android متصلاً ومصرحاً به عبر USB أثناء الإعداد، استخدم اختصار تثبيت Android من قائمة ابدأ لاحقاً.",
        "FieldClimate",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    ) | Out-Null
} catch {
    [System.Windows.Forms.MessageBox]::Show(
        $_.Exception.Message,
        "تعذر إكمال إعداد FieldClimate",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
    exit 1
}
