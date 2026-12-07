#requires -RunAsAdministrator
[CmdletBinding()]
param(
    [switch]$SkipFirewallPrompt
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$SourceRoot = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path
$ApplicationRoot = Join-Path $env:ProgramFiles "GeoSocial"
$DataRoot = Join-Path $env:PROGRAMDATA "GeoSocial"
$ScriptsRoot = Join-Path $ApplicationRoot "scripts\windows"
$PowerShellExe = Join-Path $env:WINDIR "System32\WindowsPowerShell\v1.0\powershell.exe"
$Robocopy = Join-Path $env:WINDIR "System32\robocopy.exe"
$Icacls = Join-Path $env:WINDIR "System32\icacls.exe"
$TaskKill = Join-Path $env:WINDIR "System32\schtasks.exe"

$StartTaskName = "GeoSocial-Iniciar"
$StopTaskName = "GeoSocial-Detener"
$StartScript = Join-Path $ScriptsRoot "iniciar-geosocial.ps1"
$StopScript = Join-Path $ScriptsRoot "detener-geosocial.ps1"
$DbInitializer = Join-Path $ScriptsRoot "inicializar-base-datos.ps1"
$FirewallRuleName = "GeoSocial-API-TCP-8000"

$TaskSddl = "D:P(A;;FA;;;SY)(A;;FA;;;BA)(A;;GRGX;;;BU)"
$CreatedTasks = [System.Collections.Generic.List[string]]::new()
$InstallCompleted = $false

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
        (Join-Path $SourceRoot "scripts\windows\detener-geosocial.ps1"),
        (Join-Path $SourceRoot "scripts\windows\inicializar-base-datos.ps1"),
        (Join-Path $SourceRoot "scripts\windows\generar-credenciales.ps1"),
        (Join-Path $SourceRoot "scripts\windows\guardar-credenciales.ps1"),
        (Join-Path $SourceRoot "scripts\windows\crear-configuracion.ps1")
    )

    foreach ($Path in $Required) {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            throw "Falta un archivo requerido en el paquete: $Path"
        }
    }
}

function Assert-SafeDestination {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Description
    )

    if (Test-Path -LiteralPath $Path) {
        $Items = @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction Stop)
        if ($Items.Count -gt 0) {
            throw "$Description ya existe y contiene archivos: $Path`nNo se modificó ni eliminó su contenido. Para proteger instalaciones y datos previos, la instalación se cancela."
        }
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

    Register-ScheduledTask `
        -TaskName $TaskName `
        -Action $Action `
        -Principal $Principal `
        -Settings $Settings `
        -SecurityDescriptorSddl $TaskSddl `
        -Force | Out-Null

    $CreatedTasks.Add($TaskName)
}

function New-GeoSocialShortcut {
    param(
        [Parameter(Mandatory = $true)][string]$ShortcutPath,
        [Parameter(Mandatory = $true)][string]$TaskName,
        [Parameter(Mandatory = $true)][string]$Description
    )

    $Shell = New-Object -ComObject WScript.Shell
    $Shortcut = $Shell.CreateShortcut($ShortcutPath)
    $Shortcut.TargetPath = $TaskKill
    $Shortcut.Arguments = "/Run /TN `"\$TaskName`""
    $Shortcut.WorkingDirectory = $ApplicationRoot
    $Shortcut.Description = $Description
    $Shortcut.IconLocation = "$env:SystemRoot\System32\shell32.dll, 44"
    $Shortcut.Save()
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

    Assert-SafeDestination -Path $ApplicationRoot -Description "La carpeta de aplicación"
    Assert-SafeDestination -Path $DataRoot -Description "La carpeta de datos"

    $Confirmation = Read-Host "¿Confirmas instalar GeoSocial en estas rutas? (S/N)"
    if ($Confirmation -notmatch '^(S|SI|Y|YES)$') {
        throw "Instalación cancelada por el usuario. No se realizaron cambios."
    }

    Write-Host ""
    Write-Host "=== 1. COPIANDO APLICACION ==="

    New-Item -ItemType Directory -Path $ApplicationRoot -Force | Out-Null

    & $Robocopy $SourceRoot $ApplicationRoot /E /COPY:DAT /DCOPY:DAT /R:2 /W:2 `
        /XD ".git" ".venv" "__pycache__" ".pytest_cache" ".mypy_cache" `
        /XF ".env" "*.pyc" "*.pyo" | Out-Host

    $CopyExitCode = $LASTEXITCODE
    if ($CopyExitCode -ge 8) {
        throw "Robocopy no pudo copiar el proyecto. Código: $CopyExitCode"
    }

    foreach ($Required in @($StartScript, $StopScript, $DbInitializer)) {
        if (-not (Test-Path -LiteralPath $Required -PathType Leaf)) {
            throw "No se encontró el archivo copiado: $Required"
        }
    }

    Write-Host ""
    Write-Host "=== 2. PREPARANDO PERMISOS DE LA APLICACION ==="

    & $Icacls $ApplicationRoot /inheritance:e /grant "*S-1-5-18:(OI)(CI)F" "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-32-545:(OI)(CI)RX" /T /C | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw "No se pudieron establecer los permisos de la carpeta de aplicación."
    }

    Write-Host ""
    Write-Host "=== 3. INICIALIZANDO DATOS Y BASE DE DATOS ==="
    Write-Host "Este paso puede tardar varios minutos."

    & $DbInitializer -DestinationRoot $DataRoot -Port 54327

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
    $GeoSocialMenu = Join-Path $CommonPrograms "GeoSocial"

    New-Item -ItemType Directory -Path $GeoSocialMenu -Force | Out-Null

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

    Write-Host ""
    Write-Host "=== 7. CONFIGURACION DEL FIREWALL ==="

    if (-not $SkipFirewallPrompt) {
        $FirewallAnswer = Read-Host "¿Permitir conexiones entrantes a GeoSocial por TCP 8000 en redes privadas? (S/N)"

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
            }
            Write-Host "Regla de firewall habilitada únicamente para el perfil Privado."
        }
        else {
            Write-Host "No se creó ninguna regla de firewall."
        }
    }
    else {
        Write-Host "Se omitió la pregunta de firewall; no se creó ninguna regla."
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

    Write-Host "No se eliminaron automáticamente archivos ni bases de datos."
    Write-Host "Conserva los registros para diagnosticar cualquier fallo."
    throw
}
finally {
    if (-not $InstallCompleted) {
        Write-Host "La instalación no terminó correctamente."
    }
}
