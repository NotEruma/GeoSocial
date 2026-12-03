$ErrorActionPreference = "Stop"

$Target = Join-Path $PSScriptRoot "detener-geosocial.ps1"
$Log = Join-Path $env:PROGRAMDATA "GeoSocial\logs\diagnostico-detencion.log"

try {
    Start-Transcript -Path $Log -Force | Out-Null

    Write-Output "=== INICIO DEL DIAGNOSTICO ==="
    Write-Output "Identidad:"
    whoami

    & $Target

    if (!$?) {
        throw "El script de detencion no termino correctamente."
    }

    Write-Output "=== DETENCION FINALIZADA ==="
    Stop-Transcript | Out-Null
    exit 0
}
catch {
    Write-Output "=== ERROR DETECTADO ==="
    Write-Output ($_ | Format-List * -Force | Out-String)
    Write-Output $_.ScriptStackTrace

    try { Stop-Transcript | Out-Null } catch {}

    exit 1
}
