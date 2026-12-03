@echo off
setlocal

title Detener GeoSocial

set "SCRIPT=%~dp0detener-geosocial.ps1"

if not exist "%SCRIPT%" (
    echo ERROR: No se encuentra detener-geosocial.ps1
    pause
    exit /b 1
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%"

set "RESULT=%ERRORLEVEL%"

echo.
if not "%RESULT%"=="0" (
    echo No se pudo detener GeoSocial correctamente.
) else (
    echo GeoSocial se ha detenido.
)

pause
exit /b %RESULT%