param(
    [string]$DestinationRoot = (Join-Path $env:PROGRAMDATA "GeoSocial"),

    [ValidateRange(1024, 65535)]
    [int]$Port = 54327
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path
$PgBin = Join-Path $Root "runtime\postgresql\bin"
$PgLib = Join-Path $Root "runtime\postgresql\lib"
$PgShare = Join-Path $Root "runtime\postgresql\share\extension"
$PgRoot = Join-Path $DestinationRoot "postgresql"
$PgData = Join-Path $PgRoot "data"
$SecurityDir = Join-Path $DestinationRoot "seguridad"
$LogsDir = Join-Path $DestinationRoot "logs"
$WorkRoot = Join-Path $LogsDir "instalacion-db"
$PgLog = Join-Path $LogsDir "postgresql.log"
$CredentialFile = Join-Path $SecurityDir "Credenciales-iniciales.txt"
$EnvFile = Join-Path $DestinationRoot ".env"

$InitDb = Join-Path $PgBin "initdb.exe"
$PgCtl = Join-Path $PgBin "pg_ctl.exe"
$Psql = Join-Path $PgBin "psql.exe"
$Createdb = Join-Path $PgBin "createdb.exe"
$Python = Join-Path $Root "runtime\Python\python.exe"
$SqlFile = Join-Path $Root "Database\GeosocialDB.sql"
$AdminScript = Join-Path $Root "scripts\crear_admin.py"
$GeneratorScript = Join-Path $PSScriptRoot "generar-credenciales.ps1"
$SaveCredentialsScript = Join-Path $PSScriptRoot "guardar-credenciales.ps1"
$CreateConfigScript = Join-Path $PSScriptRoot "crear-configuracion.ps1"

$PowerShellExe = Join-Path $env:WINDIR "System32\WindowsPowerShell\v1.0\powershell.exe"
$LocalService = "NT AUTHORITY\LOCAL SERVICE"
$TaskSuffix = [guid]::NewGuid().ToString("N")

$WorkDir = Join-Path $WorkRoot "ejecucion-$TaskSuffix"

$ServerTaskName = "GeoSocial-DB-Host-$TaskSuffix"
$ServerTaskRegistered = $false
$ServerStarted = $false
$DatabaseSetupCompleted = $false
$PostgresStopped = $false
$InstallationSucceeded = $false
$Credentials = $null
$PasswordFile = $null
$InitTaskName = $null

function Assert-Administrator {
    $Identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $Principal = [System.Security.Principal.WindowsPrincipal]::new($Identity)
    $AdminRole = [System.Security.Principal.WindowsBuiltInRole]::Administrator

    if (-not $Principal.IsInRole($AdminRole)) {
        throw "Ejecuta este script desde PowerShell como administrador (elevado)."
    }
}

function Set-LocalServiceDirectoryAccess {
    param([Parameter(Mandatory = $true)][string]$Path)

    New-Item -ItemType Directory -Path $Path -Force | Out-Null

    $Icacls = Join-Path $env:WINDIR "System32\icacls.exe"
    & $Icacls $Path /grant "*S-1-5-19:(OI)(CI)F" /T /C | Out-Null

    if ($LASTEXITCODE -ne 0) {
        throw "No se pudieron asignar permisos a LOCAL SERVICE en: $Path"
    }
}

function New-LocalServiceTask {
    param(
        [Parameter(Mandatory = $true)][string]$TaskName,
        [Parameter(Mandatory = $true)][string]$WorkerPath
    )

    $Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$WorkerPath`""
    $Action = New-ScheduledTaskAction `
        -Execute $PowerShellExe `
        -Argument $Arguments `
        -WorkingDirectory $Root

    $Principal = New-ScheduledTaskPrincipal `
        -UserId $LocalService `
        -LogonType ServiceAccount `
        -RunLevel Limited

    $Settings = New-ScheduledTaskSettingsSet `
        -ExecutionTimeLimit (New-TimeSpan -Minutes 10) `
        -StartWhenAvailable `
        -AllowStartIfOnBatteries `
        -DontStopIfGoingOnBatteries

    Register-ScheduledTask `
        -TaskName $TaskName `
        -Action $Action `
        -Principal $Principal `
        -Settings $Settings `
        -Force | Out-Null
}

function Invoke-LocalServiceOneShot {
    param(
        [Parameter(Mandatory = $true)][string]$TaskName,
        [Parameter(Mandatory = $true)][string]$WorkerPath,
        [ValidateRange(15, 600)][int]$TimeoutSeconds = 180
    )

    New-LocalServiceTask -TaskName $TaskName -WorkerPath $WorkerPath

    try {
        $RunRequestedAt = Get-Date
        Start-ScheduledTask -TaskName $TaskName
        $Deadline = (Get-Date).AddSeconds($TimeoutSeconds)
        $TaskState = "Unknown"
        $TaskHasRun = $false

        do {
            Start-Sleep -Seconds 1
            $TaskState = (Get-ScheduledTask -TaskName $TaskName).State
            $TaskInfo = Get-ScheduledTaskInfo -TaskName $TaskName
            $TaskHasRun = ($TaskInfo.LastRunTime -ge $RunRequestedAt.AddSeconds(-2))
        } while ((-not $TaskHasRun -or $TaskState -eq "Running") -and (Get-Date) -lt $Deadline)

        if (-not $TaskHasRun -or $TaskState -eq "Running") {
            try {
                Stop-ScheduledTask -TaskName $TaskName -ErrorAction Stop
            }
            catch {
                Write-Warning "No se pudo solicitar la detención de la tarea ${TaskName}: $($_.Exception.Message)"
            }

            $StopDeadline = (Get-Date).AddSeconds(30)
            do {
                Start-Sleep -Seconds 1
                $CurrentTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
            } while ($CurrentTask -and $CurrentTask.State -eq "Running" -and (Get-Date) -lt $StopDeadline)

            if ($CurrentTask -and $CurrentTask.State -eq "Running") {
                throw "La tarea $TaskName excedió el tiempo y Windows no confirmó su detención. Se conservarán los archivos de trabajo."
            }

            throw "La tarea $TaskName excedió el tiempo esperado y se solicitó su detención."
        }

        $TaskInfo = Get-ScheduledTaskInfo -TaskName $TaskName
        if ($TaskInfo.LastTaskResult -ne 0) {
            throw "La tarea $TaskName terminó con código $($TaskInfo.LastTaskResult)."
        }
    }
    finally {
        $CurrentTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        if ($CurrentTask -and $CurrentTask.State -ne "Running") {
            Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
        }
    }
}

function Write-ProtectedFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )

    if (Test-Path -LiteralPath $Path) {
        throw "El archivo '$Path' ya existe. No se sobrescribirá."
    }

    New-Item -ItemType File -Path $Path -ErrorAction Stop | Out-Null

    try {
        $Icacls = Join-Path $env:WINDIR "System32\icacls.exe"

        & $Icacls $Path /inheritance:r | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "No se pudo restringir la herencia de permisos: $Path"
        }

        & $Icacls $Path /grant:r `
            "*S-1-5-18:F" `
            "*S-1-5-32-544:F" `
            "*S-1-5-19:F" | Out-Null

        if ($LASTEXITCODE -ne 0) {
            throw "No se pudieron establecer los permisos: $Path"
        }

        [System.IO.File]::WriteAllText(
            $Path,
            $Content,
            [System.Text.Encoding]::ASCII
        )
    }
    catch {
        Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        throw
    }
}

function Test-InitDbWorkerActive {
    if (-not $script:PasswordFile -or -not $script:InitTaskName) {
        return $false
    }

    $Task = Get-ScheduledTask -TaskName $script:InitTaskName -ErrorAction SilentlyContinue
    if ($Task -and $Task.State -eq "Running") {
        return $true
    }

    try {
        $Processes = @(Get-CimInstance -ClassName Win32_Process -Filter "Name = 'initdb.exe'" -ErrorAction Stop)
        foreach ($Process in $Processes) {
            if (
                $Process.ExecutablePath -and
                $Process.ExecutablePath -ieq $script:InitDb -and
                $Process.CommandLine -and
                $Process.CommandLine.IndexOf($script:PasswordFile, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
            ) {
                return $true
            }
        }
    }
    catch {
        # If the process state cannot be verified, preserve the password file.
        return $true
    }

    return $false
}

function Remove-InitPasswordFileIfSafe {
    if ($script:PasswordFile -and (Test-Path -LiteralPath $script:PasswordFile)) {
        if (Test-InitDbWorkerActive) {
            Write-Warning "Se conserva el archivo temporal protegido porque initdb o su tarea todavía podrían estar activos: $script:PasswordFile"
            return
        }

        Remove-Item -LiteralPath $script:PasswordFile -Force -ErrorAction Stop
    }
}

try {
Write-Host ""
Write-Host "============================================"
Write-Host " INICIALIZACION DE BASE DE DATOS GEOSOCIAL"
Write-Host "============================================"
Write-Host ""

Assert-Administrator

$RequiredFiles = @(
    $InitDb,
    $PgCtl,
    $Psql,
    $Createdb,
    (Join-Path $PgBin "postgres.exe"),
    (Join-Path $PgLib "postgis-3.dll"),
    (Join-Path $PgLib "postgis_topology-3.dll"),
    (Join-Path $PgShare "fuzzystrmatch.control"),
    (Join-Path $PgShare "postgis.control"),
    (Join-Path $PgShare "postgis_tiger_geocoder.control"),
    (Join-Path $PgShare "postgis_topology.control"),
    $Python,
    $SqlFile,
    $AdminScript,
    $GeneratorScript,
    $SaveCredentialsScript,
    $CreateConfigScript
)

Write-Host "=== 1. VALIDANDO ARCHIVOS ==="
foreach ($File in $RequiredFiles) {
    if (-not (Test-Path -LiteralPath $File -PathType Leaf)) {
        throw "Falta un archivo requerido: $File"
    }
}
Write-Host "Archivos de PostgreSQL, PostGIS, Python y GeoSocial: correctos."

Write-Host ""
Write-Host "=== 2. VALIDANDO DESTINO ==="
Write-Host "Destino: $DestinationRoot"
Write-Host "Puerto PostgreSQL: $Port"

$PortListeners = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue)
if ($PortListeners.Count -gt 0) {
    throw "INSTALACION CANCELADA: el puerto TCP $Port ya está en uso. No se modificó ningún clúster."
}

if (Test-Path -LiteralPath $PgData) {
    $ExistingItems = @(Get-ChildItem -LiteralPath $PgData -Force)
    if ($ExistingItems.Count -gt 0) {
        throw "INSTALACION CANCELADA: $PgData ya contiene archivos. No se modificó."
    }
}

if (Test-Path -LiteralPath $CredentialFile) {
    throw "INSTALACION CANCELADA: ya existe Credenciales-iniciales.txt. No se sobrescribirá."
}

if (Test-Path -LiteralPath $EnvFile) {
    throw "INSTALACION CANCELADA: ya existe .env. No se sobrescribirá."
}

New-Item -ItemType Directory -Path $DestinationRoot -Force | Out-Null
New-Item -ItemType Directory -Path $SecurityDir -Force | Out-Null
New-Item -ItemType Directory -Path $LogsDir -Force | Out-Null
New-Item -ItemType Directory -Path $PgRoot -Force | Out-Null
New-Item -ItemType Directory -Path $WorkRoot -Force | Out-Null
New-Item -ItemType Directory -Path $WorkDir -ErrorAction Stop | Out-Null

Set-LocalServiceDirectoryAccess -Path $PgRoot
Set-LocalServiceDirectoryAccess -Path $LogsDir
Set-LocalServiceDirectoryAccess -Path $WorkDir

$env:PATH = "$PgBin;$PgLib;$env:PATH"

Write-Host ""
Write-Host "=== 3. GENERANDO CREDENCIALES ==="

. $GeneratorScript
$Credentials = New-GeoSocialCredentials

& $SaveCredentialsScript `
    -Credentials $Credentials `
    -DestinationRoot $DestinationRoot

& $CreateConfigScript `
    -Credentials $Credentials `
    -DestinationRoot $DestinationRoot

if ($Port -ne 54327) {
    $EnvContent = [System.IO.File]::ReadAllText($EnvFile)
    $EnvContent = $EnvContent.Replace("DB_PORT=54327", "DB_PORT=$Port")
    $EnvContent = $EnvContent.Replace("@127.0.0.1:54327/", "@127.0.0.1:$Port/")
    [System.IO.File]::WriteAllText(
        $EnvFile,
        $EnvContent,
        [System.Text.UTF8Encoding]::new($false)
    )
}

Write-Host ""
Write-Host "=== 4. INICIALIZANDO POSTGRESQL COMO LOCAL SERVICE ==="

$PasswordFile = Join-Path $WorkDir "postgres-init-password.tmp"
$InitWorker = Join-Path $WorkDir "initdb-localservice.ps1"
$InitWorkerLog = Join-Path $WorkDir "initdb-localservice.log"
$InitTaskName = "GeoSocial-InitDB-$TaskSuffix"
$script:InitTaskName = $InitTaskName

Write-ProtectedFile `
    -Path $PasswordFile `
    -Content ($Credentials.PostgresPassword + "`r`n")

$InitWorkerContent = @"
`$ErrorActionPreference = 'Stop'
`$env:TEMP = '$WorkDir'
`$env:TMP = '$WorkDir'
`$env:PATH = '$PgBin;$PgLib;' + `$env:PATH
# cmd.exe redirige la salida directamente al archivo. El worker espera solo a cmd.exe,
# no a procesos descendientes que puedan heredar los identificadores de salida.
`$Command = '""' + '$InitDb' + '" -D "' + '$PgData' + '" -U postgres --pwfile="' + '$PasswordFile' + '" --auth-local=scram-sha-256 --auth-host=scram-sha-256 --encoding=UTF8 --locale=C < nul >> "' + '$InitWorkerLog' + '" 2>&1"'
`$Process = Start-Process -FilePath `$env:ComSpec -ArgumentList @('/d', '/s', '/c', `$Command) -PassThru -WindowStyle Hidden
`$Process.WaitForExit()
exit `$Process.ExitCode
"@

Write-ProtectedFile -Path $InitWorker -Content $InitWorkerContent

try {
    Invoke-LocalServiceOneShot `
        -TaskName $InitTaskName `
        -WorkerPath $InitWorker `
        -TimeoutSeconds 240
}
catch {
    if (Test-Path $InitWorkerLog) {
        Write-Host ""
        Write-Host "Registro de initdb:"
        Get-Content $InitWorkerLog -Tail 40 | Write-Host
    }
    throw
}
finally {
    Remove-InitPasswordFileIfSafe
}

if (-not (Test-Path (Join-Path $PgData "PG_VERSION"))) {
    throw "initdb terminó sin crear PG_VERSION. Revisa $InitWorkerLog"
}

$ClusterVersion = (Get-Content (Join-Path $PgData "PG_VERSION") -Raw).Trim()
if ($ClusterVersion -ne "17") {
    throw "Versión de clúster inesperada: $ClusterVersion. Se esperaba PostgreSQL 17."
}
Write-Host "Clúster PostgreSQL 17 inicializado correctamente."

Write-Host ""
Write-Host "=== 5. ARRANCANDO POSTGRESQL COMO LOCAL SERVICE ==="

$ServerWorker = Join-Path $WorkDir "iniciar-postgresql-localservice.ps1"
$ServerWorkerLog = Join-Path $WorkDir "iniciar-postgresql-localservice.log"

$ServerWorkerContent = @"
`$ErrorActionPreference = 'Stop'
`$env:TEMP = '$WorkDir'
`$env:TMP = '$WorkDir'
`$env:PATH = '$PgBin;$PgLib;' + `$env:PATH
# pg_ctl inicia postgres.exe como proceso separado. Esperamos únicamente a cmd.exe/pg_ctl;
# no usamos una tubería PowerShell que pueda quedar abierta por el proceso servidor.
`$Command = '""' + '$PgCtl' + '" -D "' + '$PgData' + '" -l "' + '$PgLog' + '" -o "-p $Port -h 127.0.0.1" -w start < nul >> "' + '$ServerWorkerLog' + '" 2>&1"'
`$Process = Start-Process -FilePath `$env:ComSpec -ArgumentList @('/d', '/s', '/c', `$Command) -PassThru -WindowStyle Hidden
`$Process.WaitForExit()
exit `$Process.ExitCode
"@

Write-ProtectedFile -Path $ServerWorker -Content $ServerWorkerContent
New-LocalServiceTask -TaskName $ServerTaskName -WorkerPath $ServerWorker
$ServerTaskRegistered = $true
Start-ScheduledTask -TaskName $ServerTaskName

$env:PGPASSWORD = $Credentials.PostgresPassword
$ServerReady = $false
$PreviousErrorActionPreference = $ErrorActionPreference

try {
    # Los errores transitorios de psql no deben interrumpir los reintentos.
    $ErrorActionPreference = "Continue"

    for ($Attempt = 0; $Attempt -lt 90; $Attempt++) {
        & $Psql -X -h 127.0.0.1 -p $Port -U postgres -d postgres -w -tAc "SELECT 1;" 2>$null | Out-Null
        $PsqlExitCode = $LASTEXITCODE

        if ($PsqlExitCode -eq 0) {
            $ServerReady = $true
            break
        }

        Start-Sleep -Seconds 1
    }
}
finally {
    $ErrorActionPreference = $PreviousErrorActionPreference
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
}

if (-not $ServerReady) {
    if (Test-Path $ServerWorkerLog) {
        Write-Host ""
        Write-Host "Registro de la tarea de arranque:"
        Get-Content $ServerWorkerLog -Tail 40 | Write-Host
    }
    if (Test-Path $PgLog) {
        Write-Host ""
        Write-Host "Registro de PostgreSQL:"
        Get-Content $PgLog -Tail 40 | Write-Host
    }
    throw "PostgreSQL no aceptó conexiones en 127.0.0.1:$Port."
}

$ServerStarted = $true
Write-Host "PostgreSQL está listo en 127.0.0.1:$Port."

Write-Host ""
Write-Host "=== 6. CREANDO ROL DE APLICACION ==="
$env:PGPASSWORD = $Credentials.PostgresPassword

try {
    $RoleSql = "CREATE ROLE geosocial_app WITH LOGIN PASSWORD '$($Credentials.DatabasePassword)';"
    $RoleSql | & $Psql -X -h 127.0.0.1 -p $Port -U postgres -d postgres -w -v ON_ERROR_STOP=1
    if ($LASTEXITCODE -ne 0) {
        throw "No se pudo crear el rol geosocial_app."
    }

    Write-Host "Rol geosocial_app creado."

    Write-Host ""
    Write-Host "=== 7. CREANDO BASE DE DATOS (PROPIETARIO: GEOSOCIAL_APP) ==="
    & $Createdb -h 127.0.0.1 -p $Port -U postgres -w -O geosocial_app geosocial
    if ($LASTEXITCODE -ne 0) {
        throw "No se pudo crear la base de datos geosocial."
    }

    Write-Host "Base de datos geosocial creada."

    Write-Host ""
    Write-Host "=== 8. EJECUTANDO GEOSOCIALDB.SQL ==="
    & $Psql -X -h 127.0.0.1 -p $Port -U postgres -d geosocial -w -v ON_ERROR_STOP=1 -f $SqlFile
    if ($LASTEXITCODE -ne 0) {
        throw "Falló la ejecución de Database\GeosocialDB.sql."
    }

    Write-Host "GeosocialDB.sql ejecutado correctamente."
}
finally {
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "=== 9. VERIFICANDO ACCESO DE GEOSOCIAL_APP ==="
$env:PGPASSWORD = $Credentials.DatabasePassword

try {
    $TableCount = (& $Psql -X -h 127.0.0.1 -p $Port -U geosocial_app -d geosocial -w -tAc "SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE';").Trim()
    if ($LASTEXITCODE -ne 0 -or [int]$TableCount -lt 1) {
        throw "geosocial_app no pudo consultar las tablas de la base de datos."
    }

    $PostgisVersion = & $Psql -X -h 127.0.0.1 -p $Port -U geosocial_app -d geosocial -w -tAc "SELECT PostGIS_Full_Version();"
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($PostgisVersion -join ""))) {
        throw "No se pudo verificar PostGIS desde geosocial_app."
    }

    Write-Host "Tablas públicas visibles: $TableCount"
    Write-Host "PostGIS responde correctamente desde geosocial_app."
}
finally {
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "=== 10. CREANDO ADMINISTRADOR INICIAL ==="

$env:GEOSOCIAL_ENV_FILE = $EnvFile
$env:DATABASE_URL = "postgresql://geosocial_app:$($Credentials.DatabasePassword)@127.0.0.1:$Port/geosocial"
$env:GEOSOCIAL_ADMIN_INITIAL_PASSWORD = $Credentials.AdminPassword

try {
    Push-Location $Root
    try {
        & $Python $AdminScript
        if ($LASTEXITCODE -ne 0) {
            throw "Falló la creación del administrador inicial."
        }
    }
    finally {
        Pop-Location
    }
}
finally {
    Remove-Item Env:GEOSOCIAL_ENV_FILE -ErrorAction SilentlyContinue
    Remove-Item Env:DATABASE_URL -ErrorAction SilentlyContinue
    Remove-Item Env:GEOSOCIAL_ADMIN_INITIAL_PASSWORD -ErrorAction SilentlyContinue
}

$env:PGPASSWORD = $Credentials.PostgresPassword
try {
    $AdminCount = (& $Psql -X -h 127.0.0.1 -p $Port -U postgres -d geosocial -w -tAc "SELECT count(*) FROM public.usuario WHERE lower(nombre) = 'geosocial' AND debe_cambiar_password IS TRUE;").Trim()
    if ($LASTEXITCODE -ne 0 -or [int]$AdminCount -ne 1) {
        throw "No se pudo verificar el administrador inicial Geosocial."
    }
}
finally {
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
}

$DatabaseSetupCompleted = $true

}

finally {
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    Remove-Item Env:GEOSOCIAL_ENV_FILE -ErrorAction SilentlyContinue
    Remove-Item Env:DATABASE_URL -ErrorAction SilentlyContinue
    Remove-Item Env:GEOSOCIAL_ADMIN_INITIAL_PASSWORD -ErrorAction SilentlyContinue

    Remove-InitPasswordFileIfSafe

    if ($ServerTaskRegistered) {
        $StopWorker = Join-Path $WorkDir "detener-postgresql-localservice.ps1"
        $StopWorkerLog = Join-Path $WorkDir "detener-postgresql-localservice.log"
        $StopTaskName = "GeoSocial-StopDB-$TaskSuffix"

        $StopWorkerContent = @"
`$ErrorActionPreference = 'Stop'
`$env:TEMP = '$WorkDir'
`$env:TMP = '$WorkDir'
`$env:PATH = '$PgBin;$PgLib;' + `$env:PATH
# La salida se redirige en cmd.exe; el worker espera solo al comando pg_ctl.
`$Command = '""' + '$PgCtl' + '" -D "' + '$PgData' + '" -m fast -w stop < nul >> "' + '$StopWorkerLog' + '" 2>&1"'
`$Process = Start-Process -FilePath `$env:ComSpec -ArgumentList @('/d', '/s', '/c', `$Command) -PassThru -WindowStyle Hidden
`$Process.WaitForExit()
exit `$Process.ExitCode
"@

        try {
            Write-ProtectedFile -Path $StopWorker -Content $StopWorkerContent

            $Deadline = (Get-Date).AddSeconds(30)

            do {
                $ServerTask = Get-ScheduledTask `
                    -TaskName $ServerTaskName `
                    -ErrorAction SilentlyContinue

                if (-not $ServerTask) {
                    throw "No se encuentra la tarea temporal de arranque."
                }

                if ($ServerTask.State -ne "Running") {
                    break
                }

                Start-Sleep -Seconds 1
            } while ((Get-Date) -lt $Deadline)

            if ($ServerTask.State -eq "Running") {
                throw "La tarea de arranque sigue ejecutándose."
            }

            $PgStatus = & $PgCtl -D $PgData status 2>&1
            $PgStatusCode = $LASTEXITCODE

            if ($PgStatusCode -eq 0) {
                Invoke-LocalServiceOneShot `
                    -TaskName $StopTaskName `
                    -WorkerPath $StopWorker `
                    -TimeoutSeconds 90
            }
            elseif ($PgStatusCode -ne 3) {
                throw "No se pudo determinar el estado de PostgreSQL: $PgStatus"
            }

            $Deadline = (Get-Date).AddSeconds(30)
            $PostgresStopped = $false

            do {
                $PgStatus = & $PgCtl -D $PgData status 2>&1
                $PgStatusCode = $LASTEXITCODE

                if ($PgStatusCode -eq 3) {
                    $PostgresStopped = $true
                    break
                }

                if ($PgStatusCode -ne 0) {
                    throw "No se pudo verificar el estado final de PostgreSQL: $PgStatus"
                }

                Start-Sleep -Seconds 1
            } while ((Get-Date) -lt $Deadline)

            if (-not $PostgresStopped) {
                throw "PostgreSQL continúa activo después de solicitar su detención."
            }

            Unregister-ScheduledTask `
                -TaskName $ServerTaskName `
                -Confirm:$false `
                -ErrorAction SilentlyContinue

            Write-Host "PostgreSQL quedó detenido y la tarea temporal fue retirada."
        }
        catch {
            $PostgresStopped = $false

            Write-Warning "No se pudo confirmar la detención de PostgreSQL: $($_.Exception.Message)"
            Write-Warning "Se conserva la tarea temporal $ServerTaskName."
            Write-Warning "Revisa los registros en $WorkDir y $PgLog"
        }
    }
}

if ($DatabaseSetupCompleted -and $PostgresStopped) {
    $InstallationSucceeded = $true

    Write-Host ""
    Write-Host "============================================"
    Write-Host " BASE DE DATOS GEOSOCIAL INICIALIZADA"
    Write-Host "============================================"
    Write-Host "PostgreSQL: 17"
    Write-Host "Puerto: $Port"
    Write-Host "Base de datos: geosocial"
    Write-Host "Tablas públicas: $TableCount"
    Write-Host "Administrador inicial: Geosocial"
    Write-Host "Debe cambiar su contraseña al iniciar sesión."
    Write-Host "Credenciales guardadas en: $CredentialFile"
    Write-Host "Configuración guardada en: $EnvFile"
    Write-Host "PostgreSQL detenido correctamente."
}

if (-not $InstallationSucceeded) {
    throw "La inicialización de GeoSocial no terminó correctamente o no se pudo confirmar la detención de PostgreSQL. Conserva los registros y revisa el estado del destino antes de volver a ejecutar el script."
}