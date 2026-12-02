<CodeBlock language="powershell" editable>
$ErrorActionPreference = "Continue"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path

$PgCtl = Join-Path $Root "runtime/postgresql/bin/pg_ctl.exe"
$PgData = Join-Path $Root "runtime/postgresql/data"
$AppPidFile = Join-Path $Root "logs/geosocial.pid"
Detener FastAPI
if (Test-Path $AppPidFile) {
$AppPid = Get-Content $AppPidFile -ErrorAction SilentlyContinue

if ($AppPid) {
        $Process = Get-Process -Id ([int]$AppPid) -ErrorAction SilentlyContinue

if ($Process) {
            Write-Host "Deteniendo GeoSocial..."
            Stop-Process -Id ([int]$AppPid) -Force
        }
    }

Remove-Item $AppPidFile -Force
}
Detener PostgreSQL de forma controlada
if ((Test-Path $PgCtl) -and (Test-Path $PgData)) {
& $PgCtl -D $PgData -w stop -m fast
}

Write-Host "GeoSocial se ha detenido."
</CodeBlock>
