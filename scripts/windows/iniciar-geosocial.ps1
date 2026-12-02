$ErrorActionPreference = "Stop"

# Directorio raíz del proyecto
$Root = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path

# Rutas de los componentes privados
$Python = Join-Path $Root "runtime/python/python.exe"
$PgCtl = Join-Path $Root "runtime/postgresql/bin/pg_ctl.exe"
$PgData = Join-Path $Root "runtime/postgresql/data"

# Archivos de control y registros
$Logs = Join-Path $Root "logs"
$AppPidFile = Join-Path $Logs "geosocial.pid"
$PgLog = Join-Path $Logs "postgresql.log"
$AppLog = Join-Path $Logs "geosocial.log"
$Port = 8000

New-Item -ItemType Directory -Force -Path $Logs | Out-Null

# Comprobar que los componentes existen
if (!(Test-Path $Python)) {
    throw "No se encuentra Python privado: $Python"
}

if (!(Test-Path $PgCtl)) {
    throw "No se encuentra PostgreSQL privado: $PgCtl"
}

if (!(Test-Path $PgData)) {
    throw "No se encuentra la base de datos privada: $PgData"
}

# Evitar iniciar dos instancias
if (Test-Path $AppPidFile) {
    $OldPid = Get-Content $AppPidFile -ErrorAction SilentlyContinue
    if ($OldPid -and (Get-Process -Id ([int]$OldPid) -ErrorAction SilentlyContinue)) {
        Write-Host "GeoSocial ya está ejecutándose."
        exit 0
    }
    Remove-Item $AppPidFile -Force
}

# Iniciar PostgreSQL si todavía no está activo
$PgStatus = & $PgCtl -D $PgData status 2>&1

if ($LASTEXITCODE -ne 0) {
    Write-Host "Iniciando PostgreSQL..."
    & $PgCtl -D $PgData -l $PgLog -w start

    if ($LASTEXITCODE -ne 0) {
        throw "No fue posible iniciar PostgreSQL. Revisa logs/postgresql.log"
    }
}

# Iniciar FastAPI
Write-Host "Iniciando GeoSocial..."

$Process = Start-Process `
    -FilePath $Python `
    -ArgumentList @(
        "-m", "uvicorn",
        "app.main:app",
        "--host", "0.0.0.0",
        "--port", "$Port"
    ) `
    -WorkingDirectory $Root `
    -RedirectStandardOutput $AppLog `
    -RedirectStandardError $AppLog `
    -PassThru `
    -WindowStyle Hidden

Set-Content -Path $AppPidFile -Value $Process.Id

# Detectar dirección IPv4 local
$Addresses = Get-NetIPAddress -AddressFamily IPv4 |
    Where-Object {
        $_.IPAddress -match '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)' -and
        $_.IPAddress -ne "127.0.0.1"
    } |
    Select-Object -ExpandProperty IPAddress -Unique

Write-Host ""
Write-Host "GeoSocial está iniciándose."
Write-Host "Equipo local: http://127.0.0.1:$Port"

foreach ($Address in $Addresses) {
    Write-Host "Acceso desde la red: http://${Address}:$Port"
}

Write-Host ""
Write-Host "Para detener GeoSocial utiliza el acceso directo correspondiente."

# Abrir en una ventana independiente si está disponible Edge o Chrome
$Url = "http://127.0.0.1:$Port"

$Edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
$Chrome = "$env:ProgramFiles\Google\Chrome\Application\chrome.exe"

if (Test-Path $Edge) {
    Start-Process -FilePath $Edge -ArgumentList "--app=$Url"
}
elseif (Test-Path $Chrome) {
    Start-Process -FilePath $Chrome -ArgumentList "--app=$Url"
}
else {
    Start-Process $Url
}
