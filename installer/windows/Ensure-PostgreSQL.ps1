param(
    [string]$PostgresHost = "127.0.0.1",
    [int]$PreferredPort = 5432
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$PostgresInstallerVersion = "18.7-4"
$PostgresInstallerUrl = "https://get.enterprisedb.com/postgresql/postgresql-18.7-4-windows-x64.exe"
$PostgresInstallerSha256 = "876970DC052A2D519510D746AD71F48950257F9311EE7884B85B5002E890B714"
$PostgresMajor = 18

function New-RandomPassword {
    $bytes = New-Object byte[] 48
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    return [Convert]::ToBase64String($bytes).TrimEnd("=").Replace("+", "A").Replace("/", "B")
}

function Protect-BootstrapPassword([string]$Password) {
    $dataRoot = Join-Path $env:ProgramData "FieldClimate"
    New-Item -ItemType Directory -Force -Path $dataRoot | Out-Null
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($identity, "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule("SYSTEM", "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule([System.Security.Principal.SecurityIdentifier]::new("S-1-5-32-544"), "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
    Set-Acl -Path $dataRoot -AclObject $acl

    $secure = ConvertTo-SecureString $Password -AsPlainText -Force
    try {
        $protected = ConvertFrom-SecureString $secure
        Set-Content -Path (Join-Path $dataRoot "postgres-admin.bootstrap.dpapi") -Value $protected -Encoding ASCII
    } finally {
        $secure.Dispose()
    }
}

function Test-TcpPortAvailable([int]$Port) {
    $listener = $null
    try {
        $listener = New-Object System.Net.Sockets.TcpListener([Net.IPAddress]::Loopback, $Port)
        $listener.Start()
        return $true
    } catch {
        return $false
    } finally {
        if ($listener) { $listener.Stop() }
    }
}

function Find-FreePostgresPort([int]$StartPort) {
    for ($port = $StartPort; $port -le ($StartPort + 20); $port++) {
        if (Test-TcpPortAvailable $port) { return $port }
    }
    throw "لم يتم العثور على منفذ PostgreSQL متاح بين $StartPort و$($StartPort + 20)."
}

function Get-ServicePostgresDetails($Service) {
    $serviceInfo = Get-CimInstance Win32_Service -Filter ("Name='{0}'" -f $Service.Name)
    $pathMatch = [regex]::Match($serviceInfo.PathName, '"(?<exe>[^"]*pg_ctl\.exe)"')
    if (-not $pathMatch.Success) {
        $pathMatch = [regex]::Match($serviceInfo.PathName, '(?<exe>[A-Za-z]:\\[^ ]*pg_ctl\.exe)')
    }
    if (-not $pathMatch.Success) {
        throw "تعذر تحديد مسار PostgreSQL للـ service $($Service.Name)."
    }

    $binDirectory = Split-Path $pathMatch.Groups["exe"].Value -Parent
    $psqlPath = Join-Path $binDirectory "psql.exe"
    if (-not (Test-Path $psqlPath)) {
        throw "لم يتم العثور على psql.exe بجانب خدمة PostgreSQL الحالية."
    }

    $dataMatch = [regex]::Match($serviceInfo.PathName, '-D\s+"(?<data>[^"]+)"')
    $port = 5432
    if ($dataMatch.Success) {
        $configuration = Join-Path $dataMatch.Groups["data"].Value "postgresql.conf"
        if (Test-Path $configuration) {
            $portLine = Select-String -Path $configuration -Pattern '^\s*port\s*=\s*(\d+)' | Select-Object -Last 1
            if ($portLine -and $portLine.Matches.Count -gt 0) {
                $port = [int]$portLine.Matches[0].Groups[1].Value
            }
        }
    }

    return [pscustomobject]@{
        ServiceName = $Service.Name
        Port = $port
        PsqlPath = $psqlPath
    }
}

$serviceRecords = @(Get-CimInstance Win32_Service | Where-Object {
    $_.Name -like "postgresql*" -or $_.PathName -match '(?i)pg_ctl\.exe|postgres\.exe'
})
$services = @($serviceRecords | ForEach-Object {
    Microsoft.PowerShell.Management\Get-Service -Name $_.Name -ErrorAction SilentlyContinue
} | Where-Object { $_ } | Sort-Object Name -Descending)
if ($services.Count -gt 0) {
    # Prefer a previously provisioned FieldClimate instance. Otherwise, reuse
    # an unambiguous running local PostgreSQL service; never guess among several.
    $dedicatedServices = @($services | Where-Object { $_.Name -like "postgresql-x64-18-fc-*" })
    if ($dedicatedServices.Count -eq 1) {
        $service = $dedicatedServices[0]
    } elseif ($services.Count -eq 1) {
        $service = $services[0]
    } else {
        $runningServices = @($services | Where-Object { $_.Status -eq "Running" })
        if ($runningServices.Count -eq 1) {
            $service = $runningServices[0]
        } else {
            throw "تم العثور على عدة خدمات PostgreSQL دون خدمة FieldClimate مميزة. أوقفنا الإعداد حتى لا نختار قاعدة بيانات غير مقصودة."
        }
    }

    if ($service.Status -ne "Running") {
        Microsoft.PowerShell.Management\Start-Service -Name $service.Name
        $service = Microsoft.PowerShell.Management\Get-Service -Name $service.Name
        $service.WaitForStatus("Running", [TimeSpan]::FromSeconds(60))
    }

    $details = Get-ServicePostgresDetails $service
    return [pscustomobject]@{
        Installed = $false
        ServiceName = $details.ServiceName
        Port = $details.Port
        PsqlPath = $details.PsqlPath
        AdminPassword = $null
    }
}

if (Get-Process -Name "postgres" -ErrorAction SilentlyContinue) {
    throw "تم العثور على عملية PostgreSQL دون خدمة Windows معروفة. أوقفنا الإعداد لتجنب إنشاء خادم ثانٍ دون فحص."
}

# No PostgreSQL Windows service or server process exists. Install a pinned EDB PostgreSQL 18 package.
Add-Type -AssemblyName System.Windows.Forms
$securityNotice = @"
سيتم تنزيل PostgreSQL 18.7-4 من EnterpriseDB والتحقق من بصمة SHA-256 وتوقيع الناشر قبل التثبيت.

تنبيه أمني مؤكد من EDB بتاريخ 18 ديسمبر 2026: الحزمة تتضمن libxml2 2.15.4 بلا تصحيح لـ CVE-2026-137068. ذكر EDB أنه لا يعرف ما إذا كانت الثغرة تنطبق على خادم PostgreSQL أو الأدوات المضمّنة، ولا يوجد إصدار ثابت بديل حتى الآن. يلزم قبولك الصريح لهذا التحفظ قبل التثبيت. تابع فقط بعد قبول هذا التحفظ، ويمكن إلغاء العملية دون تثبيت قاعدة البيانات.
"@
$decision = [System.Windows.Forms.MessageBox]::Show(
    $securityNotice,
    "مراجعة أمان مثبت PostgreSQL",
    [System.Windows.Forms.MessageBoxButtons]::YesNo,
    [System.Windows.Forms.MessageBoxIcon]::Warning
)
if ($decision -ne [System.Windows.Forms.DialogResult]::Yes) {
    throw "ألغى المستخدم تثبيت PostgreSQL بعد مراجعة التنبيه الأمني."
}

$port = Find-FreePostgresPort $PreferredPort
$adminPassword = New-RandomPassword
$serviceAccountPassword = (New-RandomPassword) + "!"
Protect-BootstrapPassword $adminPassword
$serviceAccount = "fcpg_" + [Guid]::NewGuid().ToString("N").Substring(0, 8)
$serviceName = "postgresql-x64-18-fc-" + [Guid]::NewGuid().ToString("N").Substring(0, 8)
$installPrefix = Join-Path $env:ProgramFiles "FieldClimate\PostgreSQL\18"
$dataDirectory = Join-Path $env:ProgramData "FieldClimate\PostgreSQL\18\data"
if (Test-Path $installPrefix) {
    throw "مجلد PostgreSQL الخاص بالتطبيق موجود مسبقاً دون خدمة معروفة؛ أوقفنا التثبيت لحماية الملفات الموجودة."
}
if (Test-Path $dataDirectory) {
    throw "مجلد بيانات PostgreSQL الخاص بالتطبيق موجود مسبقاً دون خدمة معروفة؛ يلزم فحصه قبل التثبيت."
}
$workRoot = Join-Path $env:ProgramData ("FieldClimate\postgres-bootstrap-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force -Path $workRoot | Out-Null

try {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $directory = Get-Item $workRoot
    $acl = $directory.GetAccessControl()
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($principal in @($identity, "SYSTEM", [System.Security.Principal.SecurityIdentifier]::new("S-1-5-32-544"))) {
        $rule = New-Object Security.AccessControl.FileSystemAccessRule(
            $principal,
            [Security.AccessControl.FileSystemRights]::FullControl,
            [Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit,
            [Security.AccessControl.PropagationFlags]::None,
            [Security.AccessControl.AccessControlType]::Allow
        )
        $acl.AddAccessRule($rule)
    }
    Set-Acl -Path $workRoot -AclObject $acl

    $installerPath = Join-Path $workRoot "postgresql-$PostgresInstallerVersion-windows-x64.exe"
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $PostgresInstallerUrl -OutFile $installerPath -UseBasicParsing

    $actualHash = (Get-FileHash -Path $installerPath -Algorithm SHA256).Hash.ToUpperInvariant()
    if ($actualHash -ne $PostgresInstallerSha256) {
        throw "فشل التحقق من SHA-256 لحزمة PostgreSQL. تم إلغاء التثبيت."
    }

    $signature = Get-AuthenticodeSignature -FilePath $installerPath
    if ($signature.Status -ne [Management.Automation.SignatureStatus]::Valid -or
        $signature.SignerCertificate.Subject -notmatch "EnterpriseDB") {
        throw "تعذر التحقق من توقيع EnterpriseDB لحزمة PostgreSQL. تم إلغاء التثبيت."
    }

    $optionFile = Join-Path $workRoot "postgresql-install.options"
    @(
        "mode=unattended"
        "unattendedmodeui=none"
        "superpassword=$adminPassword"
        "servicepassword=$serviceAccountPassword"
        "serviceaccount=$serviceAccount"
        "servicename=$serviceName"
        "serverport=$port"
        "prefix=$installPrefix"
        "datadir=$dataDirectory"
        "disable-components=pgAdmin,stackbuilder"
        "install_runtimes=yes"
        "enable_acledit=1"
        "create_shortcuts=0"
    ) | Set-Content -Path $optionFile -Encoding ASCII

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $installerPath
    $startInfo.Arguments = '--optionfile "' + $optionFile + '"'
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.EnvironmentVariables["TEMP"] = $workRoot
    $startInfo.EnvironmentVariables["TMP"] = $workRoot

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    if (-not $process.Start()) {
        throw "تعذر بدء مثبت PostgreSQL."
    }
    $process.WaitForExit()
    $installerExitCode = $process.ExitCode
    $process.Dispose()
    $serviceAccountPassword = $null
    if ($installerExitCode -ne 0) {
        throw "فشل مثبت PostgreSQL برمز خروج $installerExitCode. لم يتم تعديل أي قاعدة بيانات موجودة."
    }

    $installedService = Microsoft.PowerShell.Management\Get-Service -Name $serviceName -ErrorAction SilentlyContinue
    if (-not $installedService) {
        $matchingServices = @(Get-CimInstance Win32_Service | Where-Object {
            $_.Name -like "postgresql*" -and $_.PathName -like "*$installPrefix*"
        })
        if ($matchingServices.Count -eq 1) {
            $installedService = Microsoft.PowerShell.Management\Get-Service -Name $matchingServices[0].Name -ErrorAction SilentlyContinue
        }
    }
    if (-not $installedService) {
        throw "لم يتم العثور على خدمة PostgreSQL ضمن مسار التثبيت المخصص لـ FieldClimate. لن نختار خدمة أخرى تلقائياً."
    }

    $installedServiceInfo = Get-CimInstance Win32_Service -Filter ("Name='{0}'" -f $installedService.Name)
    if ($installedServiceInfo.PathName -notlike "*$installPrefix*") {
        throw "مسار خدمة PostgreSQL المكتشفة لا يطابق مسار التثبيت المخصص؛ أوقفنا الإعداد لتجنب الاتصال بخادم آخر."
    }

    $installedService = Microsoft.PowerShell.Management\Get-Service -Name $installedService.Name
    if ($installedService.Status -ne "Running") {
        Microsoft.PowerShell.Management\Start-Service -Name $installedService.Name
        $installedService = Microsoft.PowerShell.Management\Get-Service -Name $installedService.Name
        $installedService.WaitForStatus("Running", [TimeSpan]::FromSeconds(90))
    }

    $psqlPath = Join-Path $installPrefix "bin\psql.exe"
    if (-not (Test-Path $psqlPath)) {
        throw "تم تثبيت PostgreSQL لكن لم يتم العثور على أداة psql."
    }

    return [pscustomobject]@{
        Installed = $true
        ServiceName = $installedService.Name
        Port = $port
        PsqlPath = $psqlPath
        AdminPassword = $adminPassword
    }
} finally {
    # EDB's installer log can contain installer parameters; the child TEMP is private and removed here.
    Remove-Item (Join-Path $workRoot "install-postgresql.log") -Force -ErrorAction SilentlyContinue
    Remove-Item $workRoot -Recurse -Force -ErrorAction SilentlyContinue
}
