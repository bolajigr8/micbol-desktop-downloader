; MICBOL Downloader - Windows installer (Inno Setup 6). Made by tool/build_installer.sh, which gives AppVersion and Stage.
#ifndef AppVersion
  #error Run tool/build_installer.sh
#endif

[Setup]
; Never change AppId: Windows finds the older version with it.
AppId={{6E0B7A52-3C1D-4B7E-9D55-2F0C6B1D8A41}
AppName=MICBOL Downloader
AppVersion={#AppVersion}
AppVerName=MICBOL Downloader {#AppVersion}
AppPublisher=MICBOL
AppPublisherURL=https://micbolplayerplus.micbol.org
AppSupportURL=https://github.com/bolajigr8/micbol-desktop-downloader
VersionInfoVersion={#AppVersion}
; For this person only: no admin password.
PrivilegesRequired=lowest
DefaultDirName={autopf}\MICBOL Downloader
DisableProgramGroupPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
; Asks to close the app when it is open (the name is in windows/runner/main.cpp).
AppMutex=com.micbol.downloader
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\micbol_downloader.exe
UninstallDisplayName=MICBOL Downloader
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
LZMAUseSeparateProcess=yes
OutputDir=..\dist
OutputBaseFilename=MICBOL-Downloader-Setup-{#AppVersion}

[Tasks]
Name: desktopicon; Description: "Put a shortcut on the desktop"; Flags: unchecked

[InstallDelete]
; Parts of an older version that the new one may not have.
Type: filesandordirs; Name: "{app}\tools\yt-dlp"
Type: files; Name: "{app}\tools\*.dll"
Type: filesandordirs; Name: "{app}\data\flutter_assets"

[Files]
Source: "{#Stage}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{autoprograms}\MICBOL Downloader"; Filename: "{app}\micbol_downloader.exe"
Name: "{autodesktop}\MICBOL Downloader"; Filename: "{app}\micbol_downloader.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\micbol_downloader.exe"; Description: "Open MICBOL Downloader"; Flags: nowait postinstall skipifsilent

[Code]
{ Saved videos are never touched. Only files that the app itself made are named here. }
procedure CurUninstallStepChanged(Step: TUninstallStep);
var
  Own, Cache: String;
begin
  if Step <> usPostUninstall then exit;
  Own := ExpandConstant('{userappdata}\MICBOL\MICBOL Downloader');
  Cache := ExpandConstant('{localappdata}\MICBOL\MICBOL Downloader');
  { Newer copies of yt-dlp that the app fetched. }
  DelTree(Cache + '\yt-dlp', True, True, True);
  if DirExists(Own) or DirExists(Cache) then
    if SuppressibleMsgBox('Also remove your settings, history and unfinished downloads?' + #13#10 + #13#10 +
      'The videos and sounds you saved always stay.', mbConfirmation, MB_YESNO or MB_DEFBUTTON2, IDNO) = IDYES then
    begin
      DelTree(Cache + '\work', True, True, True);
      DeleteFile(Own + '\history.json');
      DeleteFile(Own + '\shared_preferences.json');
    end;
  RemoveDir(Cache);
  RemoveDir(Own);
  RemoveDir(ExpandConstant('{localappdata}\MICBOL'));
  RemoveDir(ExpandConstant('{userappdata}\MICBOL'));
end;
