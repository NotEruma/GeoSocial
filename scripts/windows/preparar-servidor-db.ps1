$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path

$PgCtl = Join-Path $Root "runtime\postgresql\bin\pg_ctl.exe"
$PgBin = Join-Path $Root "runtime\postgresql\bin"
$PgData = Join-Path $env:PROGRAMDATA "GeoSocial\postgresql\data"
$PgLog = Join-Path $env:PROGRAMDATA "GeoSocial\logs\postgresql.log"

$env:PATH = "$PgBin;$env:PATH"

& $PgCtl `
    -D $PgData `
    -l $PgLog `
    -o "-p 54327 -h 127.0.0.1" `
    -w start

if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

exit 0
