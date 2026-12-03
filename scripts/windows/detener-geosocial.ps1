$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path

$Python = Join-Path $Root "runtime\Python\python.exe"
$PgCtl = Join-Path $Root "runtime\postgresql\bin\pg_ctl.exe"
$PgData = Join-Path $env:PROGRAMDATA "GeoSocial\postgresql\data"

$DataRoot = Join-Path $env:PROGRAMDATA "GeoSocial"
$Logs = Join-Path $DataRoot "logs"

$AppPidFile = Join-Path $DataRoot "geosocial.pid"

Write-Host ""
Write-Host "Deteniendo GeoSocial..."
Write-Host ""

if (Test-Path $AppPidFile) {

    $PidText = (Get-Content $AppPidFile -ErrorAction SilentlyContinue |
        Select-Object -First 1)

    if ($PidText -match '^\d+$') {

        $AppProcess = Get-CimInstance Win32_Process `
            -Filter "ProcessId = $PidText" `
            -ErrorAction SilentlyContinue

        if ($AppProcess) {

            $IsGeoSocial = (
                $AppProcess.ExecutablePath -eq $Python -and
                $AppProcess.CommandLine -match 'uvicorn.*app\.main:app'
            )

            if ($IsGeoSocial) {

                Stop-Process -Id ([int]$PidText) -ErrorAction Stop

                $Stopped = $false

                for ($i = 0; $i -lt 20; $i++) {
                    Start-Sleep -Milliseconds 500

                    $Check = Get-Process -Id ([int]$PidText) `
                        -ErrorAction SilentlyContinue

                    if (!$Check) {
                        $Stopped = $true
                        break
                    }
                }

                if (!$Stopped) {
                    throw "FastAPI no terminó dentro del tiempo esperado."
                }

                Write-Host "FastAPI detenido correctamente."
            }
            else {
                Write-Warning "El PID registrado no corresponde al proceso esperado. No se detuvo."
            }
        }
        else {
            Write-Host "El proceso de GeoSocial ya no estaba activo."
        }
    }
    else {
        Write-Warning "El archivo PID contiene un valor inválido."
    }

    Remove-Item $AppPidFile -Force
}
else {
    Write-Host "No existe un PID registrado para GeoSocial."
}

if (!(Test-Path $PgCtl)) {
    Write-Warning "No se encontró pg_ctl.exe. Se omite la detención de PostgreSQL."
}
elseif (Test-Path (Join-Path $PgData "PG_VERSION")) {

    Write-Host ""
    Write-Host "Deteniendo PostgreSQL..."

    & $PgCtl -D $PgData status 2>&1 | Out-Host
    $PgStatus = $LASTEXITCODE

    if ($PgStatus -eq 0) {

        & $PgCtl -D $PgData -m fast -w stop

        if ($LASTEXITCODE -ne 0) {
            throw "No se pudo detener PostgreSQL correctamente."
        }

        Write-Host "PostgreSQL detenido correctamente."
    }
    else {
        Write-Host "PostgreSQL ya estaba detenido."
    }
}
else {
    Write-Host "No existe un clúster PostgreSQL inicializado."
}

Write-Host ""
Write-Host "======================================"
Write-Host "       GEOSOCIAL ESTA DETENIDO"
Write-Host "======================================"
Write-Host ""
Write-Host "Los datos y registros se conservaron."
Write-Host "Ubicacion de datos: $DataRoot"
Write-Host ""