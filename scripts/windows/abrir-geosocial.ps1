# Inicia GeoSocial mediante la tarea de servicio y abre el navegador en la sesión del usuario.
# Este script se ejecuta desde el acceso directo interactivo, no desde LOCAL SERVICE.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$TaskName = 'GeoSocial-Iniciar'
$Url = 'http://127.0.0.1:8000/'
$LogDirectory = Join-Path $env:LOCALAPPDATA 'GeoSocial\logs'
$LogFile = Join-Path $LogDirectory 'inicio-desde-acceso-directo.log'
New-Item -ItemType Directory -Path $LogDirectory -Force | Out-Null

function Write-StartLog([string]$Message) {
    Add-Content -LiteralPath $LogFile -Value ("{0} {1}" -f (Get-Date -Format o), $Message) -Encoding UTF8
}

function Ensure-TrayController {
    $TrayScript = Join-Path $PSScriptRoot 'geosocial-bandeja.ps1'
    $PowerShellExe = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'

    if (-not (Test-Path -LiteralPath $TrayScript -PathType Leaf)) {
        Write-StartLog "AVISO: no se encontró el controlador de bandeja: $TrayScript"
        return
    }

    $ExistingTray = @(
        Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
            Where-Object {
                $_.CommandLine -and $_.CommandLine.IndexOf($TrayScript, [StringComparison]::OrdinalIgnoreCase) -ge 0
            }
    )

    if ($ExistingTray.Count -eq 0) {
        Start-Process -FilePath $PowerShellExe `
            -ArgumentList ('-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $TrayScript + '"') `
            -WindowStyle Hidden -ErrorAction Stop
        Write-StartLog 'El controlador de bandeja no estaba activo; se inició nuevamente.'
    }
    else {
        Write-StartLog 'El controlador de bandeja ya estaba activo.'
    }
}

try {
    Write-StartLog 'Solicitando inicio de GeoSocial.'
    try { Ensure-TrayController }
    catch { Write-StartLog ("AVISO: no se pudo reactivar la bandeja: " + ($_ | Out-String)) }

    Start-ScheduledTask -TaskName $TaskName -ErrorAction Stop

    $Deadline = (Get-Date).AddSeconds(60)
    $Ready = $false
    while ((Get-Date) -lt $Deadline) {
        try {
            $Response = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 2
            if ($Response.StatusCode -eq 200) {
                $Ready = $true
                break
            }
        }
        catch { }
        Start-Sleep -Seconds 1
    }

    if (-not $Ready) {
        throw 'GeoSocial no respondió en 60 segundos. Revisa los registros en C:\ProgramData\GeoSocial\logs.'
    }

    Start-Process $Url
    Write-StartLog 'GeoSocial respondió y se abrió el navegador.'
}
catch {
    Write-StartLog ("ERROR: " + ($_ | Out-String))
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.MessageBox]::Show(
        "No se pudo iniciar GeoSocial o abrir el navegador.`r`n$($_.Exception.Message)`r`nRegistro: $LogFile",
        'GeoSocial', 'OK', 'Error'
    ) | Out-Null
    exit 1
}
