#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$OutputPath = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$Validator = Join-Path $ProjectRoot 'tests\windows\Validar-Paquete.ps1'
$WindowsPowerShell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$IExpress = Join-Path $env:WINDIR 'System32\iexpress.exe'
if (-not (Test-Path -LiteralPath $IExpress -PathType Leaf)) {
    $IExpress = Join-Path $env:WINDIR 'Sysnative\iexpress.exe'
}

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputDirectory = Join-Path $ProjectRoot 'dist'
    $OutputPath = Join-Path $OutputDirectory 'GeoSocial-Setup.exe'
}
else {
    $OutputPath = [System.IO.Path]::GetFullPath($OutputPath)
    $OutputDirectory = Split-Path -Parent $OutputPath
}

if (-not (Test-Path -LiteralPath $Validator -PathType Leaf)) {
    throw "No se encontró el validador: $Validator"
}
if (-not (Test-Path -LiteralPath (Join-Path $ProjectRoot 'runtime\Python\python.exe') -PathType Leaf)) {
    throw 'No se encontró runtime\Python\python.exe. Ejecuta este generador desde el proyecto completo con runtime.'
}
if (-not (Test-Path -LiteralPath $IExpress -PathType Leaf)) {
    throw 'No se encontró IExpress de Windows (iexpress.exe). No se generó ningún ejecutable.'
}

New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$BuildId = [Guid]::NewGuid().ToString('N')
$WorkRoot = Join-Path $env:TEMP "GeoSocial-ExeBuild-$BuildId"
$StageRoot = Join-Path $WorkRoot 'payload'
$IExpressRoot = Join-Path $WorkRoot 'iexpress'
$PayloadZip = Join-Path $IExpressRoot 'GeoSocial-Payload.zip'
$SedPath = Join-Path $IExpressRoot 'GeoSocial-Setup.sed'
$LauncherPath = Join-Path $IExpressRoot 'Install-GeoSocial.cmd'
$BootstrapPath = Join-Path $IExpressRoot 'Install-GeoSocial.ps1'
$BuildSucceeded = $false

New-Item -ItemType Directory -Path $StageRoot, $IExpressRoot -Force | Out-Null

try {
    Write-Host ''
    Write-Host '=============================================='
    Write-Host ' GENERADOR DEL INSTALADOR EJECUTABLE GEOSOCIAL'
    Write-Host '=============================================='
    Write-Host "Origen:  $ProjectRoot"
    Write-Host "Salida:  $OutputPath"
    Write-Host ''
    Write-Host '1/5 - Copiando el proyecto y runtime al area temporal...'

    $Robocopy = Join-Path $env:WINDIR 'System32\robocopy.exe'
    $CopyArgs = @(
        $ProjectRoot,
        $StageRoot,
        '/E', '/COPY:DAT', '/DCOPY:DAT', '/R:1', '/W:1',
        '/XD',
        (Join-Path $ProjectRoot '.git'),
        (Join-Path $ProjectRoot '.venv'),
        (Join-Path $ProjectRoot '__pycache__'),
        (Join-Path $ProjectRoot '.pytest_cache'),
        (Join-Path $ProjectRoot '.mypy_cache'),
        (Join-Path $ProjectRoot 'dist'),
        (Join-Path $ProjectRoot 'tools'),
        (Join-Path $ProjectRoot 'runtime\postgresql\data'),
        '/XF', '.env', '*.pyc', '*.pyo', 'Credenciales-iniciales.txt'
    )
    & $Robocopy @CopyArgs | Out-Host
    $CopyCode = $LASTEXITCODE
    if ($CopyCode -ge 8) {
        throw "Robocopy no pudo preparar el paquete (codigo $CopyCode)."
    }

    # Defensa adicional: no permitir que secretos o un clúster local se filtren al EXE.
    $ForbiddenFiles = @(
        (Join-Path $StageRoot '.env'),
        (Join-Path $StageRoot 'seguridad\Credenciales-iniciales.txt'),
        (Join-Path $StageRoot 'runtime\postgresql\data\PG_VERSION')
    )
    foreach ($Forbidden in $ForbiddenFiles) {
        if (Test-Path -LiteralPath $Forbidden) {
            throw "El area temporal contiene un archivo local/sensible que no se debe distribuir: $Forbidden"
        }
    }
    $NestedEnv = @(Get-ChildItem -LiteralPath $StageRoot -Filter '.env' -File -Recurse -Force -ErrorAction SilentlyContinue)
    $NestedCredentials = @(Get-ChildItem -LiteralPath $StageRoot -Filter 'Credenciales-iniciales.txt' -File -Recurse -Force -ErrorAction SilentlyContinue)
    if ($NestedEnv.Count -gt 0 -or $NestedCredentials.Count -gt 0) {
        throw 'Se detectaron archivos .env o respaldos de credenciales dentro del paquete temporal.'
    }

    Write-Host ''
    Write-Host '2/5 - Ejecutando Validar-Paquete.ps1 sobre la copia que se distribuira...'
    $ValidatorArgs = '-NoProfile -ExecutionPolicy Bypass -File "' + $Validator + '"'
    $ValidatorProcess = Start-Process -FilePath $WindowsPowerShell -ArgumentList $ValidatorArgs -Wait -PassThru
    if ($ValidatorProcess.ExitCode -ne 0) {
        throw "El validador del proyecto devolvio codigo $($ValidatorProcess.ExitCode). No se genero el EXE."
    }

    # La validacion se ejecuta tambien sobre el staging: garantiza que el payload
    # final conserva runtime, scripts y estructura antes de comprimir.
    $StageValidator = Join-Path $StageRoot 'tests\windows\Validar-Paquete.ps1'
    $StageValidatorArgs = '-NoProfile -ExecutionPolicy Bypass -File "' + $StageValidator + '"'
    $StageValidatorProcess = Start-Process -FilePath $WindowsPowerShell -ArgumentList $StageValidatorArgs -Wait -PassThru
    if ($StageValidatorProcess.ExitCode -ne 0) {
        throw "La copia preparada no supero Validar-Paquete.ps1 (codigo $($StageValidatorProcess.ExitCode))."
    }

    Write-Host ''
    Write-Host '3/5 - Comprimiendo el payload completo (incluye runtime local)...'
    if (Test-Path -LiteralPath $PayloadZip) { Remove-Item -LiteralPath $PayloadZip -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory(
        $StageRoot,
        $PayloadZip,
        [System.IO.Compression.CompressionLevel]::Optimal,
        $false
    )
    $PayloadInfo = Get-Item -LiteralPath $PayloadZip
    if ($PayloadInfo.Length -gt 1800MB) {
        throw 'El payload comprimido supera 1.8 GB. IExpress no es una opcion segura para este tamano; no se genero el EXE.'
    }
    Write-Host ('Payload: {0:N0} MB' -f ($PayloadInfo.Length / 1MB))

    Write-Host ''
    Write-Host '4/5 - Creando el lanzador con elevacion UAC...'
    $Bootstrap = @'
#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$Payload = Join-Path $PSScriptRoot 'GeoSocial-Payload.zip'
$ExtractRoot = Join-Path $env:TEMP ('GeoSocial-Setup-' + [Guid]::NewGuid().ToString('N'))
if (-not (Test-Path -LiteralPath $Payload -PathType Leaf)) { throw "No se encontro el payload: $Payload" }
New-Item -ItemType Directory -Path $ExtractRoot -Force | Out-Null
try {
    Expand-Archive -LiteralPath $Payload -DestinationPath $ExtractRoot -Force
    $Installer = Join-Path $ExtractRoot 'scripts\windows\instalar-geosocial.ps1'
    if (-not (Test-Path -LiteralPath $Installer -PathType Leaf)) { throw 'El payload no contiene el instalador de GeoSocial.' }
    $PowerShell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $Arguments = '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "' + $Installer + '"'
    Write-Host 'Se solicitara autorizacion de administrador para instalar GeoSocial.'
    $Process = Start-Process -FilePath $PowerShell -ArgumentList $Arguments -Verb RunAs -Wait -PassThru
    if ($Process.ExitCode -ne 0) {
        Write-Host "El instalador termino con codigo $($Process.ExitCode). Se conserva el paquete extraido para diagnostico: $ExtractRoot" -ForegroundColor Yellow
        exit $Process.ExitCode
    }
    Remove-Item -LiteralPath $ExtractRoot -Recurse -Force
    exit 0
}
catch {
    Write-Host "No se pudo iniciar la instalacion: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Se conserva el paquete extraido para diagnostico: $ExtractRoot" -ForegroundColor Yellow
    exit 1
}
'@
    [System.IO.File]::WriteAllText($BootstrapPath, $Bootstrap, [System.Text.UTF8Encoding]::new($false))
    $Launcher = @'
@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-GeoSocial.ps1"
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" (
  echo.
  echo GeoSocial no pudo completar el proceso. Codigo: %RESULT%
  pause
)
exit /b %RESULT%
'@
    [System.IO.File]::WriteAllText($LauncherPath, $Launcher, [System.Text.Encoding]::ASCII)

    $Sed = @"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=1
HideExtractAnimation=0
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=
DisplayLicense=
FinishMessage=
TargetName=$OutputPath
FriendlyName="GeoSocial Setup"
AppLaunched=Install-GeoSocial.cmd
PostInstallCmd=<None>
AdminQuietInstCmd=
UserQuietInstCmd=
SourceFiles=SourceFiles
[SourceFiles]
SourceFiles0=$IExpressRoot
[SourceFiles0]
%FILE0%=
%FILE1%=
%FILE2%=
[Strings]
FILE0="GeoSocial-Payload.zip"
FILE1="Install-GeoSocial.cmd"
FILE2="Install-GeoSocial.ps1"
"@
    [System.IO.File]::WriteAllText($SedPath, $Sed, [System.Text.Encoding]::Default)

    Write-Host ''
    Write-Host '5/5 - Generando el ejecutable autoextraible con IExpress...'
    if (Test-Path -LiteralPath $OutputPath) { Remove-Item -LiteralPath $OutputPath -Force }
    Write-Host "Archivo SED: $SedPath"
    # Sin /Q: permite que IExpress muestre su mensaje nativo si rechaza el SED.
    $IExpressArguments = '/N "' + $SedPath + '"'
    $IExpressProcess = Start-Process -FilePath $IExpress -ArgumentList $IExpressArguments -Wait -PassThru
    if ($IExpressProcess.ExitCode -ne 0) {
        throw "IExpress termino con codigo $($IExpressProcess.ExitCode). Se conserva el area de diagnostico: $WorkRoot"
    }
    if (-not (Test-Path -LiteralPath $OutputPath -PathType Leaf)) {
        throw 'IExpress finalizo sin error, pero no se encontro el EXE de salida.'
    }

    $OutputInfo = Get-Item -LiteralPath $OutputPath
    Write-Host ''
    Write-Host '==============================================' -ForegroundColor Green
    Write-Host '       INSTALADOR GEOSOCIAL GENERADO'
    Write-Host '==============================================' -ForegroundColor Green
    Write-Host "Archivo: $($OutputInfo.FullName)"
    Write-Host ('Tamano:  {0:N0} MB' -f ($OutputInfo.Length / 1MB))
    Write-Host 'El EXE solicita elevacion UAC y luego ejecuta el instalador existente.'
    Write-Host 'No se instala ni se desinstala GeoSocial durante la generacion.'
    $BuildSucceeded = $true
}
finally {
    if ($BuildSucceeded -and (Test-Path -LiteralPath $WorkRoot)) {
        Remove-Item -LiteralPath $WorkRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    elseif (Test-Path -LiteralPath $WorkRoot) {
        Write-Host "Se conservaron los archivos temporales para diagnostico: $WorkRoot" -ForegroundColor Yellow
        if (Test-Path -LiteralPath $SedPath) { Write-Host "SED: $SedPath" -ForegroundColor Yellow }
    }
}
