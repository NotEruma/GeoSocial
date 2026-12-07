[CmdletBinding()]
param(
    [switch]$ProbarInicioYDetencion
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ApplicationRoot = Join-Path $env:ProgramFiles 'GeoSocial'
$DataRoot = Join-Path $env:PROGRAMDATA 'GeoSocial'
$StateFile = Join-Path $DataRoot '.geosocial-install-state.json'
$PgData = Join-Path $DataRoot 'postgresql\data'
$PgCtl = Join-Path $ApplicationRoot 'runtime\postgresql\bin\pg_ctl.exe'
$Psql = Join-Path $ApplicationRoot 'runtime\postgresql\bin\psql.exe'
$EnvFile = Join-Path $DataRoot '.env'
$CredentialFile = Join-Path $DataRoot 'seguridad\Credenciales-iniciales.txt'
$StartTaskName = 'GeoSocial-Iniciar'
$StopTaskName = 'GeoSocial-Detener'
$ErrorsFound = [System.Collections.Generic.List[string]]::new()

function Assert-Check {
    param([string]$Name, [bool]$Passed, [string]$FailureMessage)
    if ($Passed) {
        Write-Host "[OK] $Name" -ForegroundColor Green
    }
    else {
        $script:ErrorsFound.Add($FailureMessage)
        Write-Host "[ERROR] $Name" -ForegroundColor Red
    }
}

function Wait-ForPortState {
    param([int]$Port, [bool]$ExpectedListening, [int]$TimeoutSeconds = 60)
    $Deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    do {
        $Listeners = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue)
        if (($Listeners.Count -gt 0) -eq $ExpectedListening) { return $true }
        Start-Sleep -Seconds 1
    } while ((Get-Date) -lt $Deadline)
    return $false
}

function Test-ExpectedListenerProcess {
    param(
        [int]$Port,
        [string]$ExpectedExecutable,
        [string]$ExpectedCommandLinePattern = ''
    )

    $Connections = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue)
    $Owners = @($Connections | Select-Object -ExpandProperty OwningProcess -Unique)
    if ($Owners.Count -ne 1) { return $false }

    $ProcessInfo = Get-CimInstance Win32_Process -Filter "ProcessId = $($Owners[0])" -ErrorAction SilentlyContinue
    if (-not $ProcessInfo -or -not $ProcessInfo.ExecutablePath) { return $false }
    if ($ProcessInfo.ExecutablePath -ine [System.IO.Path]::GetFullPath($ExpectedExecutable)) { return $false }

    if ($ExpectedCommandLinePattern -and $ProcessInfo.CommandLine -notmatch $ExpectedCommandLinePattern) {
        return $false
    }

    return $true
}

Write-Host ''
Write-Host '=============================================='
Write-Host ' VERIFICACION DE INSTALACION GEOSOCIAL'
Write-Host '=============================================='
Write-Host 'No se muestran ni se imprimen contraseñas.'

$Marker = Join-Path $ApplicationRoot '.geosocial-package'
Assert-Check 'Marcador de aplicación' (Test-Path -LiteralPath $Marker -PathType Leaf) 'Falta el marcador de aplicación.'
Assert-Check 'Estado de instalación' (Test-Path -LiteralPath $StateFile -PathType Leaf) 'Falta el estado de instalación.'
Assert-Check 'Clúster PostgreSQL 17' (Test-Path -LiteralPath (Join-Path $PgData 'PG_VERSION') -PathType Leaf) 'Falta PG_VERSION.'
Assert-Check 'Configuración protegida' (Test-Path -LiteralPath $EnvFile -PathType Leaf) 'Falta .env.'
Assert-Check 'Respaldo de credenciales' (Test-Path -LiteralPath $CredentialFile -PathType Leaf) 'Falta el respaldo de credenciales.'
Assert-Check 'pg_ctl.exe' (Test-Path -LiteralPath $PgCtl -PathType Leaf) 'Falta pg_ctl.exe.'
Assert-Check 'psql.exe' (Test-Path -LiteralPath $Psql -PathType Leaf) 'Falta psql.exe.'

$InstallState = $null
if (Test-Path -LiteralPath $StateFile -PathType Leaf) {
    try {
        $InstallState = Get-Content -LiteralPath $StateFile -Raw | ConvertFrom-Json
        Assert-Check 'Estado DatabaseReady' ($InstallState.Product -eq 'GeoSocial' -and $InstallState.Stage -eq 'DatabaseReady') "La etapa actual no es DatabaseReady: $($InstallState.Stage)."
    }
    catch {
        Assert-Check 'JSON de estado válido' $false 'El archivo de estado está dañado o no se pudo leer.'
    }
}

foreach ($TaskName in @($StartTaskName, $StopTaskName)) {
    $Task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Assert-Check "Tarea programada $TaskName" ($null -ne $Task) "No existe la tarea $TaskName."
}

$TemporaryTasks = @(
    Get-ScheduledTask -ErrorAction SilentlyContinue |
        Where-Object { $_.TaskName -match '^GeoSocial-(DB-Host|InitDB|StopDB)-' }
)
Assert-Check 'No quedaron tareas temporales de inicialización' `
    ($TemporaryTasks.Count -eq 0) `
    "Quedaron tareas temporales registradas: $(($TemporaryTasks.TaskName) -join ', ')."

if ((Test-Path -LiteralPath $PgCtl -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $PgData 'PG_VERSION') -PathType Leaf)) {
    $ClusterVersion = (Get-Content -LiteralPath (Join-Path $PgData 'PG_VERSION') -Raw).Trim()
    Assert-Check 'Versión PostgreSQL esperada (17)' ($ClusterVersion -eq '17') "La versión del clúster es '$ClusterVersion', no 17."
    & $PgCtl -D $PgData status 2>&1 | Out-Null
    $PgStatus = $LASTEXITCODE
    Assert-Check 'PostgreSQL permanece detenido después de instalar' ($PgStatus -eq 3) "PostgreSQL no está confirmado como detenido (pg_ctl status: $PgStatus)."
}

if ($ProbarInicioYDetencion -and $ErrorsFound.Count -eq 0) {
    Write-Host ''
    Write-Host 'Esta prueba iniciará GeoSocial, verificará FastAPI/PostGIS y luego lo detendrá.' -ForegroundColor Yellow
    $InitialListeners = @(
        Get-NetTCPConnection -LocalPort 8000,54327 -State Listen -ErrorAction SilentlyContinue
    )
    if ($InitialListeners.Count -gt 0) {
        throw 'Los puertos 8000 o 54327 ya están ocupados. La prueba se cancela para no interferir con otros servicios.'
    }

    $Confirmation = Read-Host 'Escribe PROBAR INICIO Y DETENCION para continuar'
    if ($Confirmation -cne 'PROBAR INICIO Y DETENCION') {
        throw 'Prueba de inicio/detención cancelada; no se ejecutaron las tareas.'
    }

    $StartRequested = $false
    try {
        Start-ScheduledTask -TaskName $StartTaskName
        $StartRequested = $true
        $AppReady = Wait-ForPortState -Port 8000 -ExpectedListening $true -TimeoutSeconds 90
        $DbReady = Wait-ForPortState -Port 54327 -ExpectedListening $true -TimeoutSeconds 90
        $ExpectedPython = Join-Path $ApplicationRoot 'runtime\Python\python.exe'
        $ExpectedPostgres = Join-Path $ApplicationRoot 'runtime\postgresql\bin\postgres.exe'
        $ApiProcessReady = $AppReady -and (Test-ExpectedListenerProcess -Port 8000 -ExpectedExecutable $ExpectedPython -ExpectedCommandLinePattern '(?i)-m\s+uvicorn\s+app\.main:app')
        $DbProcessReady = $DbReady -and (Test-ExpectedListenerProcess -Port 54327 -ExpectedExecutable $ExpectedPostgres)
        Assert-Check 'FastAPI escucha en TCP 8000 desde el runtime de GeoSocial' $ApiProcessReady 'El puerto 8000 no pertenece al proceso FastAPI esperado de GeoSocial.'
        Assert-Check 'PostgreSQL escucha en TCP 54327 desde el runtime de GeoSocial' $DbProcessReady 'El puerto 54327 no pertenece al proceso PostgreSQL esperado de GeoSocial.'

        if ($ApiProcessReady) {
            try {
                $Response = Invoke-WebRequest -Uri 'http://127.0.0.1:8000/' -UseBasicParsing -TimeoutSec 5
                Assert-Check 'FastAPI responde HTTP 200' ($Response.StatusCode -eq 200) "FastAPI respondió HTTP $($Response.StatusCode)."
            }
            catch {
                Assert-Check 'FastAPI responde HTTP 200' $false "No se pudo consultar FastAPI: $($_.Exception.Message)"
            }
        }

        if ($DbProcessReady -and (Test-Path -LiteralPath $EnvFile)) {
            $Config = @{}
            foreach ($Line in Get-Content -LiteralPath $EnvFile) {
                if ($Line -match '^\s*([^#=]+)=(.*)$') {
                    $Config[$Matches[1].Trim()] = $Matches[2].Trim()
                }
            }
            if ($Config.DB_USER -and $Config.DB_PASSWORD -and $Config.DB_NAME) {
                $env:PGPASSWORD = $Config.DB_PASSWORD
                try {
                    $Postgis = & $Psql -X -h 127.0.0.1 -p 54327 -U $Config.DB_USER -d $Config.DB_NAME -w -tAc 'SELECT PostGIS_Full_Version();' 2>&1
                    $PsqlExit = $LASTEXITCODE
                    Assert-Check 'Consulta PostGIS con el usuario de aplicación' ($PsqlExit -eq 0 -and -not [string]::IsNullOrWhiteSpace(($Postgis -join ''))) 'La consulta PostGIS falló con las credenciales de aplicación.'
                }
                finally {
                    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
                }
            }
            else {
                Assert-Check 'Variables DB_USER/DB_PASSWORD/DB_NAME' $false 'Faltan variables requeridas en .env; no se imprimió su contenido.'
            }
        }

    }
    finally {
        $AnyGeoSocialListener = @(Get-NetTCPConnection -LocalPort 8000,54327 -State Listen -ErrorAction SilentlyContinue)
        if ($StartRequested -or $AnyGeoSocialListener.Count -gt 0) {
            Start-ScheduledTask -TaskName $StopTaskName
            $AppStopped = Wait-ForPortState -Port 8000 -ExpectedListening $false -TimeoutSeconds 60
            $DbStopped = Wait-ForPortState -Port 54327 -ExpectedListening $false -TimeoutSeconds 60
            Assert-Check 'FastAPI quedó detenido' $AppStopped 'FastAPI continúa escuchando después de la tarea de detención.'
            Assert-Check 'PostgreSQL quedó detenido' $DbStopped 'PostgreSQL continúa escuchando después de la tarea de detención.'
        }
    }
}

Write-Host ''
if ($ErrorsFound.Count -gt 0) {
    Write-Host "Resultado: FALLÓ ($($ErrorsFound.Count) problema(s))." -ForegroundColor Red
    foreach ($Message in $ErrorsFound) { Write-Host " - $Message" }
    exit 1
}
Write-Host 'Resultado: CORRECTO.' -ForegroundColor Green
exit 0
