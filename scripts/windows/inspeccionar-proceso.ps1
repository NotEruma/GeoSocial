$PidFile = Join-Path $env:PROGRAMDATA "GeoSocial\geosocial.pid"
$Log = Join-Path $env:PROGRAMDATA "GeoSocial\logs\inspeccion-proceso.log"

"=== IDENTIDAD ===" | Set-Content $Log
whoami | Add-Content $Log

$PidText = (Get-Content $PidFile -ErrorAction Stop | Select-Object -First 1).Trim()
"PID registrado: $PidText" | Add-Content $Log

if ($PidText -match '^\d+$') {
    $Process = Get-Process -Id ([int]$PidText) -ErrorAction SilentlyContinue

    "=== GET-PROCESS ===" | Add-Content $Log
    if ($Process) {
        "Proceso encontrado: $($Process.ProcessName)" | Add-Content $Log
        "PID: $($Process.Id)" | Add-Content $Log
    }
    else {
        "Proceso no encontrado." | Add-Content $Log
    }

    "=== PROPIETARIO DEL PUERTO 8000 ===" | Add-Content $Log

    $Connections = Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue

    if ($Connections) {
        $Connections |
            Select-Object LocalAddress, LocalPort, OwningProcess |
            Format-Table -AutoSize |
            Out-String |
            Add-Content $Log
    }
    else {
        "No se encontraron escuchas en el puerto 8000." | Add-Content $Log
    }
}
else {
    "PID invalido." | Add-Content $Log
}
