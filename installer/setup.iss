; The installer for Windows without the Store (and what winget installs). scripts/installer.ps1 fills in the {…} parts from the
; Store package's manifest, so the file types are listed once. For one person, without an administrator's password.
[Setup]
AppId={{C2B0B6F4-6E2B-4F0E-9A52-1D7C5A3E8F21}
AppName=Almighty 3D Viewer
AppVersion=@version@
AppVerName=Almighty 3D Viewer
AppPublisher=O-mega Enterprise, Inc.
AppPublisherURL=https://almighty.you/3d-viewer
AppSupportURL=https://almighty.you/3d-viewer
AppUpdatesURL=https://almighty.you/3d-viewer
AppCopyright=O-mega Enterprise, Inc.
VersionInfoVersion=@version@
VersionInfoDescription=Almighty 3D Viewer Setup
PrivilegesRequired=lowest
DefaultDirName={userpf}\Almighty 3D Viewer
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
MinVersion=10.0.17763
ArchitecturesInstallIn64BitMode=x64compatible
ChangesAssociations=yes
CloseApplications=yes
SetupIconFile=@root@\store\icon.ico
UninstallDisplayIcon={app}\Almighty3D.exe
UninstallDisplayName=Almighty 3D Viewer
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
OutputDir=@root@\out\installer
OutputBaseFilename=Almighty-3D-Viewer-Setup

[Files]
Source: "@root@\out\app\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs
Source: "@root@\out\licenses.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "@root@\out\thumbnails\x64\Almighty3D.Thumbnails.dll"; DestDir: "{app}"; Check: IsX64OS; Flags: ignoreversion restartreplace uninsrestartdelete
Source: "@root@\out\thumbnails\arm64\Almighty3D.Thumbnails.dll"; DestDir: "{app}"; Check: IsArm64; Flags: ignoreversion restartreplace uninsrestartdelete
Source: "@root@\out\thumbnails\x86\Almighty3D.Thumbnails.dll"; DestDir: "{app}"; Check: IsX86OS; Flags: ignoreversion restartreplace uninsrestartdelete

[Icons]
Name: "{userprograms}\Almighty 3D Viewer"; Filename: "{app}\Almighty3D.exe"

[Run]
Filename: "{app}\Almighty3D.exe"; Description: "{cm:LaunchProgram,Almighty 3D Viewer}"; Flags: nowait postinstall skipifsilent

[Registry]
; What the app is, for "Open with" and for Settings, Default apps.
Root: HKCU; Subkey: "Software\Almighty 3D Viewer"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Almighty 3D Viewer\Capabilities"; ValueType: string; ValueName: "ApplicationName"; ValueData: "Almighty 3D Viewer"
Root: HKCU; Subkey: "Software\Almighty 3D Viewer\Capabilities"; ValueType: string; ValueName: "ApplicationDescription"; ValueData: "Opens 3D files with a double click and converts them."
Root: HKCU; Subkey: "Software\Almighty 3D Viewer\Capabilities\UrlAssociations"; ValueType: string; ValueName: "almighty3d"; ValueData: "almighty3d"
Root: HKCU; Subkey: "Software\RegisteredApplications"; ValueType: string; ValueName: "Almighty 3D Viewer"; ValueData: "Software\Almighty 3D Viewer\Capabilities"; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Classes\Applications\Almighty3D.exe"; ValueType: string; ValueName: "FriendlyAppName"; ValueData: "Almighty 3D Viewer"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\Applications\Almighty3D.exe\shell\open\command"; ValueType: string; ValueData: """{app}\Almighty3D.exe"" ""%1"""
Root: HKCU; Subkey: "Software\Classes\almighty3d"; ValueType: string; ValueData: "URL:Almighty 3D Viewer"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\almighty3d"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\almighty3d\shell\open\command"; ValueType: string; ValueData: """{app}\Almighty3D.exe"" ""%1"""
; The pictures of 3D files in File Explorer (thumbnails/).
Root: HKCU; Subkey: "Software\Classes\CLSID\{{@pictures@}"; ValueType: string; ValueData: "3D file pictures"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\CLSID\{{@pictures@}\InprocServer32"; ValueType: string; ValueData: "{app}\Almighty3D.Thumbnails.dll"
Root: HKCU; Subkey: "Software\Classes\CLSID\{{@pictures@}\InprocServer32"; ValueType: string; ValueName: "ThreadingModel"; ValueData: "Apartment"
@types@

[Code]
function IsX64OS: Boolean; begin Result := IsX64Compatible and not IsArm64; end;
