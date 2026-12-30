#define AppName "FieldClimate"
#define AppVersion "0.1.0"
#define AppPublisher "FieldClimate"
#define AppExeName "fieldclimate_app.exe"

[Setup]
AppId={{B45B3C19-2F6B-4C5D-8A51-3D2D6B6B57D4}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
DefaultDirName={autopf}\FieldClimate
DefaultGroupName={#AppName}
UninstallDisplayIcon={app}\desktop\{#AppExeName}
OutputDir=..\..\dist
OutputBaseFilename=FieldClimate-Setup-{#AppVersion}-x64
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=admin
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
DisableProgramGroupPage=yes
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "arabic"; MessagesFile: "compiler:Languages\Arabic.isl"

[Tasks]
Name: "desktopicon"; Description: "إنشاء اختصار على سطح المكتب"; GroupDescription: "اختصارات:"; Flags: checkedonce

[Files]
Source: "..\..\payload\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{autoprograms}\FieldClimate"; Filename: "{app}\desktop\{#AppExeName}"; WorkingDir: "{app}\desktop"
Name: "{autodesktop}\FieldClimate"; Filename: "{app}\desktop\{#AppExeName}"; WorkingDir: "{app}\desktop"; Tasks: desktopicon
Name: "{autoprograms}\FieldClimate\فتح نسخة الويب"; Filename: "{sys}\rundll32.exe"; Parameters: "url.dll,FileProtocolHandler http://127.0.0.1:5187/"
Name: "{autoprograms}\FieldClimate\نسخ احتياطي"; Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\installer\Backup-FieldClimate.ps1"""; WorkingDir: "{app}"
Name: "{autoprograms}\FieldClimate\تثبيت على هاتف Android"; Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\installer\Install-FieldClimate-Android.ps1"""; WorkingDir: "{app}"
Name: "{autoprograms}\FieldClimate\استعادة نسخة تحقق"; Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\installer\Restore-FieldClimate.ps1"""; WorkingDir: "{app}"

[Run]
Filename: "{app}\desktop\{#AppExeName}"; Description: "تشغيل FieldClimate"; Flags: postinstall nowait skipifsilent

[UninstallRun]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\installer\Uninstall-FieldClimate.ps1"""; Flags: runhidden waituntilterminated

[Code]
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
  PowerShellPath: String;
  ScriptPath: String;
  ScriptContent: String;
  Parameters: String;
begin
  Result := '';
  NeedsRestart := False;
  PowerShellPath := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
  ScriptPath := ExpandConstant('{tmp}\Prepare-FieldClimate-Upgrade.ps1');
  ScriptContent :=
    '$ErrorActionPreference = "Stop"' + #13#10 +
    '$taskNames = @("FieldClimate Local API", "FieldClimate Sync Worker")' + #13#10 +
    'foreach ($taskName in $taskNames) {' + #13#10 +
    '  $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue' + #13#10 +
    '  if ($task -and $task.State -eq "Running") { Stop-ScheduledTask -TaskName $taskName -ErrorAction Stop }' + #13#10 +
    '}' + #13#10 +
    '$processNames = @("FieldClimate.Api", "fieldclimate-sync-worker")' + #13#10 +
    'Get-Process -Name $processNames -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue' + #13#10 +
    '$deadline = (Get-Date).AddSeconds(20)' + #13#10 +
    'do {' + #13#10 +
    '  $remaining = @(Get-Process -Name $processNames -ErrorAction SilentlyContinue)' + #13#10 +
    '  if ($remaining.Count -eq 0) { break }' + #13#10 +
    '  Start-Sleep -Seconds 1' + #13#10 +
    '} while ((Get-Date) -lt $deadline)' + #13#10 +
    '$remaining = @(Get-Process -Name $processNames -ErrorAction SilentlyContinue)' + #13#10 +
    'if ($remaining.Count -gt 0) { throw "FieldClimate processes did not stop before upgrade." }' + #13#10 +
    'Write-Output "FIELDCLIMATE_UPGRADE_PROCESSES_STOPPED"' + #13#10;
  if not SaveStringToFile(ScriptPath, ScriptContent, False) then
  begin
    Result := 'تعذر تجهيز فحص إيقاف عمليات FieldClimate قبل تحديث الملفات.';
    Exit;
  end;
  Parameters := '-NoProfile -ExecutionPolicy Bypass -File "' + ScriptPath + '"';
  if not Exec(PowerShellPath, Parameters, '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    Result := 'تعذر إيقاف عمليات FieldClimate قبل تحديث الملفات.'
  else if ResultCode <> 0 then
    Result := 'تعذر إيقاف عمليات FieldClimate بصورة آمنة قبل التحديث.';
  DeleteFile(ScriptPath);
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  ScriptPath: String;
  LauncherPath: String;
  PowerShellPath: String;
  InitializerPath: String;
  ScriptContent: String;
  Parameters: String;
begin
  if CurStep = ssPostInstall then
  begin
    ScriptPath := ExpandConstant('{tmp}\Run-FieldClimate-Initializer.js');
    LauncherPath := ExpandConstant('{sys}\wscript.exe');
    PowerShellPath := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
    InitializerPath := ExpandConstant('{app}\installer\Initialize-FieldClimate.ps1');

    if not FileExists(LauncherPath) then
      RaiseException('Windows Script Host is unavailable; cannot show the FieldClimate setup dialogs.');

    ScriptContent :=
      'var shell = WScript.CreateObject("WScript.Shell");' + #13#10 +
      'var quote = String.fromCharCode(34);' + #13#10 +
      'var command = quote + WScript.Arguments(0) + quote + " -NoProfile -STA -ExecutionPolicy Bypass -File " + quote + WScript.Arguments(1) + quote;' + #13#10 +
      'WScript.Quit(shell.Run(command, 1, true));' + #13#10;

    if not SaveStringToFile(ScriptPath, ScriptContent, False) then
      RaiseException('تعذر تجهيز مشغل واجهة تثبيت FieldClimate.');

    Parameters := '"' + ScriptPath + '" "' + PowerShellPath + '" "' + InitializerPath + '"';
    if not Exec(LauncherPath, Parameters, '', SW_SHOWNORMAL, ewWaitUntilTerminated, ResultCode) then
    begin
      DeleteFile(ScriptPath);
      RaiseException('تعذر إظهار معالج إعداد FieldClimate.');
    end;
    DeleteFile(ScriptPath);

    if ResultCode <> 0 then
      RaiseException('لم يكتمل إعداد FieldClimate. لم يتم تشغيل التطبيق.');
  end;
end;
