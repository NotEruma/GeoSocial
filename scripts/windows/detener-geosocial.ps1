$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path

$Python = Join-Path $Root "runtime\Python\python.exe"
$PgCtl = Join-Path $Root "runtime\postgresql\bin\pg_ctl.exe"
$PgData = Join-Path $env:PROGRAMDATA "GeoSocial\postgresql\data"

$DataRoot = Join-Path $env:PROGRAMDATA "GeoSocial"
$AppPidFile = Join-Path $DataRoot "geosocial.pid"

Write-Host ""
Write-Host "Deteniendo GeoSocial..."
Write-Host ""

# 1. Detener FastAPI
if (Test-Path $AppPidFile) {

    $PidText = (Get-Content $AppPidFile -ErrorAction Stop |
        Select-Object -First 1).Trim()

    if ($PidText -notmatch '^\d+$') {
        throw "El archivo PID contiene un valor invalido. No se modifico."
    }

    $AppPid = [int]$PidText

    $AppProcess = Get-Process -Id $AppPid -ErrorAction SilentlyContinue
    $AppProcessInfo = Get-CimInstance Win32_Process `
        -Filter "ProcessId = $AppPid" `
        -ErrorAction SilentlyContinue

    $PortOwners = @(
        Get-NetTCPConnection -LocalPort 8000 -State Listen `
            -ErrorAction SilentlyContinue |
            Select-Object -ExpandProperty OwningProcess -Unique
    )

    if (-not $AppProcess -and $PortOwners.Count -eq 0) {
        Remove-Item $AppPidFile -Force
        Write-Host "Se retiró un archivo PID obsoleto; el proceso ya no existe."
    }
    else {
        $IsGeoSocial = (
            $AppProcess -and
            $AppProcess.ProcessName -ieq "python" -and
            $AppProcessInfo -and
            $AppProcessInfo.ExecutablePath -and
            $AppProcessInfo.ExecutablePath -ieq [System.IO.Path]::GetFullPath($Python) -and
            $AppProcessInfo.CommandLine -match '(?i)-m\s+uvicorn\s+app\.main:app' -and
            $PortOwners.Count -eq 1 -and
            [int]$PortOwners[0] -eq $AppPid
        )

        if (!$IsGeoSocial) {
            throw "No se pudo validar que el PID registrado sea el servidor GeoSocial. No se detuvo."
        }

            Write-Host "Proceso GeoSocial validado. PID: $AppPid"

        $TaskKill = Join-Path $env:WINDIR "System32\taskkill.exe"
        & $TaskKill /PID $AppPid /T /F

        if ($LASTEXITCODE -ne 0) {
            throw "Windows no pudo terminar el proceso FastAPI. Codigo: $LASTEXITCODE"
        }

        $Stopped = $false
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Milliseconds 500
            if (!(Get-Process -Id $AppPid -ErrorAction SilentlyContinue)) {
                $Stopped = $true
                break
            }
        }

        if (!$Stopped) {
            throw "FastAPI no termino dentro del tiempo esperado."
        }

        Write-Host "FastAPI detenido correctamente."
        Remove-Item $AppPidFile -Force
    }
}
else {
    $OrphanApiListeners = @(
        Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue
    )
    if ($OrphanApiListeners.Count -gt 0) {
        throw "El puerto 8000 sigue ocupado, pero no existe un PID registrado. No se detendrá PostgreSQL para evitar interrumpir una aplicación que podría seguir activa."
    }
    Write-Host "No existe un PID registrado para GeoSocial."
}

if (!(Test-Path $PgCtl)) {
    throw "No se encontro pg_ctl.exe."
}

if (!(Test-Path (Join-Path $PgData "PG_VERSION"))) {
    Write-Host "No existe un cluster PostgreSQL inicializado."
}
else {
    Write-Host ""
    Write-Host "Comprobando PostgreSQL..."

    $PgStatusOutput = & $PgCtl -D $PgData status 2>&1
    $PgStatus = $LASTEXITCODE
    $PgStatusOutput | Out-Host

    if ($PgStatus -eq 0) {
        & $PgCtl -D $PgData -m fast -w stop

        if ($LASTEXITCODE -ne 0) {
            throw "No se pudo detener PostgreSQL correctamente."
        }

        Write-Host "PostgreSQL detenido correctamente."
    }
    elseif ($PgStatus -eq 3) {
        Write-Host "PostgreSQL ya estaba detenido."
    }
    else {
        throw "No se pudo determinar el estado de PostgreSQL (pg_ctl status: $PgStatus). No se asumirá que está detenido."
    }
}

Write-Host ""
Write-Host "======================================"
Write-Host "       GEOSOCIAL ESTA DETENIDO"
Write-Host "======================================"
Write-Host ""
Write-Host "Los datos y registros se conservaron."
Write-Host "Ubicacion de datos: $DataRoot"