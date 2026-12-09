#requires -RunAsAdministrator
[CmdletBinding()]
param(
    [ValidateSet("Prompt", "KeepData", "DeleteData")][string]$Mode = "Prompt",
    [switch]$NonInteractive,
    [switch]$ConfirmDeleteData
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$ProgramFilesRoot = if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }
$ApplicationRoot = Join-Path $ProgramFilesRoot "GeoSocial"
$DataRoot = Join-Path $env:PROGRAMDATA "GeoSocial"
$StartTaskName = "GeoSocial-Iniciar"
$StopTaskName = "GeoSocial-Detener"
$FirewallRuleName = "GeoSocial-API-TCP-8000"
$PgCtl = Join-Path $ApplicationRoot "runtime\postgresql\bin\pg_ctl.exe"
$ApplicationMarker = Join-Path $ApplicationRoot ".geosocial-package"
$FirewallMarker = Join-Path $ApplicationRoot ".geosocial-firewall-rule-created"
$PgData = Join-Path $DataRoot "postgresql\data"

function Assert-Administrator {
    $Identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $Principal = New-Object System.Security.Principal.WindowsPrincipal($Identity)
    if (-not $Principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw "Run this uninstaller from an elevated PowerShell window."
    }
}

function Stop-GeoSocialTrayControllers {
    $TrayScript = Join-Path $ApplicationRoot "scripts\windows\geosocial-bandeja.ps1"
    if (-not (Test-Path -LiteralPath $TrayScript -PathType Leaf)) {
        return
    }

    # Solo se detienen procesos de PowerShell cuya línea de comandos apunta
    # exactamente al controlador de bandeja de esta instalación.
    $TrayProcesses = @(
        Get-CimInstance -ClassName Win32_Process -ErrorAction Stop |
            Where-Object {
                $_.Name -in @("powershell.exe", "pwsh.exe") -and
                $_.CommandLine -and
                $_.CommandLine.IndexOf(
                    $TrayScript,
                    [System.StringComparison]::OrdinalIgnoreCase
                ) -ge 0
            }
    )

    foreach ($TrayProcess in $TrayProcesses) {
        Stop-Process -Id ([int]$TrayProcess.ProcessId) -Force -ErrorAction Stop
    }

    foreach ($TrayProcess in $TrayProcesses) {
        $Deadline = (Get-Date).AddSeconds(10)
        do {
            Start-Sleep -Milliseconds 200
            $StillRunning = Get-Process -Id ([int]$TrayProcess.ProcessId) -ErrorAction SilentlyContinue
        } while ($StillRunning -and (Get-Date) -lt $Deadline)

        if ($StillRunning) {
            throw "The GeoSocial tray controller (PID $($TrayProcess.ProcessId)) could not be stopped. Application files were preserved."
        }
    }
}

function Remove-GeoSocialShortcuts {
    $CommonPrograms = [Environment]::GetFolderPath("CommonPrograms")
    $CommonDesktop = [Environment]::GetFolderPath("CommonDesktopDirectory")
    $Menu = Join-Path $CommonPrograms "GeoSocial"
    $CommonStartup = [Environment]::GetFolderPath("CommonStartup")
    $TrayShortcutPath = Join-Path $CommonStartup "GeoSocial Bandeja.lnk"

    $ShortcutPaths = @(
        $TrayShortcutPath,
        (Join-Path $Menu "Iniciar GeoSocial.lnk"),
        (Join-Path $Menu "Detener GeoSocial.lnk"),
        (Join-Path $CommonDesktop "Iniciar GeoSocial.lnk"),
        (Join-Path $CommonDesktop "Detener GeoSocial.lnk")
    )

    $TaskSchedulerExe = Join-Path $env:WINDIR 'System32\schtasks.exe'
    $Shell = New-Object -ComObject WScript.Shell

    foreach ($ShortcutPath in $ShortcutPaths) {
        if (-not (Test-Path -LiteralPath $ShortcutPath -PathType Leaf)) {
            continue
        }

        $Shortcut = $Shell.CreateShortcut($ShortcutPath)
        if ($ShortcutPath -ieq $TrayShortcutPath) {
            $ExpectedTrayScript = Join-Path $ApplicationRoot "scripts\windows\geosocial-bandeja.ps1"
            $IsManagedShortcut = ($Shortcut.TargetPath -like '*\powershell.exe' -and $Shortcut.Arguments -like "*`"$ExpectedTrayScript`"*")
        }
        elseif ($ShortcutPath -ieq (Join-Path $Menu "Iniciar GeoSocial.lnk") -or
                $ShortcutPath -ieq (Join-Path $CommonDesktop "Iniciar GeoSocial.lnk")) {
            # El acceso directo de inicio ejecuta abrir-geosocial.ps1 mediante PowerShell;
            # no apunta a schtasks.exe como el acceso directo de detención.
            $ExpectedOpenScript = Join-Path $ApplicationRoot "scripts\windows\abrir-geosocial.ps1"
            $PowerShellExe = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
            $IsManagedShortcut = (
                $Shortcut.TargetPath -ieq $PowerShellExe -and
                $Shortcut.Arguments.IndexOf($ExpectedOpenScript, [StringComparison]::OrdinalIgnoreCase) -ge 0
            )
        }
        else {
            $ExpectedTask = '\GeoSocial-Detener'
            $IsManagedShortcut = (
                $Shortcut.TargetPath -ieq $TaskSchedulerExe -and
                $Shortcut.Arguments -like "*/TN *$ExpectedTask*"
            )
        }

        if ($IsManagedShortcut) {
            Remove-Item -LiteralPath $ShortcutPath -Force -ErrorAction Stop
            Write-Host "Acceso directo de GeoSocial eliminado: $ShortcutPath"
        }
        else {
            Write-Warning "Se conservó un acceso directo que no coincide con GeoSocial: $ShortcutPath"
        }
    }

    if (Test-Path -LiteralPath $Menu) {
        $RemainingItems = @(Get-ChildItem -LiteralPath $Menu -Force)
        if ($RemainingItems.Count -eq 0) {
            Remove-Item -LiteralPath $Menu -Force
        }
    }
}

function Assert-GeoSocialTaskOwnership {
    param([Parameter(Mandatory=$true)][string]$TaskName, [Parameter(Mandatory=$true)][string]$ExpectedScript)
    $Task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if (-not $Task) { return $null }
    $Actions = @($Task.Actions | ForEach-Object { $_.Execute + ' ' + $_.Arguments })
    $Owned = $false
    foreach ($Action in $Actions) {
        if ($Action.IndexOf($ExpectedScript, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $Owned = $true; break }
    }
    if (-not $Owned) { throw "La tarea '$TaskName' existe, pero no apunta al script de GeoSocial esperado. Se conservó para proteger tareas ajenas." }
    return $Task
}

try {
    Assert-Administrator

    Write-Host ""
    Write-Host "=============================================="
    Write-Host "             GEOSOCIAL UNINSTALLER"
    Write-Host "=============================================="
    Write-Host "Application: $ApplicationRoot"
    Write-Host "Data:        $DataRoot"
    Write-Host ""

    if (-not (Test-Path -LiteralPath $ApplicationRoot -PathType Container)) {
        throw "GeoSocial was not found at the expected application path."
    }
    if (-not (Test-Path -LiteralPath $ApplicationMarker -PathType Leaf)) {
        throw "The GeoSocial package marker is missing. The application folder will not be removed."
    }

    $StartScript = Join-Path $ApplicationRoot "scripts\windows\iniciar-geosocial.ps1"
    $StopScript = Join-Path $ApplicationRoot "scripts\windows\detener-geosocial.ps1"
    if (-not (Test-Path -LiteralPath $StartScript -PathType Leaf) -or
        -not (Test-Path -LiteralPath $StopScript -PathType Leaf)) {
        throw "The GeoSocial application folder is incomplete. Nothing was removed."
    }

    if ($NonInteractive) {
        if ($Mode -eq "Prompt") { throw "En modo no interactivo debes especificar -Mode KeepData o -Mode DeleteData." }
        $DeleteData = ($Mode -eq "DeleteData")
        if ($DeleteData -and -not $ConfirmDeleteData) {
            throw "La eliminación total requiere la confirmación explícita -ConfirmDeleteData. No se modificaron los datos."
        }
    }
    else {
        $Choice = if ($Mode -eq "KeepData") { "K" } elseif ($Mode -eq "DeleteData") { "D" } else { Read-Host "Conservar base de datos y configuración (K) o ELIMINAR todos los datos (D)?" }
        if ($Choice -notmatch '^(K|KEEP|D|DELETE)$') { throw "Opción no válida. No se realizaron cambios." }
        $DeleteData = $Choice -match '^(D|DELETE)$'
        if ($DeleteData) {
            Write-Host ""
            Write-Host "ADVERTENCIA: Se eliminará permanentemente todo el contenido de:"
            Write-Host $DataRoot -ForegroundColor Yellow
            Write-Host "Incluye PostgreSQL, archivos, registros, configuración y respaldo de credenciales."
            $Confirmation = Read-Host "Escribe DELETE DATA para confirmar"
            if ($Confirmation -cne "DELETE DATA") { throw "La frase no coincide. No se eliminaron los datos." }
        }
    }

    $StartScript = Join-Path $ApplicationRoot "scripts\windows\iniciar-geosocial.ps1"
    $StopScript = Join-Path $ApplicationRoot "scripts\windows\detener-geosocial.ps1"
    $StopTask = Assert-GeoSocialTaskOwnership -TaskName $StopTaskName -ExpectedScript $StopScript
    $StartTask = Assert-GeoSocialTaskOwnership -TaskName $StartTaskName -ExpectedScript $StartScript
    if ($StopTask) {
        $PreviousRunTime = (Get-ScheduledTaskInfo -TaskName $StopTaskName).LastRunTime
        Start-ScheduledTask -TaskName $StopTaskName

        $Deadline = (Get-Date).AddSeconds(120)
        do {
            Start-Sleep -Milliseconds 500
            $CurrentTask = Get-ScheduledTask -TaskName $StopTaskName
            $CurrentInfo = Get-ScheduledTaskInfo -TaskName $StopTaskName
            $NewRunCompleted = ($CurrentInfo.LastRunTime -gt $PreviousRunTime) -and ($CurrentTask.State -ne "Running")
        } while (-not $NewRunCompleted -and (Get-Date) -lt $Deadline)

        if (-not $NewRunCompleted -or $CurrentInfo.LastTaskResult -ne 0) {
            throw "The GeoSocial stop task did not complete successfully. No data was removed."
        }
    }

    if (Test-Path -LiteralPath (Join-Path $PgData "PG_VERSION") -PathType Leaf) {
        if (-not (Test-Path -LiteralPath $PgCtl -PathType Leaf)) {
            throw "PostgreSQL data exists but pg_ctl.exe is missing. Its stopped state cannot be verified; uninstallation cancelled."
        }

        & $PgCtl -D $PgData status 2>&1 | Out-Host
        $PgStatus = $LASTEXITCODE
        if ($PgStatus -eq 0) {
            throw "PostgreSQL is still running. Uninstallation cancelled to protect the database."
        }
        elseif ($PgStatus -ne 3) {
            throw "pg_ctl could not verify PostgreSQL state (exit code $PgStatus). Uninstallation cancelled."
        }
    }

    $ApiListener = @(Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue)
    if ($ApiListener.Count -gt 0) {
        throw "Port 8000 is still listening. Uninstallation cancelled."
    }

    if ($StartTask) {
        Unregister-ScheduledTask -TaskName $StartTaskName -Confirm:$false
    }
    if ($StopTask) {
        Unregister-ScheduledTask -TaskName $StopTaskName -Confirm:$false
    }

    Stop-GeoSocialTrayControllers
    Remove-GeoSocialShortcuts

    if (Test-Path -LiteralPath $FirewallMarker -PathType Leaf) {
        $FirewallRule = Get-NetFirewallRule -Name $FirewallRuleName -ErrorAction SilentlyContinue
        if ($FirewallRule) {
            Remove-NetFirewallRule -Name $FirewallRuleName
        }
    }
    else {
        Write-Host "No se retiró ninguna regla de firewall que no esté registrada como creada por GeoSocial."
    }

    Remove-Item -LiteralPath $ApplicationRoot -Recurse -Force

    if ($DeleteData -and (Test-Path -LiteralPath $DataRoot)) {
        Remove-Item -LiteralPath $DataRoot -Recurse -Force
    }

    Write-Host ""
    Write-Host "=============================================="
    Write-Host "           UNINSTALLATION COMPLETE"
    Write-Host "=============================================="
    Write-Host "Application removed: $ApplicationRoot"
    if ($DeleteData) {
        Write-Host "Data deleted: $DataRoot"
    }
    else {
        Write-Host "Data preserved: $DataRoot"
        Write-Host "Keep the credential backup before reinstalling."
    }
}
catch {
    Write-Host ""
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Uninstallation stopped to protect your data."
    throw
}
