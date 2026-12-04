; ==============================================================================
; Project: Aegis-Hive — Inno Setup 6 Offline Installer Script (Windows x64)
; Features:
;   - Russian & English UI
;   - Non-admin per-user install by default (Program Files if admin)
;   - Automatic check & download/install of Visual C++ Redistributable 2015-2022 x64
;   - Automatic Vulkan (vulkan-1.dll) detection with OpenGL 3 fallback shortcut
;   - LZMA2 solid compression of aegis-hive.exe + aegis-hive.pck
; ==============================================================================

#define MyAppName "Project: Aegis-Hive"
#define MyAppVersion "0.5.0"
#define MyAppPublisher "Aegis-Hive Project"
#define MyAppURL "https://github.com/Amirrima37/AEGIS-HIVE"
#define MyAppExeName "aegis-hive.exe"

[Setup]
AppId={{8F4C2D19-5E7B-4B9A-9D3E-1C6A8E4F7B20}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases
DefaultDirName={autopf}\Project Aegis-Hive
DefaultGroupName={#MyAppName}
AllowNoIcons=yes
LicenseFile=..\..\LICENSE
OutputDir=..\..\builds\installer
OutputBaseFilename=AegisHive-Setup-x64
SetupIconFile=..\..\assets\icon\aegis-hive.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "vcredist"; Description: "Установить Visual C++ Redistributable 2015-2022 (x64) при отсутствии / Install VC++ Redist x64 if missing"; GroupDescription: "Зависимости / Dependencies"; Check: NeedsVCRedist

[Files]
Source: "..\..\builds\windows\aegis-hive.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\builds\windows\build-info.json"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\builds\windows\aegis-hive.pck"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\scripts\windows\aegis-hive.bat"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\scripts\windows\aegis-hive-opengl.bat"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\assets\icon\aegis-hive.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Parameters: "{code:GetDefaultLaunchArgs}"; IconFilename: "{app}\aegis-hive.ico"
Name: "{group}\{#MyAppName} (OpenGL 3 Compatibility)"; Filename: "{app}\{#MyAppExeName}"; Parameters: "--rendering-driver opengl3"; IconFilename: "{app}\aegis-hive.ico"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Parameters: "{code:GetDefaultLaunchArgs}"; IconFilename: "{app}\aegis-hive.ico"; Tasks: desktopicon

[Run]
Filename: "{tmp}\vc_redist.x64.exe"; Parameters: "/install /passive /norestart"; StatusMsg: "Установка Visual C++ Redistributable x64..."; Flags: waituntilterminated skipifdoesntexist; Tasks: vcredist
Filename: "{app}\{#MyAppExeName}"; Parameters: "{code:GetDefaultLaunchArgs}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
var
  DownloadPage: TDownloadWizardPage;

function NeedsVCRedist: Boolean;
var
  Installed: Cardinal;
begin
  Result := True;
  if RegQueryDWordValue(HKLM, 'SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64', 'Installed', Installed) then
  begin
    if Installed = 1 then
      Result := False;
  end;
end;

function HasVulkanSupport: Boolean;
begin
  Result := FileExists(ExpandConstant('{sys}\vulkan-1.dll'));
end;

function GetDefaultLaunchArgs(Param: String): String;
begin
  if HasVulkanSupport and (ExpandConstant('{param:OPENGL|0}') <> '1') then
    Result := ''
  else
    Result := '--rendering-driver opengl3';
end;

procedure InitializeWizard;
begin
  DownloadPage := CreateDownloadPage(SetupMessage(msgWizardPreparing), SetupMessage(msgPreparingDesc), nil);
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = wpReady) and WizardIsTaskSelected('vcredist') and NeedsVCRedist then
  begin
    DownloadPage.Clear;
    DownloadPage.Add('https://aka.ms/vs/17/release/vc_redist.x64.exe', 'vc_redist.x64.exe', '');
    DownloadPage.Show;
    try
      try
        DownloadPage.Download;
        Result := True;
      except
        if DownloadPage.AbortedByUser then
          Result := False
        else
        begin
          SuppressibleMsgBox('Не удалось скачать Visual C++ Redistributable x64. Установка игры будет продолжена.'#13#10 + GetExceptionMessage, mbInformation, MB_OK, IDOK);
          Result := True;
        end;
      end;
    finally
      DownloadPage.Hide;
    end;
  end;
end;
