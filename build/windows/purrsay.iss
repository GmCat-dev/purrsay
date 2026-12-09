; Purrsay installer for Windows (Inno Setup 6). Installs just for this user (no admin password):
; program -> %LOCALAPPDATA%\Programs\Purrsay, Start menu entry, optional desktop icon.
; Notes, settings and downloaded voice files live in %LOCALAPPDATA%\Purrsay and are kept on updates.
#ifndef AppVersion
  #define AppVersion "0.4.1"
#endif

[Setup]
AppId={{6F1C2A7E-5B3D-4E8A-9C21-7A4D2E9B0F13}
AppName=Purrsay
AppVersion={#AppVersion}
AppVerName=Purrsay {#AppVersion}
AppPublisher=GmCat
AppPublisherURL=https://purrsay.gmcat.io/
AppSupportURL=https://support.gmcat.io/
AppUpdatesURL=https://purrsay.gmcat.io/
DefaultDirName={localappdata}\Programs\Purrsay
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
PrivilegesRequired=lowest
OutputDir=..\..\dist
OutputBaseFilename=Purrsay-Windows-setup
SetupIconFile=kit\gmcat-setup.ico
UninstallDisplayIcon={app}\Purrsay.exe
UninstallDisplayName=Purrsay
WizardStyle=modern
WizardImageFile=kit\wizard-side.bmp,kit\wizard-side@2x.bmp
WizardSmallImageFile=kit\wizard-small.bmp,kit\wizard-small@2x.bmp
Compression=lzma2/max
SolidCompression=yes
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
MinVersion=10.0
CloseApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Messages]
WelcomeLabel2=This will install Purrsay [ver]: talk and it types.%n%nThe first time Purrsay opens, it downloads its listening and voice files once (about 1.9 GB). After that it works without the internet.

[Tasks]
Name: "desktopicon"; Description: "Put Purrsay on the desktop"; Flags: unchecked

[Files]
Source: "..\..\dist\windows\Purrsay\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\Purrsay"; Filename: "{app}\Purrsay.exe"; Comment: "Talk and it types"
Name: "{userdesktop}\Purrsay"; Filename: "{app}\Purrsay.exe"; Comment: "Talk and it types"; Tasks: desktopicon

[Run]
Filename: "{app}\Purrsay.exe"; Description: "Open Purrsay now"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{app}\Purrsay.exe"; Parameters: "--stop"; Flags: runhidden waituntilterminated; RunOnceId: "StopPurrsay"

[UninstallDelete]
Type: filesandordirs; Name: "{localappdata}\Purrsay\window"

[Code]
procedure StopRunningPurrsay();
var
  ResultCode: Integer;
begin
  if FileExists(ExpandConstant('{app}\Purrsay.exe')) then
    Exec(ExpandConstant('{app}\Purrsay.exe'), '--stop', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  StopRunningPurrsay();
  Result := '';
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
    if SuppressibleMsgBox('Also delete your Purrsay notes, settings and downloaded voice files (about 1.9 GB)?',
                          mbConfirmation, MB_YESNO or MB_DEFBUTTON2, IDNO) = IDYES then
      DelTree(ExpandConstant('{localappdata}\Purrsay'), True, True, True);
end;
