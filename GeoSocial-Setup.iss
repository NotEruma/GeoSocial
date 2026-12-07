#define AppName "GeoSocial"
#define AppVersion "1.0.0"
#define AppPublisher "GeoSocial"
#define SourceDir SourcePath

[Setup]
AppId={{8B7A9C7D-7B5B-4F21-9F5C-3D6B0E4A71C2}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
DefaultDirName={autopf}\GeoSocial
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=admin
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern
Compression=lzma2/ultra64
SolidCompression=yes
OutputDir=dist
OutputBaseFilename=GeoSocial-Setup
Uninstallable=no
SetupLogging=yes
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Files]
; Empaquetar GeoSocial y excluir archivos temporales, cachés y datos privados.
Source: "{#SourceDir}\*"; DestDir: "{tmp}\GeoSocial-Payload"; \
    Flags: recursesubdirs createallsubdirs ignoreversion; \
    Excludes: ".git\*,.venv\*,__pycache__\*,*.pyc,*.pyo,.pytest_cache\*,.mypy_cache\*,dist\*,build\*,.env,seguridad\Credenciales-iniciales.txt,runtime\postgresql\data\*"

[Code]
var
  StartNowPage: TInputOptionWizardPage;

procedure InitializeWizard;
begin
  StartNowPage := CreateInputOptionPage(wpReady,
    'Inicio de GeoSocial',
    'Puedes iniciar GeoSocial ahora mismo.',
    'Selecciona si deseas iniciar el servidor y abrir el navegador al terminar la instalación:',
    False, False);
  StartNowPage.Add('Iniciar GeoSocial al finalizar la instalación y abrir el navegador');
  StartNowPage.Values[0] := False;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  BootstrapPath: String;
  Parameters: String;
begin
  if CurStep = ssPostInstall then
  begin
    WizardForm.StatusLabel.Caption := 'Instalando GeoSocial y preparando sus componentes...';
    WizardForm.Update;
    BootstrapPath := ExpandConstant('{tmp}\GeoSocial-Payload\scripts\windows\instalador-inno-bootstrap.ps1');
    Parameters := '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "' + BootstrapPath + '"';
    if StartNowPage.Values[0] then
      Parameters := Parameters + ' -StartNow';
    if not Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'), Parameters,
      '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
      RaiseException('No se pudo iniciar el motor de instalación de GeoSocial.');
    if ResultCode <> 0 then
      RaiseException('La instalación de GeoSocial terminó con error (' + IntToStr(ResultCode) + '). Revisa %TEMP%\GeoSocial-InnoSetup.log.');
  end;
end;
