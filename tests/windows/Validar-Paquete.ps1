[CmdletBinding()]
param(
    [switch]$OmitirPruebaPython
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$ScriptRoot = Join-Path $ProjectRoot 'scripts\windows'
$Python = Join-Path $ProjectRoot 'runtime\Python\python.exe'
$ErrorsFound = [System.Collections.Generic.List[string]]::new()
$ChecksPassed = 0

function Add-Check {
    param([string]$Name, [bool]$Passed, [string]$FailureMessage)

    if ($Passed) {
        $script:ChecksPassed++
        Write-Host "[OK] $Name" -ForegroundColor Green
    }
    else {
        $script:ErrorsFound.Add($FailureMessage)
        Write-Host "[ERROR] $Name" -ForegroundColor Red
    }
}

Write-Host ''
Write-Host '=============================================='
Write-Host ' VALIDACION PREVIA DEL PAQUETE GEOSOCIAL'
Write-Host '=============================================='
Write-Host "Proyecto: $ProjectRoot"
Write-Host 'Modo: solo lectura; no instala, inicia ni elimina servicios.'
Write-Host ''

$RequiredFiles = @(
    'app\main.py',
    'Database\GeosocialDB.sql',
    'scripts\crear_admin.py',
    'scripts\windows\instalar-geosocial.ps1',
    'scripts\windows\inicializar-base-datos.ps1',
    'scripts\windows\iniciar-geosocial.ps1',
    'scripts\windows\detener-geosocial.ps1',
    'scripts\windows\desinstalar-geosocial.ps1',
    'scripts\windows\generar-credenciales.ps1',
    'scripts\windows\guardar-credenciales.ps1',
    'scripts\windows\crear-configuracion.ps1',
    'scripts\windows\geosocial-bandeja.ps1',
    'runtime\Python\python.exe',
    'runtime\Python\python313.dll',
    'runtime\postgresql\bin\initdb.exe',
    'runtime\postgresql\bin\pg_ctl.exe',
    'runtime\postgresql\bin\psql.exe',
    'runtime\postgresql\bin\createdb.exe',
    'runtime\postgresql\bin\postgres.exe',
    'runtime\postgresql\lib\postgis-3.dll',
    'runtime\postgresql\lib\postgis_topology-3.dll',
    'runtime\postgresql\share\extension\postgis.control',
    'runtime\postgresql\share\extension\postgis_topology.control',
    'runtime\postgresql\share\extension\postgis_tiger_geocoder.control'
)

foreach ($RelativePath in $RequiredFiles) {
    $FullPath = Join-Path $ProjectRoot $RelativePath
    Add-Check -Name "Archivo requerido: $RelativePath" `
        -Passed (Test-Path -LiteralPath $FullPath -PathType Leaf) `
        -FailureMessage "Falta el archivo requerido: $RelativePath"
}

$PowerShellFiles = @(Get-ChildItem -LiteralPath $ScriptRoot -Filter '*.ps1' -File)
Add-Check -Name 'Se encontraron los 12 scripts PowerShell del instalador' `
    -Passed ($PowerShellFiles.Count -eq 12) `
    -FailureMessage "Se esperaban 11 scripts PowerShell y se encontraron $($PowerShellFiles.Count)."

foreach ($File in $PowerShellFiles) {
    $Tokens = $null
    $ParseErrors = $null
    [System.Management.Automation.Language.Parser]::ParseFile(
        $File.FullName,
        [ref]$Tokens,
        [ref]$ParseErrors
    ) | Out-Null

    $ParseErrorCount = if ($null -eq $ParseErrors) { 0 } else { @($ParseErrors).Count }
    $ParseErrorMessages = if ($ParseErrorCount -gt 0) { @($ParseErrors | ForEach-Object { $_.Message }) -join '; ' } else { '' }
    Add-Check -Name "Sintaxis PowerShell: $($File.Name)" `
        -Passed ($ParseErrorCount -eq 0) `
        -FailureMessage "Errores de sintaxis en $($File.Name): $ParseErrorMessages"
}

# .env puede existir en el árbol de trabajo del desarrollador. No debe distribuirse,
# pero su mera presencia local no significa que forme parte del paquete.
$EnvPath = Join-Path $ProjectRoot '.env'
$GitIgnorePath = Join-Path $ProjectRoot '.gitignore'
$GitIgnoreRules = if (Test-Path -LiteralPath $GitIgnorePath -PathType Leaf) {
    @(Get-Content -LiteralPath $GitIgnorePath | ForEach-Object { $_.Trim() })
} else {
    @()
}
$EnvExcludedFromPackage = (
    -not (Test-Path -LiteralPath $EnvPath) -or
    ($GitIgnoreRules -contains '.env')
)
Add-Check -Name 'Archivo .env ausente o excluido del paquete mediante .gitignore' `
    -Passed $EnvExcludedFromPackage `
    -FailureMessage 'Existe un .env local, pero .gitignore no contiene una regla explícita para excluirlo del paquete.'

$ForbiddenPackageFiles = @(
    'seguridad\Credenciales-iniciales.txt',
    'runtime\postgresql\data\PG_VERSION'
)
foreach ($RelativePath in $ForbiddenPackageFiles) {
    $FullPath = Join-Path $ProjectRoot $RelativePath
    Add-Check -Name "No se incluye archivo local/sensible: $RelativePath" `
        -Passed (-not (Test-Path -LiteralPath $FullPath)) `
        -FailureMessage "El paquete contiene un archivo local o sensible que no debe distribuirse: $RelativePath"
}

# Los workers de PostgreSQL no deben canalizar stdout/stderr a través de PowerShell:
# postgres.exe puede heredar esos identificadores y dejar la tarea en Running.
$DatabaseInitPath = Join-Path $ScriptRoot 'inicializar-base-datos.ps1'
$DatabaseInitText = Get-Content -LiteralPath $DatabaseInitPath -Raw
$WorkersUseDetachedCmdRedirection = (
    $DatabaseInitText -match '(?s)\$InitWorkerContent\s*=\s*@".*?Start-Process.*?WaitForExit\(\)' -and
    $DatabaseInitText -match '(?s)\$ServerWorkerContent\s*=\s*@".*?Start-Process.*?WaitForExit\(\)' -and
    $DatabaseInitText -match '(?s)\$StopWorkerContent\s*=\s*@".*?Start-Process.*?WaitForExit\(\)' -and
    $DatabaseInitText -notmatch '\*>&1\s*\|\s*Out-File'
)
Add-Check -Name 'Workers PostgreSQL usan redirección directa y esperan solo al proceso cmd.exe' `
    -Passed $WorkersUseDetachedCmdRedirection `
    -FailureMessage 'Se detectó una tubería PowerShell en workers PostgreSQL o falta el patrón Start-Process/WaitForExit.'

$InstallerPath = Join-Path $ScriptRoot 'instalar-geosocial.ps1'
$InstallerText = Get-Content -LiteralPath $InstallerPath -Raw
$InstallerDoesNotImportData = (
    $InstallerText -notmatch '(?i)importar_inegi_2020|importar_resumen_eic2025|eic2025_carga' -and
    $InstallerText -notmatch '(?i)robocopy[^\r\n]*/MIR'
)
Add-Check -Name 'El instalador no importa conjuntos censales/EIC ni usa Robocopy /MIR' `
    -Passed $InstallerDoesNotImportData `
    -FailureMessage 'Se detectó una referencia de importación de datos o Robocopy /MIR en el instalador.'

if (-not $OmitirPruebaPython -and (Test-Path -LiteralPath $Python -PathType Leaf)) {
    Write-Host ''
    Write-Host 'Ejecutando prueba de importación del runtime Python incluido...'
    Push-Location $ProjectRoot
    try {
        $PythonSmokeTest = @'
import fastapi, uvicorn, psycopg, dotenv, jwt, pwdlib
import shapefile, pyproj, shapely, openpyxl, multipart, numpy
import app.main
print("Importaciones y app.main: correctas")
'@
        $PythonSmokeTest | & $Python -
        $PythonExitCode = $LASTEXITCODE
        Add-Check -Name 'Runtime Python 3.13 y dependencias de GeoSocial' `
            -Passed ($PythonExitCode -eq 0) `
            -FailureMessage "La prueba de importación Python terminó con código $PythonExitCode."
    }
    finally {
        Pop-Location
    }
}
elseif ($OmitirPruebaPython) {
    Write-Host '[OMITIDO] Prueba de importación Python solicitada por parámetro.' -ForegroundColor Yellow
}

Write-Host ''
Write-Host '=============================================='
Write-Host "Validaciones correctas: $ChecksPassed"
Write-Host "Errores: $($ErrorsFound.Count)"
Write-Host '=============================================='

if ($ErrorsFound.Count -gt 0) {
    Write-Host ''
    Write-Host 'Detalle de errores:' -ForegroundColor Red
    foreach ($Message in $ErrorsFound) { Write-Host " - $Message" }
    exit 1
}

Write-Host 'El paquete superó las validaciones previas.' -ForegroundColor Green
exit 0
