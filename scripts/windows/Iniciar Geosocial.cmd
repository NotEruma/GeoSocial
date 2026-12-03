@echo off
setlocal

title Iniciar GeoSocial

set "SCRIPT=%~dp0iniciar-geosocial.ps1"

if not exist "%SCRIPT%" (
    echo ERROR: No se encuentra iniciar-geosocial.ps1
    pause
    exit /b 1
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -OpenBrowser

set "RESULT=%ERRORLEVEL%"

if not "%RESULT%"=="0" (
    echo.
    echo No se pudo iniciar GeoSocial.
    echo Revisa los mensajes anteriores y los registros.
    pause
)

exit /b %RESULT%