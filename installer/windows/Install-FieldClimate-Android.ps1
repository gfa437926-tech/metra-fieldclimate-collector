param(
    [switch]$QuietIfNoDevice
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Windows.Forms

function Show-Notice([string]$Message, [string]$Title, [System.Windows.Forms.MessageBoxIcon]$Icon) {
    [System.Windows.Forms.MessageBox]::Show(
        $Message,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::OK,
        $Icon
    ) | Out-Null
}

function Select-AndroidDevice([object[]]$Devices) {
    if ($Devices.Count -eq 1) { return $Devices[0].Serial }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "اختيار هاتف Android"
    $form.Size = New-Object System.Drawing.Size(520, 180)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false

    $label = New-Object System.Windows.Forms.Label
    $label.Text = "تم العثور على أكثر من هاتف. اختر الجهاز الذي تريد تثبيت FieldClimate عليه:"
    $label.AutoSize = $true
    $label.Location = New-Object System.Drawing.Point(14, 14)
    $form.Controls.Add($label)

    $combo = New-Object System.Windows.Forms.ComboBox
    $combo.DropDownStyle = "DropDownList"
    $combo.Location = New-Object System.Drawing.Point(14, 45)
    $combo.Size = New-Object System.Drawing.Size(475, 28)
    foreach ($device in $Devices) {
        [void]$combo.Items.Add($device.Display)
    }
    if ($combo.Items.Count -gt 0) { $combo.SelectedIndex = 0 }
    $form.Controls.Add($combo)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = "متابعة"
    $ok.Location = New-Object System.Drawing.Point(310, 90)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $form.Controls.Add($ok)

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = "إلغاء"
    $cancel.Location = New-Object System.Drawing.Point(400, 90)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.Controls.Add($cancel)

    $form.AcceptButton = $ok
    $form.CancelButton = $cancel

    try {
        if ($form.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
        return $Devices[$combo.SelectedIndex].Serial
    } finally {
        $form.Dispose()
    }
}

$installRoot = Split-Path $PSScriptRoot -Parent
$apkPath = Join-Path $installRoot "android\fieldclimate.apk"
if (-not (Test-Path $apkPath)) {
    Show-Notice "ملف تطبيق Android غير موجود ضمن حزمة التثبيت." "FieldClimate" ([System.Windows.Forms.MessageBoxIcon]::Error)
    exit 1
}

$adbCandidates = @(
    (Join-Path $installRoot "tools\platform-tools\adb.exe"),
    (Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe")
)
$adbCommand = Get-Command adb.exe -ErrorAction SilentlyContinue
if ($adbCommand) { $adbCandidates += $adbCommand.Source }
$adbPath = $adbCandidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

if (-not $adbPath) {
    Show-Notice "لم يتم العثور على Android Debug Bridge المضمّن أو المثبّت." "FieldClimate - اتصال Android" ([System.Windows.Forms.MessageBoxIcon]::Warning)
    exit 2
}

Push-Location (Split-Path $adbPath -Parent)
try {
    & $adbPath start-server | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "تعذر تشغيل Android Debug Bridge." }

    $deviceOutput = @(& $adbPath devices -l 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "تعذر قراءة قائمة أجهزة Android." }

    $readyDevices = @()
    $blockedDevices = @()
    foreach ($line in $deviceOutput) {
        $match = [regex]::Match($line, '^(?<serial>\S+)\s+(?<state>device|unauthorized|offline)(?:\s+(?<details>.*))?$')
        if (-not $match.Success) { continue }

        $serial = $match.Groups["serial"].Value
        $state = $match.Groups["state"].Value
        $details = $match.Groups["details"].Value
        if ($state -eq "device") {
            $modelMatch = [regex]::Match($details, 'model:(\S+)')
            $model = if ($modelMatch.Success) { $modelMatch.Groups[1].Value } else { "Android" }
            $readyDevices += [pscustomobject]@{
                Serial = $serial
                Display = "$model — $serial"
            }
        } else {
            $blockedDevices += "$serial ($state)"
        }
    }

    if ($readyDevices.Count -eq 0) {
        if (-not $QuietIfNoDevice -or $blockedDevices.Count -gt 0) {
            $message = "لم يتم العثور على هاتف جاهز للتثبيت عبر USB."
            if ($blockedDevices.Count -gt 0) {
                $message += [Environment]::NewLine + [Environment]::NewLine +
                    "الأجهزة التي تحتاج إلى موافقة أو إعادة اتصال:" + [Environment]::NewLine +
                    ($blockedDevices -join [Environment]::NewLine)
            }
            $message += [Environment]::NewLine + [Environment]::NewLine +
                "افتح قفل الهاتف، فعّل تصحيح أخطاء USB، وافق على رسالة السماح لهذا الكمبيوتر، ثم أعد تشغيل اختصار تثبيت Android من قائمة ابدأ."
            Show-Notice $message "FieldClimate - اتصال Android" ([System.Windows.Forms.MessageBoxIcon]::Information)
        }
        exit 0
    }

    $serial = Select-AndroidDevice $readyDevices
    if ([string]::IsNullOrWhiteSpace($serial)) { exit 0 }

    $apiText = @(& $adbPath -s $serial shell getprop ro.build.version.sdk 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "تعذر قراءة إصدار Android على الجهاز المحدد." }
    $apiText = ($apiText -join "").Trim()
    $apiLevel = 0
    if (-not [int]::TryParse($apiText, [ref]$apiLevel)) {
        throw "لم يتمكن المثبت من التحقق من إصدار Android على الجهاز."
    }
    if ($apiLevel -lt 21) {
        Show-Notice "هذا الجهاز يعمل بمستوى API $apiLevel. يتطلب FieldClimate Android 5.0 (API 21) أو أحدث." "إصدار Android غير مدعوم" ([System.Windows.Forms.MessageBoxIcon]::Warning)
        exit 3
    }

    $installOutput = @(& $adbPath -s $serial install -r $apkPath 2>&1)
    if ($LASTEXITCODE -ne 0) {
        throw "فشل تثبيت APK على الهاتف:" + [Environment]::NewLine + ($installOutput -join [Environment]::NewLine)
    }

    $reverseOutput = @(& $adbPath -s $serial reverse tcp:5187 tcp:5187 2>&1)
    $reverseReady = ($LASTEXITCODE -eq 0)

    $message = "تم تثبيت FieldClimate بنجاح على الجهاز:" + [Environment]::NewLine + $serial
    if ($reverseReady) {
        $message += [Environment]::NewLine + [Environment]::NewLine +
            "تم ربط منفذ API عبر USB. افتح التطبيق وسيستخدم localhost:5187."
    } else {
        $message += [Environment]::NewLine + [Environment]::NewLine +
            "تم التثبيت، لكن تعذر إعداد تحويل منفذ USB. أعد توصيل الهاتف ثم شغّل اختصار تثبيت Android من قائمة ابدأ."
    }
    Show-Notice $message "FieldClimate - تثبيت Android" ([System.Windows.Forms.MessageBoxIcon]::Information)
} catch {
    Show-Notice $_.Exception.Message "تعذر تثبيت FieldClimate على Android" ([System.Windows.Forms.MessageBoxIcon]::Error)
    exit 1
} finally {
    Pop-Location
}
