#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Install','UninstallKeepData','UninstallDeleteData')]
    [string]$Action = 'Install',
    [switch]$StartNow
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$LogFile = Join-Path $env:TEMP 'GeoSocial-InnoSetup.log'
try {
    "Inicio: $(Get-Date -Format o) | Acción: $Action" | Set-Content -LiteralPath $LogFile -Encoding UTF8
    if ($Action -eq 'Install') {
        $Installer = Join-Path $PSScriptRoot 'instalar-geosocial.ps1'
        if (-not (Test-Path -LiteralPath $Installer -PathType Leaf)) { throw "No se encontró el instalador: $Installer" }
        & $Installer -NonInteractive *>&1 | Tee-Object -FilePath $LogFile -Append
        if (-not $?) { throw 'El script de instalación devolvió un estado de error.' }

        # El controlador de bandeja se ejecuta en la sesión interactiva del usuario.
        try {
            $TrayScript = Join-Path $PSScriptRoot 'geosocial-bandeja.ps1'
            $PowerShellExe = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
            $ExistingTray = Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
                Where-Object { $_.CommandLine -and $_.CommandLine.Contains($TrayScript) }
            if (-not $ExistingTray) {
                Start-Process -FilePath $PowerShellExe -ArgumentList ('-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $TrayScript + '"') -WindowStyle Hidden
                'Se inició el controlador de bandeja en la sesión actual.' | Add-Content -LiteralPath $LogFile -Encoding UTF8
            }
        } catch { ("AVISO al iniciar la bandeja: " + ($_ | Out-String)) | Add-Content -LiteralPath $LogFile -Encoding UTF8 }

        if ($StartNow) {
            try {
                Start-ScheduledTask -TaskName 'GeoSocial-Iniciar' -ErrorAction Stop
                $Ready = $false
                $Deadline = (Get-Date).AddSeconds(60)
                while ((Get-Date) -lt $Deadline) {
                    try { $R = Invoke-WebRequest -Uri 'http://127.0.0.1:8000/' -UseBasicParsing -TimeoutSec 2; if ($R.StatusCode -eq 200) { $Ready = $true; break } } catch { }
                    Start-Sleep -Seconds 1
                }
                if ($Ready) { Start-Process 'http://127.0.0.1:8000'; 'GeoSocial inició y se abrió el navegador.' | Add-Content -LiteralPath $LogFile -Encoding UTF8 }
                else { 'AVISO: GeoSocial no respondió en 60 segundos; revisa sus registros.' | Add-Content -LiteralPath $LogFile -Encoding UTF8 }
            } catch { ("AVISO al iniciar GeoSocial: " + ($_ | Out-String)) | Add-Content -LiteralPath $LogFile -Encoding UTF8 }
        }
    }
    else {
        $Uninstaller = Join-Path $PSScriptRoot 'desinstalar-geosocial.ps1'
        if (-not (Test-Path -LiteralPath $Uninstaller -PathType Leaf)) { throw "No se encontró el desinstalador: $Uninstaller" }
        if ($Action -eq 'UninstallKeepData') {
            & $Uninstaller -Mode KeepData -NonInteractive *>&1 | Tee-Object -FilePath $LogFile -Append
        } else {
            & $Uninstaller -Mode DeleteData -NonInteractive -ConfirmDeleteData *>&1 | Tee-Object -FilePath $LogFile -Append
        }
        if (-not $?) { throw 'El script de desinstalación devolvió un estado de error.' }
    }
    "Fin correcto: $(Get-Date -Format o)" | Add-Content -LiteralPath $LogFile -Encoding UTF8
    exit 0
}
catch {
    $Message = ($_ | Out-String)
    $Message | Add-Content -LiteralPath $LogFile -Encoding UTF8
    Write-Error $Message
    exit 1
}
