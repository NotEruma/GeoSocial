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

try {
    Write-StartLog 'Solicitando inicio de GeoSocial.'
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
