@echo off
setlocal

title Iniciar GeoSocial

echo ========================================
echo          INICIAR GEOSOCIAL
echo ========================================
echo.

echo Solicitando inicio del servidor...

schtasks.exe /Run /TN "\GeoSocial-Iniciar"

if errorlevel 1 (
    echo.
    echo ERROR: Windows no pudo ejecutar la tarea.
    pause
    exit /b 1
)

echo.
echo Esperando respuesta del servidor...

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$fin=(Get-Date).AddSeconds(45); do { try { $r=Invoke-WebRequest -Uri 'http://127.0.0.1:8000/' -UseBasicParsing -TimeoutSec 2; if ($r.StatusCode -eq 200) { exit 0 } } catch {}; Start-Sleep -Seconds 1 } while ((Get-Date) -lt $fin); exit 1"

if errorlevel 1 (
    echo.
    echo ERROR: GeoSocial no respondio dentro de 45 segundos.
    echo Revisa los registros en C:\ProgramData\GeoSocial\logs
    pause
    exit /b 1
)

echo.
echo GeoSocial esta funcionando correctamente.
echo Abriendo el navegador...

start "" "http://127.0.0.1:8000"

exit /b 0