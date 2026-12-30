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
  Parameters: String;
begin
  Result := '';
  NeedsRestart := False;
  PowerShellPath := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
  Parameters := '-NoProfile -ExecutionPolicy Bypass -Command "Stop-ScheduledTask -TaskName ''FieldClimate Local API'' -ErrorAction SilentlyContinue; Stop-ScheduledTask -TaskName ''FieldClimate Sync Worker'' -ErrorAction SilentlyContinue; Get-Process -Name ''FieldClimate.Api'',''fieldclimate-sync-worker'' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue"';
  if not Exec(PowerShellPath, Parameters, '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    Result := 'تعذر إيقاف عمليات FieldClimate قبل تحديث الملفات.'
  else if ResultCode <> 0 then
    Result := 'تعذر إيقاف عمليات FieldClimate بصورة آمنة قبل التحديث.';
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  ScriptPath: String;
  PowerShellPath: String;
  Parameters: String;
begin
  if CurStep = ssPostInstall then
  begin
    ScriptPath := ExpandConstant('{app}\installer\Initialize-FieldClimate.ps1');
    PowerShellPath := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
    Parameters := '-NoProfile -ExecutionPolicy Bypass -File "' + ScriptPath + '"';
    if not Exec(PowerShellPath, Parameters, '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
      RaiseException('تعذر تشغيل معالج إعداد FieldClimate.');
    if ResultCode <> 0 then
      RaiseException('لم يكتمل إعداد FieldClimate. لم يتم تشغيل التطبيق.');
  end;
end;
