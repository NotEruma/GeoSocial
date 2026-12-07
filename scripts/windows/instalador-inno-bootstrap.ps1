#requires -Version 5.1
# Este puente captura el registro de la instalación iniciada desde Inno Setup.
param(
    [switch]$StartNow
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Installer = Join-Path $PSScriptRoot 'instalar-geosocial.ps1'
$LogFile = Join-Path $env:TEMP 'GeoSocial-InnoSetup.log'

try {
    if (-not (Test-Path -LiteralPath $Installer -PathType Leaf)) {
        throw "No se encontró el instalador de GeoSocial: $Installer"
    }

    "Inicio: $(Get-Date -Format o)" | Set-Content -LiteralPath $LogFile -Encoding UTF8
    & $Installer -NonInteractive *>&1 |
        Tee-Object -FilePath $LogFile -Append

    if (-not $?) {
        throw 'El script de instalación devolvió un estado de error.'
    }

    # Mostrar el icono de bandeja también en la sesión actual; el acceso directo
    # de CommonStartup lo volverá a iniciar en los siguientes inicios de sesión.
    try {
        $TrayScript = Join-Path $PSScriptRoot 'geosocial-bandeja.ps1'
        $PowerShellExe = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $ExistingTray = Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
            Where-Object { $_.CommandLine -and $_.CommandLine.Contains($TrayScript) }
        if (-not $ExistingTray) {
            $TrayArguments = '-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $TrayScript + '"'
            Start-Process -FilePath $PowerShellExe -ArgumentList $TrayArguments -WindowStyle Hidden
            "Se inició el controlador de bandeja en la sesión actual." | Add-Content -LiteralPath $LogFile -Encoding UTF8
        }
        else {
            "El controlador de bandeja ya estaba ejecutándose." | Add-Content -LiteralPath $LogFile -Encoding UTF8
        }
    }
    catch {
        ("AVISO al iniciar el controlador de bandeja: " + ($_ | Out-String)) | Add-Content -LiteralPath $LogFile -Encoding UTF8
    }

    if ($StartNow) {
        try {
            "Inicio solicitado desde el asistente." | Add-Content -LiteralPath $LogFile -Encoding UTF8
            Start-ScheduledTask -TaskName 'GeoSocial-Iniciar' -ErrorAction Stop
            $Ready = $false
            $Deadline = (Get-Date).AddSeconds(60)
            while ((Get-Date) -lt $Deadline) {
                try {
                    $Response = Invoke-WebRequest -Uri 'http://127.0.0.1:8000/' -UseBasicParsing -TimeoutSec 2
                    if ($Response.StatusCode -eq 200) { $Ready = $true; break }
                }
                catch { }
                Start-Sleep -Seconds 1
            }
            if ($Ready) {
                Start-Process 'http://127.0.0.1:8000'
                "GeoSocial inició correctamente y se abrió el navegador." | Add-Content -LiteralPath $LogFile -Encoding UTF8
            }
            else {
                "AVISO: se solicitó iniciar GeoSocial, pero no respondió en 60 segundos. Revisa los registros de la aplicación." | Add-Content -LiteralPath $LogFile -Encoding UTF8
            }
        }
        catch {
            ("AVISO al iniciar GeoSocial: " + ($_ | Out-String)) | Add-Content -LiteralPath $LogFile -Encoding UTF8
        }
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