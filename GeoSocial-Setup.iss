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
CreateAppDir=no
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
; Empaquetar GeoSocial y excluir temporales, cachés y datos privados.
Source: "{#SourceDir}\*"; DestDir: "{tmp}\GeoSocial-Payload"; \
    Flags: recursesubdirs createallsubdirs ignoreversion; \
    Excludes: ".git\*,.venv\*,__pycache__\*,*.pyc,*.pyo,.pytest_cache\*,.mypy_cache\*,dist\*,build\*,.env,seguridad\Credenciales-iniciales.txt,runtime\postgresql\data\*"

[Code]
var
  ExistingInstallPage: TWizardPage;
  DeleteConfirmPage: TInputQueryWizardPage;
  StartNowPage: TInputOptionWizardPage;
  KeepDataRadio: TNewRadioButton;
  DeleteDataRadio: TNewRadioButton;
  ExistingInstallFound: Boolean;
  ExistingApplicationRoot: String;
  SelectedAction: String;

function InitializeSetup(): Boolean;
var
  AppRoot64: String;
begin
  Result := True;
  ExistingInstallFound := False;
  SelectedAction := 'Install';
  AppRoot64 := ExpandConstant('{autopf}') + '\GeoSocial';
  if FileExists(AppRoot64 + '\.geosocial-package') then
  begin
    ExistingInstallFound := True;
    ExistingApplicationRoot := AppRoot64;
  end;
end;

procedure InitializeWizard;
var
  InfoLabel: TNewStaticText;
  KeepDetailLabel: TNewStaticText;
  DeleteDetailLabel: TNewStaticText;
begin
  if ExistingInstallFound then
  begin
    ExistingInstallPage := CreateCustomPage(wpWelcome,
      'Desinstalación de GeoSocial',
      'Se detectó una instalación existente. Selecciona cómo deseas desinstalarla.');

    InfoLabel := TNewStaticText.Create(ExistingInstallPage);
    InfoLabel.Parent := ExistingInstallPage.Surface;
    InfoLabel.Left := 0;
    InfoLabel.Top := 0;
    InfoLabel.Width := ExistingInstallPage.SurfaceWidth;
    InfoLabel.Height := ScaleY(48);
    InfoLabel.AutoSize := False;
    InfoLabel.WordWrap := True;
    InfoLabel.Caption := 'Ubicación detectada: ' + ExistingApplicationRoot + #13#10 +
      'Elige si deseas retirar únicamente la aplicación o eliminar también sus datos.';

    KeepDataRadio := TNewRadioButton.Create(ExistingInstallPage);
    KeepDataRadio.Parent := ExistingInstallPage.Surface;
    KeepDataRadio.Left := ScaleX(8);
    KeepDataRadio.Top := ScaleY(66);
    KeepDataRadio.Width := ExistingInstallPage.SurfaceWidth - ScaleX(16);
    KeepDataRadio.Height := ScaleY(20);
    KeepDataRadio.Caption := 'Desinstalar y conservar los datos';
    KeepDataRadio.Checked := True;

    KeepDetailLabel := TNewStaticText.Create(ExistingInstallPage);
    KeepDetailLabel.Parent := ExistingInstallPage.Surface;
    KeepDetailLabel.Left := ScaleX(28);
    KeepDetailLabel.Top := ScaleY(88);
    KeepDetailLabel.Width := ExistingInstallPage.SurfaceWidth - ScaleX(36);
    KeepDetailLabel.Height := ScaleY(34);
    KeepDetailLabel.AutoSize := False;
    KeepDetailLabel.WordWrap := True;
    KeepDetailLabel.Caption := 'Retira la aplicación, las tareas y los accesos directos. Conserva la base de datos, configuración y credenciales.';

    DeleteDataRadio := TNewRadioButton.Create(ExistingInstallPage);
    DeleteDataRadio.Parent := ExistingInstallPage.Surface;
    DeleteDataRadio.Left := ScaleX(8);
    DeleteDataRadio.Top := ScaleY(132);
    DeleteDataRadio.Width := ExistingInstallPage.SurfaceWidth - ScaleX(16);
    DeleteDataRadio.Height := ScaleY(20);
    DeleteDataRadio.Caption := 'Desinstalar y eliminar todos los datos';

    DeleteDetailLabel := TNewStaticText.Create(ExistingInstallPage);
    DeleteDetailLabel.Parent := ExistingInstallPage.Surface;
    DeleteDetailLabel.Left := ScaleX(28);
    DeleteDetailLabel.Top := ScaleY(154);
    DeleteDetailLabel.Width := ExistingInstallPage.SurfaceWidth - ScaleX(36);
    DeleteDetailLabel.Height := ScaleY(44);
    DeleteDetailLabel.AutoSize := False;
    DeleteDetailLabel.WordWrap := True;
    DeleteDetailLabel.Caption := 'Además de la aplicación, elimina PostgreSQL, archivos de datos, configuración y respaldo de credenciales. Esta acción es irreversible.';

    DeleteConfirmPage := CreateInputQueryPage(ExistingInstallPage.ID,
      'Confirmar eliminación de datos',
      'Esta operación es irreversible.',
      'Para continuar, escribe exactamente la frase que aparece a continuación:');
    DeleteConfirmPage.Add('Frase de confirmación (escribe DELETE DATA):', False);
  end
  else
  begin
    StartNowPage := CreateInputOptionPage(wpReady,
      'Inicio de GeoSocial',
      'Puedes iniciar GeoSocial ahora mismo.',
      'Selecciona si deseas iniciar el servidor y abrir el navegador al terminar la instalación:',
      False, False);
    StartNowPage.Add('Iniciar GeoSocial al finalizar la instalación y abrir el navegador');
    StartNowPage.Values[0] := False;
  end;
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := False;
  if ExistingInstallFound then
  begin
    if PageID = DeleteConfirmPage.ID then
      Result := not DeleteDataRadio.Checked;
  end;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if not ExistingInstallFound then
    Exit;

  WizardForm.Caption := 'Desinstalar - GeoSocial {#AppVersion}';
  if CurPageID = wpWelcome then
  begin
    WizardForm.WelcomeLabel1.Caption := 'Desinstalar GeoSocial';
    WizardForm.WelcomeLabel2.Caption :=
      'Este asistente te ayudará a desinstalar GeoSocial. Podrás conservar tus datos o eliminarlos completamente.';
  end
  else if CurPageID = wpReady then
  begin
    WizardForm.PageNameLabel.Caption := 'Listo para desinstalar';
    WizardForm.PageDescriptionLabel.Caption :=
      'El asistente está preparado para ejecutar la desinstalación seleccionada.';
    WizardForm.NextButton.Caption := 'Desinstalar';
  end
  else if CurPageID = wpInstalling then
  begin
    WizardForm.PageNameLabel.Caption := 'Desinstalando GeoSocial';
    WizardForm.PageDescriptionLabel.Caption :=
      'Espera mientras se completa la operación. No cierres este asistente.';
  end
  else if CurPageID = wpFinished then
  begin
    WizardForm.PageNameLabel.Caption := 'Desinstalación completada';
    WizardForm.PageDescriptionLabel.Caption :=
      'GeoSocial se ha desinstalado. Puedes ejecutar nuevamente el instalador para instalarlo.';
  end;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if ExistingInstallFound and (CurPageID = ExistingInstallPage.ID) then
  begin
    if DeleteDataRadio.Checked then
      SelectedAction := 'UninstallDeleteData'
    else
      SelectedAction := 'UninstallKeepData';
  end
  else if ExistingInstallFound and (CurPageID = DeleteConfirmPage.ID) then
  begin
    if DeleteConfirmPage.Values[0] <> 'DELETE DATA' then
    begin
      MsgBox('La frase no coincide. No se eliminarán los datos.', mbError, MB_OK);
      Result := False;
    end;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  BootstrapPath: String;
  Parameters: String;
begin
  if CurStep = ssPostInstall then
  begin
    if not ExistingInstallFound then
      WizardForm.StatusLabel.Caption := 'Instalando GeoSocial y preparando sus componentes...'
    else if SelectedAction = 'UninstallKeepData' then
      WizardForm.StatusLabel.Caption := 'Desinstalando GeoSocial y conservando los datos...'
    else
      WizardForm.StatusLabel.Caption := 'Desinstalando GeoSocial y eliminando todos los datos...';
    WizardForm.Update;

    BootstrapPath := ExpandConstant('{tmp}\GeoSocial-Payload\scripts\windows\instalador-inno-bootstrap.ps1');
    Parameters := '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "' + BootstrapPath + '" -Action ' + SelectedAction;
    if not ExistingInstallFound then
    begin
      if StartNowPage.Values[0] then
        Parameters := Parameters + ' -StartNow';
    end;

    if not Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'), Parameters,
      '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
      RaiseException('No se pudo iniciar el motor de GeoSocial.');

    if ResultCode <> 0 then
      RaiseException('La operación de GeoSocial terminó con error (' + IntToStr(ResultCode) + '). Revisa %TEMP%\GeoSocial-InnoSetup.log.');

    if ExistingInstallFound then
      MsgBox('GeoSocial se desinstaló correctamente.' + #13#10 +
        'Para instalarlo nuevamente, ejecuta otra vez GeoSocial-Setup.exe.', mbInformation, MB_OK);
  end;
end;
