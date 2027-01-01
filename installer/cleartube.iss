; Instalador de ClearTube para Windows (Inno Setup 6).
; No se invoca a mano: lo lanza tool/build_installer.ps1, que compila el release
; y pasa -DVcRedist=<carpeta con las DLL del runtime de Visual C++>.
;
; SPDX-License-Identifier: GPL-3.0-or-later

#define AppName "ClearTube"
#define AppVersion "1.2.2"
#define AppPublisher "Miguel González Oreiro"
#define AppUrl "https://github.com/mgoreiro/ClearTube"
#ifndef VcRedist
  #error Falta -DVcRedist=<ruta a Microsoft.VC143.CRT\x64>
#endif

[Setup]
; GUID propio de ClearTube: no cambiarlo nunca (identifica la instalación).
AppId={{9E4B6F0C-3D52-4C1A-8B7E-5A2D1F6C0E83}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppUrl}
AppSupportURL={#AppUrl}/issues
AppUpdatesURL={#AppUrl}/releases
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
; Se instala solo para el usuario, sin pedir permisos de administrador.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile=..\LICENSE
OutputDir=..\dist
OutputBaseFilename=ClearTube-{#AppVersion}-setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\cleartube.exe
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; La app y sus DLL (incluye curl.exe, libmpv y los recursos).
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion
; Runtime de Visual C++ (despliegue local; Flutter no lo incluye).
Source: "{#VcRedist}\*.dll"; DestDir: "{app}"; Flags: ignoreversion
; Textos legales, siempre visibles junto a la app.
Source: "..\LICENSE"; DestDir: "{app}\licenses"; DestName: "ClearTube-GPL-3.0.txt"; Flags: ignoreversion
Source: "..\THIRD_PARTY_NOTICES.md"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "..\third_party\licenses\*"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\CHANGELOG.md"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\cleartube.exe"
Name: "{group}\Licencias"; Filename: "{app}\licenses"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\cleartube.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\cleartube.exe"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
; Tras una actualización lanzada desde la propia app (/UPDATE=1) se vuelve a abrir.
; runasoriginaluser: la app no debe arrancar con permisos de administrador.
Filename: "{app}\cleartube.exe"; Flags: nowait runasoriginaluser; Check: IsAppUpdate

[Code]
// Al desinstalar se pregunta si se borran también los datos del usuario
// (sesión cifrada, ajustes y registros), que viven fuera de la carpeta de la app.
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  DataDir: String;
begin
  // En desinstalación silenciosa no se pregunta (y no se borra nada).
  if (CurUninstallStep = usPostUninstall) and (not UninstallSilent) then
  begin
    DataDir := ExpandConstant('{userappdata}\dev.cleartube');
    if DirExists(DataDir) then
      if MsgBox('¿Quieres borrar también tus datos de ClearTube (sesión iniciada, ajustes y registros)?' + #13#10 + DataDir,
                mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
        DelTree(DataDir, True, True, True);
  end;
end;

function IsAppUpdate: Boolean;
begin
  Result := ExpandConstant('{param:UPDATE|0}') = '1';
end;
