#requires -Version 5.1
# Este puente captura el registro de la instalación iniciada desde Inno Setup.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Installer = Join-Path $PSScriptRoot 'instalar-geosocial.ps1'
$LogFile = Join-Path $env:TEMP 'GeoSocial-InnoSetup.log'

try {
    if (-not (Test-Path -LiteralPath $Installer -PathType Leaf)) {
        throw "No se encontró el instalador de GeoSocial: $Installer"
    }

    "Inicio: $(Get-Date -Format o)" | Set-Content -LiteralPath $LogFile -Encoding UTF8
    & $Installer -NonInteractive -SkipFirewallPrompt *>&1 |
        Tee-Object -FilePath $LogFile -Append

    if (-not $?) {
        throw 'El script de instalación devolvió un estado de error.'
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