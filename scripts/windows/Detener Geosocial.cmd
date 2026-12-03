@echo off
setlocal

title Detener GeoSocial

echo ========================================
echo          DETENER GEOSOCIAL
echo ========================================
echo.

echo Solicitando detencion del servidor...

schtasks.exe /Run /TN "\GeoSocial-Detener"

if errorlevel 1 (
    echo.
    echo ERROR: Windows no pudo ejecutar la tarea.
    pause
    exit /b 1
)

echo.
echo Esperando detencion de GeoSocial...

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$fin=(Get-Date).AddSeconds(45); do { $app=Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue; $db=Get-NetTCPConnection -LocalPort 54327 -State Listen -ErrorAction SilentlyContinue; if (-not $app -and -not $db) { exit 0 }; Start-Sleep -Seconds 1 } while ((Get-Date) -lt $fin); exit 1"

if errorlevel 1 (
    echo.
    echo ERROR: Los servidores no se detuvieron dentro de 45 segundos.
    echo Revisa los registros en C:\ProgramData\GeoSocial\logs
    pause
    exit /b 1
)

echo.
echo GeoSocial se ha detenido correctamente.
echo La base de datos y los datos se conservan.
echo.

pause
exit /b 0