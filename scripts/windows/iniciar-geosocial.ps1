param(
    [switch]$OpenBrowser
)

$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path

$Python = Join-Path $Root "runtime\Python\python.exe"
$PgCtl = Join-Path $Root "runtime\postgresql\bin\pg_ctl.exe"
$PgBin = Join-Path $Root "runtime\postgresql\bin"
$PgData = Join-Path $env:PROGRAMDATA "GeoSocial\postgresql\data"

$DataRoot = Join-Path $env:PROGRAMDATA "GeoSocial"
$env:GEOSOCIAL_DATA_DIR = $DataRoot
$Logs = Join-Path $DataRoot "logs"

$PgLog = Join-Path $Logs "postgresql.log"
$AppOutLog = Join-Path $Logs "geosocial-stdout.log"
$AppErrLog = Join-Path $Logs "geosocial-stderr.log"
$AppPidFile = Join-Path $DataRoot "geosocial.pid"

$PgPort = 54327
$AppPort = 8000

New-Item -ItemType Directory -Force -Path $Logs | Out-Null

if (!(Test-Path $Python)) {
    throw "No se encuentra Python: $Python"
}

if (!(Test-Path $PgCtl)) {
    throw "No se encuentra PostgreSQL: $PgCtl"
}

$EnvFile = Join-Path $DataRoot ".env"

if (!(Test-Path $EnvFile -PathType Leaf)) {
    throw "No se encuentra el archivo de configuración: $EnvFile"
}

$env:GEOSOCIAL_ENV_FILE = $EnvFile

if (!(Test-Path (Join-Path $PgData "PG_VERSION"))) {
    throw @"
PostgreSQL todavía no está inicializado.

No se encontró el clúster en:
$PgData

Ejecuta primero el instalador de GeoSocial para preparar la base de datos.
No se ha modificado ni eliminado ningún dato.
"@
}

Write-Host "Comprobando PostgreSQL..."

& $PgCtl -D $PgData status 2>&1 | Out-Host
$PgStatus = $LASTEXITCODE

if ($PgStatus -eq 3) {
    Write-Host "Iniciando PostgreSQL..."

    $env:PATH = "$PgBin;$env:PATH"

    & $PgCtl `
        -D $PgData `
        -l $PgLog `
        -o "-p $PgPort -h 127.0.0.1" `
        -w start

    if ($LASTEXITCODE -ne 0) {
        throw "No se pudo iniciar PostgreSQL. Revisa: $PgLog"
    }
}
elseif ($PgStatus -eq 0) {
    Write-Host "PostgreSQL ya está activo."
}
else {
    throw "No se pudo determinar el estado de PostgreSQL (pg_ctl status: $PgStatus). Revisa: $PgLog"
}

if (Test-Path $AppPidFile) {
    $OldPidText = (Get-Content $AppPidFile -ErrorAction SilentlyContinue | Select-Object -First 1)

    if ($OldPidText -match '^\d+$') {
        $OldProcess = Get-CimInstance Win32_Process `
            -Filter "ProcessId = $OldPidText" `
            -ErrorAction SilentlyContinue

        if (
            $OldProcess -and
            $OldProcess.ExecutablePath -eq $Python -and
            $OldProcess.CommandLine -match 'uvicorn.*app\.main:app'
        ) {
            Write-Host "GeoSocial ya está ejecutándose."

            if ($OpenBrowser) {
                Start-Process "http://127.0.0.1:$AppPort"
            }

            exit 0
        }
    }

    Remove-Item $AppPidFile -Force
}

$ExistingListener = Get-NetTCPConnection `
    -LocalPort $AppPort `
    -State Listen `
    -ErrorAction SilentlyContinue

if ($ExistingListener) {
    throw "El puerto $AppPort ya está ocupado por otro proceso. No se iniciará otra instancia."
}

Write-Host "Iniciando GeoSocial..."

$env:PATH = "$PgBin;$env:PATH"

$Process = Start-Process `
    -FilePath $Python `
    -ArgumentList @(
        "-m",
        "uvicorn",
        "app.main:app",
        "--host",
        "0.0.0.0",
        "--port",
        "$AppPort"
    ) `
    -WorkingDirectory $Root `
    -RedirectStandardOutput $AppOutLog `
    -RedirectStandardError $AppErrLog `
    -PassThru `
    -WindowStyle Hidden

Set-Content -Path $AppPidFile -Value $Process.Id

$Ready = $false

for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Milliseconds 500

    $Process.Refresh()

    if ($Process.HasExited) {
        Remove-Item $AppPidFile -Force -ErrorAction SilentlyContinue
        throw "FastAPI terminó inesperadamente. Revisa los registros en $Logs"
    }

    $Client = New-Object System.Net.Sockets.TcpClient

    try {
        $Task = $Client.ConnectAsync("127.0.0.1", $AppPort)

        if ($Task.Wait(500) -and $Client.Connected) {
            $Ready = $true
            break
        }
    }
    catch {
        # Todavía no está disponible.
    }
    finally {
        $Client.Dispose()
    }
}

if (!$Ready) {
    try {
        Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue
        $Process.WaitForExit(5000)
    }
    catch {
        Write-Warning "No se pudo confirmar la terminación del proceso FastAPI (PID $($Process.Id))."
    }

    if (-not (Get-Process -Id $Process.Id -ErrorAction SilentlyContinue)) {
        Remove-Item $AppPidFile -Force -ErrorAction SilentlyContinue
    }

    throw "GeoSocial no respondió en el puerto $AppPort. Se intentó detener únicamente el proceso iniciado por esta tarea. Revisa los registros en $Logs"
}

Write-Host ""
Write-Host "======================================"
Write-Host "       GEOSOCIAL ESTA ACTIVO"
Write-Host "======================================"
Write-Host ""
Write-Host "Acceso local:"
Write-Host "http://127.0.0.1:$AppPort"
Write-Host ""

$Addresses = Get-NetIPAddress -AddressFamily IPv4 `
    -ErrorAction SilentlyContinue |
    Where-Object {
        $_.IPAddress -match '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)' -and
        $_.IPAddress -ne "127.0.0.1"
    } |
    Select-Object -ExpandProperty IPAddress -Unique

foreach ($Address in $Addresses) {
    Write-Host "Acceso desde la LAN:"
    Write-Host "http://${Address}:$AppPort"
    Write-Host ""
}

Write-Host "Registros: $Logs"
Write-Host "Para detener GeoSocial utiliza el acceso directo de detencion."

if ($OpenBrowser) {
    Start-Process "http://127.0.0.1:$AppPort"
}
