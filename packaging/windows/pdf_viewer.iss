#ifndef AppVersion
  #error AppVersion must be defined
#endif
#ifndef NumericVersion
  #error NumericVersion must be defined
#endif
#ifndef SourceDir
  #error SourceDir must be defined
#endif
#ifndef OutputDir
  #error OutputDir must be defined
#endif
#ifndef OutputName
  #error OutputName must be defined
#endif

[Setup]
; Identifies the application to Windows across versions: never change it.
AppId={{728E5C43-E39C-41ED-8458-93197AD84ACE}
AppName=PDF Viewer
AppVersion={#AppVersion}
AppVerName=PDF Viewer {#AppVersion}
AppPublisherURL=https://github.com/bracke/pdf_viewer
AppSupportURL=https://github.com/bracke/pdf_viewer/issues
VersionInfoVersion={#NumericVersion}
DefaultDirName={autopf}\PDF Viewer
DefaultGroupName=PDF Viewer
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\share\icons\pdf_viewer.ico
SetupIconFile={#SourceDir}\share\icons\pdf_viewer.ico
ChangesAssociations=yes
OutputDir={#OutputDir}
OutputBaseFilename={#OutputName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Registry]
Root: HKA; Subkey: "Software\Classes\.pdf\OpenWithProgids"; ValueType: string; ValueName: "PdfViewer.pdf"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "Software\Classes\PdfViewer.pdf"; ValueType: string; ValueName: ""; ValueData: "PDF document"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\PdfViewer.pdf\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\share\icons\pdf_viewer.ico"
Root: HKA; Subkey: "Software\Classes\PdfViewer.pdf\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\bin\pdf_viewer.exe"" ""%1"""
Root: HKA; Subkey: "Software\Classes\Applications\pdf_viewer.exe\SupportedTypes"; ValueType: string; ValueName: ".pdf"; ValueData: ""; Flags: uninsdeletekey

[Icons]
Name: "{autoprograms}\PDF Viewer"; Filename: "{app}\bin\pdf_viewer.exe"; WorkingDir: "{userdocs}"; IconFilename: "{app}\share\icons\pdf_viewer.ico"
Name: "{autodesktop}\PDF Viewer"; Filename: "{app}\bin\pdf_viewer.exe"; WorkingDir: "{userdocs}"; IconFilename: "{app}\share\icons\pdf_viewer.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\bin\pdf_viewer.exe"; WorkingDir: "{userdocs}"; Description: "{cm:LaunchProgram,PDF Viewer}"; Flags: nowait postinstall skipifsilent
