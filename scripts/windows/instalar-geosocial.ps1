#requires -RunAsAdministrator
[CmdletBinding()]
param(
    [switch]$SkipFirewallPrompt,
    [switch]$NonInteractive
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$SourceRoot = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path
$ProgramFilesRoot = if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }
$ApplicationRoot = Join-Path $ProgramFilesRoot "GeoSocial"
$DataRoot = Join-Path $env:PROGRAMDATA "GeoSocial"
$ScriptsRoot = Join-Path $ApplicationRoot "scripts\windows"
$PowerShellExe = Join-Path $env:WINDIR "System32\WindowsPowerShell\v1.0\powershell.exe"
$Robocopy = Join-Path $env:WINDIR "System32\robocopy.exe"
$Icacls = Join-Path $env:WINDIR "System32\icacls.exe"
$TaskKill = Join-Path $env:WINDIR "System32\schtasks.exe"

$StartTaskName = "GeoSocial-Iniciar"
$StopTaskName = "GeoSocial-Detener"
$StartScript = Join-Path $ScriptsRoot "iniciar-geosocial.ps1"
$OpenScript = Join-Path $ScriptsRoot "abrir-geosocial.ps1"
$StopScript = Join-Path $ScriptsRoot "detener-geosocial.ps1"
$DbInitializer = Join-Path $ScriptsRoot "inicializar-base-datos.ps1"
$FirewallRuleName = "GeoSocial-API-TCP-8000"
$InstallStateFile = Join-Path $DataRoot ".geosocial-install-state.json"
$ApplicationMarker = Join-Path $ApplicationRoot ".geosocial-package"
$FirewallMarker = Join-Path $ApplicationRoot ".geosocial-firewall-rule-created"

$TaskSddl = "D:P(A;;FA;;;SY)(A;;FA;;;BA)(A;;GRGX;;;BU)"
$CreatedTasks = [System.Collections.Generic.List[string]]::new()
$CreatedShortcuts = [System.Collections.Generic.List[string]]::new()
$CreatedFirewallRule = $false
$CreatedMenuDirectory = $false
$InstallCompleted = $false
$ApplicationCreatedThisRun = $false
$DatabaseInitializationStarted = $false
$DatabaseReady = $false

function Assert-Administrator {
    $Identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $Principal = [System.Security.Principal.WindowsPrincipal]::new($Identity)
    if (-not $Principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw "Ejecuta el instalador desde PowerShell como administrador."
    }
}

function Assert-RequiredSourceFiles {
    $Required = @(
        (Join-Path $SourceRoot "runtime\Python\python.exe"),
        (Join-Path $SourceRoot "runtime\postgresql\bin\initdb.exe"),
        (Join-Path $SourceRoot "runtime\postgresql\bin\pg_ctl.exe"),
        (Join-Path $SourceRoot "runtime\postgresql\bin\psql.exe"),
        (Join-Path $SourceRoot "Database\GeosocialDB.sql"),
        (Join-Path $SourceRoot "scripts\crear_admin.py"),
        (Join-Path $SourceRoot "scripts\windows\iniciar-geosocial.ps1"),
        (Join-Path $SourceRoot "scripts\windows\abrir-geosocial.ps1"),
        (Join-Path $SourceRoot "scripts\windows\detener-geosocial.ps1"),
        (Join-Path $SourceRoot "scripts\windows\inicializar-base-datos.ps1"),
        (Join-Path $SourceRoot "scripts\windows\generar-credenciales.ps1"),
        (Join-Path $SourceRoot "scripts\windows\guardar-credenciales.ps1"),
        (Join-Path $SourceRoot "scripts\windows\geosocial-bandeja.ps1"),
        (Join-Path $SourceRoot "scripts\windows\crear-configuracion.ps1")
    )

    foreach ($Path in $Required) {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            throw "Falta un archivo requerido en el paquete: $Path"
        }
    }
}

function Test-DirectoryHasItems {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return $false }
    return (@(Get-ChildItem -LiteralPath $Path -Force -ErrorAction Stop).Count -gt 0)
}

function Read-InstallState {
    if (-not (Test-Path -LiteralPath $InstallStateFile -PathType Leaf)) { return $null }
    try {
        return (Get-Content -LiteralPath $InstallStateFile -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop)
    }
    catch {
        throw "El marcador de instalación existe, pero está dañado: $InstallStateFile. No se modificaron los datos."
    }
}

function Write-InstallState {
    param([Parameter(Mandatory = $true)][string]$Stage)
    $State = [ordered]@{
        Product = "GeoSocial"
        SchemaVersion = 1
        Stage = $Stage
        UpdatedAt = (Get-Date).ToString("o")
        ApplicationRoot = $ApplicationRoot
        DataRoot = $DataRoot
        PostgreSqlPort = 54327
    }
    $Json = $State | ConvertTo-Json -Depth 4
    [System.IO.File]::WriteAllText($InstallStateFile, $Json, [System.Text.UTF8Encoding]::new($false))
}

function Assert-SafeDestinations {
    $AppHasItems = Test-DirectoryHasItems -Path $ApplicationRoot
    if ($AppHasItems -and -not (Test-Path -LiteralPath $ApplicationMarker -PathType Leaf)) {
        throw "La carpeta de aplicación ya existe y no contiene el marcador de GeoSocial: $ApplicationRoot. No se sobrescribió."
    }

    $DataHasItems = Test-DirectoryHasItems -Path $DataRoot
    if ($DataHasItems) {
        $State = Read-InstallState
        if (-not $State -or $State.Product -ne "GeoSocial" -or $State.SchemaVersion -ne 1) {
            throw "La carpeta de datos ya contiene archivos, pero no tiene un estado de instalación reconocido: $DataRoot. No se modificó nada. Revisa el contenido antes de intentar recuperar."
        }
        if ($State.Stage -ne "DatabaseReady") {
            throw "La instalación anterior quedó en la etapa '$($State.Stage)'. Se conservaron los datos y las credenciales. No es seguro repetir automáticamente la inicialización. Revisa los registros en '$DataRoot\logs\instalacion-db' y recupera el clúster antes de volver a ejecutar."
        }
        foreach ($Required in @(
            (Join-Path $DataRoot "postgresql\data\PG_VERSION"),
            (Join-Path $DataRoot ".env"),
            (Join-Path $DataRoot "seguridad\Credenciales-iniciales.txt")
        )) {
            if (-not (Test-Path -LiteralPath $Required -PathType Leaf)) {
                throw "El estado indica que la base de datos está lista, pero falta un archivo esencial: $Required. No se modificaron los datos."
            }
        }
        $script:DatabaseReady = $true
        Write-Host "Se detectó una instalación de base de datos completada. Se conservarán credenciales y clúster; se reanudarán las etapas restantes."
    }
}


function New-GeoSocialTask {
    param(
        [Parameter(Mandatory = $true)][string]$TaskName,
        [Parameter(Mandatory = $true)][string]$ScriptPath,
        [Parameter(Mandatory = $true)][string]$Account
    )

    $Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$ScriptPath`""

    $Action = New-ScheduledTaskAction `
        -Execute $PowerShellExe `
        -Argument $Arguments `
        -WorkingDirectory $ApplicationRoot

    $Principal = New-ScheduledTaskPrincipal `
        -UserId $Account `
        -LogonType ServiceAccount `
        -RunLevel Limited

    $Settings = New-ScheduledTaskSettingsSet `
        -StartWhenAvailable `
        -AllowStartIfOnBatteries `
        -DontStopIfGoingOnBatteries `
        -ExecutionTimeLimit ([TimeSpan]::Zero)

    # Registrar la tarea usando los parámetros admitidos.
    Register-ScheduledTask `
        -TaskName $TaskName `
        -Action $Action `
        -Principal $Principal `
        -Settings $Settings `
        -Force | Out-Null

    # Registrar inmediatamente la tarea para que el bloque
    # de recuperación pueda retirarla si falla la ACL.
    $CreatedTasks.Add($TaskName)

    # Aplicar el descriptor de seguridad mediante Task Scheduler COM.
    $Scheduler = New-Object -ComObject "Schedule.Service"
    $Scheduler.Connect()

    $Folder = $Scheduler.GetFolder("\")
    $RegisteredTask = $Folder.GetTask($TaskName)

    if (-not $RegisteredTask) {
        throw "No se pudo recuperar la tarea registrada: $TaskName"
    }

    $RegisteredTask.SetSecurityDescriptor($TaskSddl, 0)
}

function New-GeoSocialShortcut {
    param(
        [Parameter(Mandatory = $true)][string]$ShortcutPath,
        [Parameter(Mandatory = $true)][string]$TaskName,
        [Parameter(Mandatory = $true)][string]$Description
    )

    if (Test-Path -LiteralPath $ShortcutPath -PathType Leaf) {
        # Permite recuperar accesos directos residuales de instalaciones anteriores,
        # pero nunca reemplaza un acceso directo que no pertenezca a GeoSocial.
        $ExistingShell = New-Object -ComObject WScript.Shell
        $ExistingShortcut = $ExistingShell.CreateShortcut($ShortcutPath)
        if ($TaskName -eq $StartTaskName) {
            $IsManagedExistingShortcut = (
                $ExistingShortcut.TargetPath -ieq $PowerShellExe -and
                $ExistingShortcut.Arguments.IndexOf($OpenScript, [StringComparison]::OrdinalIgnoreCase) -ge 0
            )
        }
        else {
            $IsManagedExistingShortcut = (
                $ExistingShortcut.TargetPath -ieq $TaskKill -and
                $ExistingShortcut.Arguments -like "*/TN *\$TaskName*"
            )
        }

        if ($IsManagedExistingShortcut) {
            Remove-Item -LiteralPath $ShortcutPath -Force -ErrorAction Stop
            Write-Host "Se retiró un acceso directo residual de GeoSocial: $ShortcutPath"
        }
        else {
            throw "Ya existe un acceso directo ajeno a GeoSocial en '$ShortcutPath'. No se modificará."
        }
    }

    $Shell = New-Object -ComObject WScript.Shell
    $Shortcut = $Shell.CreateShortcut($ShortcutPath)
    if ($TaskName -eq $StartTaskName) {
        $Shortcut.TargetPath = $PowerShellExe
        $Shortcut.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$OpenScript`""
    }
    else {
        $Shortcut.TargetPath = $TaskKill
        $Shortcut.Arguments = "/Run /TN `"\$TaskName`""
    }
    $Shortcut.WorkingDirectory = $ApplicationRoot
    $Shortcut.Description = $Description
    $Shortcut.IconLocation = "$env:SystemRoot\System32\shell32.dll, 44"
    $Shortcut.Save()
    $CreatedShortcuts.Add($ShortcutPath)
}

try {
    Assert-Administrator
    Assert-RequiredSourceFiles

    Write-Host ""
    Write-Host "=============================================="
    Write-Host "       INSTALADOR AUTONOMO DE GEOSOCIAL"
    Write-Host "=============================================="
    Write-Host "Origen:       $SourceRoot"
    Write-Host "Aplicacion:   $ApplicationRoot"
    Write-Host "Datos:        $DataRoot"
    Write-Host "PostgreSQL:   127.0.0.1:54327"
    Write-Host "FastAPI:      0.0.0.0:8000"
    Write-Host ""

    Assert-SafeDestinations

    foreach ($TaskName in @($StartTaskName, $StopTaskName)) {
        if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
            throw "Ya existe una tarea programada llamada '$TaskName'. No se sobrescribió; revisa si pertenece a una instalación anterior de GeoSocial."
        }
    }

    if (-not $NonInteractive) {
        $Confirmation = Read-Host "¿Confirmas instalar GeoSocial en estas rutas? (S/N)"
        if ($Confirmation -notmatch '^(S|SI|Y|YES)$') {
            throw "Instalación cancelada por el usuario. No se realizaron cambios."
        }
    }
    else {
        Write-Host "Confirmación gestionada por el asistente de instalación de GeoSocial."
    }

    Write-Host ""
    Write-Host "=== 1. COPIANDO APLICACION ==="

    if (-not (Test-Path -LiteralPath $ApplicationRoot -PathType Container)) {
        New-Item -ItemType Directory -Path $ApplicationRoot -Force | Out-Null
        $ApplicationCreatedThisRun = $true
    }

    & $Robocopy $SourceRoot $ApplicationRoot /E /COPY:DAT /DCOPY:DAT /R:2 /W:2 `
        /XD ".git" ".venv" "__pycache__" ".pytest_cache" ".mypy_cache" `
        /XF ".env" "*.pyc" "*.pyo" | Out-Host

    $CopyExitCode = $LASTEXITCODE
    if ($CopyExitCode -ge 8) {
        throw "Robocopy no pudo copiar el proyecto. Código: $CopyExitCode"
    }

    foreach ($Required in @($StartScript, $OpenScript, $StopScript, $DbInitializer)) {
        if (-not (Test-Path -LiteralPath $Required -PathType Leaf)) {
            throw "No se encontró el archivo copiado: $Required"
        }
    }
    [System.IO.File]::WriteAllText($ApplicationMarker, "GeoSocial package managed by installer`r`n", [System.Text.UTF8Encoding]::new($false))

    Write-Host ""
    Write-Host "=== 2. PREPARANDO PERMISOS DE LA APLICACION ==="

    & $Icacls $ApplicationRoot /inheritance:e /grant "*S-1-5-18:(OI)(CI)F" "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-32-545:(OI)(CI)RX" /T /C | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw "No se pudieron establecer los permisos de la carpeta de aplicación."
    }

    Write-Host ""
    Write-Host "=== 3. INICIALIZANDO DATOS Y BASE DE DATOS ==="
    if (-not $DatabaseReady) {
        Write-Host "Este paso puede tardar varios minutos."
        New-Item -ItemType Directory -Path $DataRoot -Force | Out-Null
        Write-InstallState -Stage "InitializingDatabase"
        $DatabaseInitializationStarted = $true
        & $DbInitializer -DestinationRoot $DataRoot -Port 54327
        $DatabaseInitializationStarted = $false
        Write-InstallState -Stage "DatabaseReady"
        $DatabaseReady = $true
    }
    else {
        Write-Host "Se omite la inicialización para proteger la base de datos y las credenciales existentes."
    }

    $PgVersionFile = Join-Path $DataRoot "postgresql\data\PG_VERSION"
    $EnvFile = Join-Path $DataRoot ".env"
    $CredentialFile = Join-Path $DataRoot "seguridad\Credenciales-iniciales.txt"

    foreach ($Path in @($PgVersionFile, $EnvFile, $CredentialFile)) {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            throw "La inicialización no dejó un archivo requerido: $Path"
        }
    }

    Write-Host ""
    Write-Host "=== 4. ASIGNANDO PERMISOS DE DATOS ==="
    
    & $Icacls $DataRoot /grant "*S-1-5-19:(OI)(CI)M" | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw "No se pudieron asignar permisos de datos a LOCAL SERVICE."
    }

    Write-Host ""
    Write-Host "=== 5. REGISTRANDO TAREAS PROGRAMADAS ==="

    New-GeoSocialTask `
        -TaskName $StartTaskName `
        -ScriptPath $StartScript `
        -Account "NT AUTHORITY\LOCAL SERVICE"

    New-GeoSocialTask `
        -TaskName $StopTaskName `
        -ScriptPath $StopScript `
        -Account "NT AUTHORITY\SYSTEM"

    foreach ($TaskName in @($StartTaskName, $StopTaskName)) {
        $Task = Get-ScheduledTask -TaskName $TaskName -ErrorAction Stop
        if (-not $Task) {
            throw "No se pudo verificar la tarea programada: $TaskName"
        }
    }

    Write-Host ""
    Write-Host "=== 6. CREANDO ACCESOS DIRECTOS ==="

    $CommonPrograms = [Environment]::GetFolderPath("CommonPrograms")
    $CommonDesktop = [Environment]::GetFolderPath("CommonDesktopDirectory")
    $CommonStartup = [Environment]::GetFolderPath("CommonStartup")
    $GeoSocialMenu = Join-Path $CommonPrograms "GeoSocial"

    if (-not (Test-Path -LiteralPath $GeoSocialMenu -PathType Container)) {
        New-Item -ItemType Directory -Path $GeoSocialMenu -Force | Out-Null
        $CreatedMenuDirectory = $true
    }

    New-GeoSocialShortcut `
        -ShortcutPath (Join-Path $GeoSocialMenu "Iniciar GeoSocial.lnk") `
        -TaskName $StartTaskName `
        -Description "Inicia PostgreSQL y GeoSocial."

    New-GeoSocialShortcut `
        -ShortcutPath (Join-Path $GeoSocialMenu "Detener GeoSocial.lnk") `
        -TaskName $StopTaskName `
        -Description "Detiene GeoSocial y PostgreSQL de forma controlada."

    New-GeoSocialShortcut `
        -ShortcutPath (Join-Path $CommonDesktop "Iniciar GeoSocial.lnk") `
        -TaskName $StartTaskName `
        -Description "Inicia PostgreSQL y GeoSocial."

    New-GeoSocialShortcut `
        -ShortcutPath (Join-Path $CommonDesktop "Detener GeoSocial.lnk") `
        -TaskName $StopTaskName `
        -Description "Detiene GeoSocial y PostgreSQL de forma controlada."

    $TrayShortcutPath = Join-Path $CommonStartup "GeoSocial Bandeja.lnk"
    $TrayScript = Join-Path $ScriptsRoot "geosocial-bandeja.ps1"
    if (Test-Path -LiteralPath $TrayShortcutPath -PathType Leaf) {
        $ExistingTrayShell = New-Object -ComObject WScript.Shell
        $ExistingTrayShortcut = $ExistingTrayShell.CreateShortcut($TrayShortcutPath)
        $IsManagedTrayShortcut = (
            $ExistingTrayShortcut.TargetPath -ieq $PowerShellExe -and
            $ExistingTrayShortcut.Arguments.IndexOf($TrayScript, [StringComparison]::OrdinalIgnoreCase) -ge 0
        )
        if ($IsManagedTrayShortcut) {
            Remove-Item -LiteralPath $TrayShortcutPath -Force -ErrorAction Stop
            Write-Host "Se retiró un acceso directo residual de GeoSocial: $TrayShortcutPath"
        }
        else {
            throw "Ya existe un acceso directo de bandeja ajeno a GeoSocial en '$TrayShortcutPath'. No se modificará."
        }
    }
    $TrayShell = New-Object -ComObject WScript.Shell
    $TrayShortcut = $TrayShell.CreateShortcut($TrayShortcutPath)
    $TrayShortcut.TargetPath = $PowerShellExe
    $TrayShortcut.Arguments = "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$TrayScript`""
    $TrayShortcut.WorkingDirectory = $ApplicationRoot
    $TrayShortcut.Description = "Control de GeoSocial desde la bandeja del sistema."
    $TrayShortcut.IconLocation = "$env:SystemRoot\System32\shell32.dll, 44"
    $TrayShortcut.Save()
    $CreatedShortcuts.Add($TrayShortcutPath)

    Write-Host ""
    Write-Host "=== 7. CONFIGURACION DEL FIREWALL ==="

    if ($NonInteractive) {
        # El instalador gráfico no debe dejar el acceso LAN bloqueado por omitir un prompt.
        $FirewallAnswer = 'S'
        Write-Host "Se habilitarán conexiones entrantes a GeoSocial por TCP 8000 en redes privadas."
    }
    elseif (-not $SkipFirewallPrompt) {
        $FirewallAnswer = Read-Host "¿Permitir conexiones entrantes a GeoSocial por TCP 8000 en redes privadas? (S/N)"
    }
    else {
        $FirewallAnswer = 'N'
    }

    if ($FirewallAnswer -match '^(S|SI|Y|YES)$') {
        $ExistingRule = Get-NetFirewallRule -Name $FirewallRuleName -ErrorAction SilentlyContinue
        if (-not $ExistingRule) {
            New-NetFirewallRule `
                    -Name $FirewallRuleName `
                    -DisplayName "GeoSocial - API TCP 8000 (red privada)" `
                    -Direction Inbound `
                    -Action Allow `
                    -Protocol TCP `
                    -LocalPort 8000 `
                    -Profile Private `
                    -Enabled True | Out-Null
                $CreatedFirewallRule = $true
                [System.IO.File]::WriteAllText(
                    $FirewallMarker,
                    "Created by GeoSocial installer`r`n",
                    [System.Text.UTF8Encoding]::new($false)
                )
            Write-Host "Se creó la regla de firewall privada y se registró su propiedad."
        }
        else {
            Write-Host "Ya existe una regla con ese nombre; se dejó intacta y no se asumió su propiedad."
        }
    }
    else {
        Write-Host "Se omitió la creación de la regla de firewall."
    }

    $InstallCompleted = $true

    Write-Host ""
    Write-Host "=============================================="
    Write-Host "       INSTALACION DE GEOSOCIAL COMPLETADA"
    Write-Host "=============================================="
    Write-Host "Aplicacion: $ApplicationRoot"
    Write-Host "Datos:      $DataRoot"
    Write-Host "Accesos directos: menú Inicio y escritorio público"
    Write-Host "Tarea de inicio:  \$StartTaskName (LOCAL SERVICE)"
    Write-Host "Tarea de parada:  \$StopTaskName (SYSTEM)"
    Write-Host ""
    Write-Host "El servidor permanece detenido hasta que se use 'Iniciar GeoSocial'."
    Write-Host "El respaldo de credenciales está en:"
    Write-Host $CredentialFile
    Write-Host ""
    Write-Host "Guarda ese respaldo en un lugar seguro. No se mostraron las contraseñas."
}
catch {
    Write-Host ""
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red

    foreach ($TaskName in $CreatedTasks) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    }

    foreach ($ShortcutPath in $CreatedShortcuts) {
        Remove-Item -LiteralPath $ShortcutPath -Force -ErrorAction SilentlyContinue
    }

    if ($CreatedMenuDirectory -and (Test-Path -LiteralPath $GeoSocialMenu -PathType Container)) {
        $MenuItems = @(Get-ChildItem -LiteralPath $GeoSocialMenu -Force -ErrorAction SilentlyContinue)
        if ($MenuItems.Count -eq 0) {
            Remove-Item -LiteralPath $GeoSocialMenu -Force -ErrorAction SilentlyContinue
        }
    }

    if ($CreatedFirewallRule) {
        Remove-NetFirewallRule -Name $FirewallRuleName -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $FirewallMarker -Force -ErrorAction SilentlyContinue
    }

    if ($ApplicationCreatedThisRun -and -not $DatabaseInitializationStarted -and -not $DatabaseReady) {
        try {
            Remove-Item -LiteralPath $ApplicationRoot -Recurse -Force -ErrorAction Stop
            Write-Host "Se retiró únicamente la carpeta de aplicación creada por este intento; no se tocaron datos ni credenciales."
        }
        catch {
            Write-Warning "No se pudo retirar la carpeta de aplicación parcial: $ApplicationRoot"
        }
    }

    if ($DatabaseInitializationStarted) {
        Write-Warning "La inicialización de la base de datos comenzó y no se confirmó como completa. Se conservaron íntegramente datos y credenciales. No vuelvas a ejecutar el instalador hasta revisar los registros y recuperar el clúster."
    }
    elseif ($DatabaseReady) {
        Write-Host "La base de datos y las credenciales están marcadas como completas. Puedes volver a ejecutar el instalador para reanudar las etapas restantes."
    }
    Write-Host "No se eliminaron automáticamente archivos ni bases de datos. Conserva los registros para diagnosticar cualquier fallo."
    throw
}
finally {
    if (-not $InstallCompleted) {
        Write-Host "La instalación no terminó correctamente."
    }
}