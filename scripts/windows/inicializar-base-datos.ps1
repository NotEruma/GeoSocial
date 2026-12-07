param(
    [string]$DestinationRoot = (
        Join-Path $env:PROGRAMDATA "GeoSocial"
    )
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path

$PgBin = Join-Path $Root "runtime\postgresql\bin"
$PgData = Join-Path $DestinationRoot "postgresql\data"
$SecurityDir = Join-Path $DestinationRoot "seguridad"

$RequiredFiles = @(
    (Join-Path $PgBin "initdb.exe"),
    (Join-Path $PgBin "pg_ctl.exe"),
    (Join-Path $PgBin "psql.exe"),
    (Join-Path $PgBin "postgres.exe"),
    (Join-Path $Root "Database\GeosocialDB.sql"),
    (Join-Path $Root "scripts\crear_admin.py"),
    (Join-Path $Root "scripts\windows\generar-credenciales.ps1"),
    (Join-Path $Root "scripts\windows\guardar-credenciales.ps1"),
    (Join-Path $Root "scripts\windows\crear-configuracion.ps1")
)

Write-Host ""
Write-Host "============================================"
Write-Host " VALIDACION PREVIA DE INSTALACION GEOSOCIAL"
Write-Host "============================================"
Write-Host ""
Write-Host "=== 1. ARCHIVOS DEL PROYECTO ==="

foreach ($File in $RequiredFiles) {

    if (!(Test-Path $File -PathType Leaf)) {
        throw "Falta un archivo requerido: $File"
    }

    Write-Host "CORRECTO: $File"
}

Write-Host ""
Write-Host "=== 2. DIRECTORIOS DE DESTINO ==="

Write-Host "Destino: $DestinationRoot"
Write-Host "Datos PostgreSQL: $PgData"

if (Test-Path $PgData) {

    $ExistingItems = @(
        Get-ChildItem -LiteralPath $PgData -Force
    )

    if ($ExistingItems.Count -gt 0) {
        throw (
            "INSTALACION CANCELADA: el directorio de PostgreSQL " +
            "ya contiene archivos. No se modificará."
        )
    }

    Write-Host "AVISO: el directorio existe, pero está vacío."
}
else {
    Write-Host "CORRECTO: no existe un clúster previo en el destino."
}

Write-Host ""
Write-Host "=== 3. ARCHIVO DE CREDENCIALES ==="

$CredentialFile = Join-Path `
    $SecurityDir `
    "Credenciales-iniciales.txt"

if (Test-Path $CredentialFile -PathType Leaf) {
    throw (
        "INSTALACION CANCELADA: ya existe un archivo de " +
        "credenciales. No se sobrescribirá."
    )
}

Write-Host "CORRECTO: no existe un respaldo de credenciales previo."
Write-Host ""
Write-Host "============================================"
Write-Host " VALIDACION SUPERADA"
Write-Host "============================================"
Write-Host ""
Write-Host "No se inicializó PostgreSQL."
Write-Host "No se modificaron bases de datos."
Write-Host "No se generaron credenciales."
Write-Host ""
Write-Host "El destino está preparado para continuar."