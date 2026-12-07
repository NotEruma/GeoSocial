param(
    [Parameter(Mandatory = $true)]
    [object]$Credentials,

    [string]$DestinationRoot = (
        Join-Path $env:PROGRAMDATA "GeoSocial"
    )
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RequiredProperties = @(
    "PostgresPassword",
    "DatabasePassword",
    "AdminPassword",
    "JwtSecret",
    "AdminImportToken"
)

foreach ($Property in $RequiredProperties) {
    $Value = $Credentials.$Property

    if ([string]::IsNullOrWhiteSpace([string]$Value)) {
        throw "Falta una credencial requerida: $Property"
    }
}

$EnvFile = Join-Path $DestinationRoot ".env"

New-Item -ItemType Directory -Force -Path $DestinationRoot |
    Out-Null

$Lines = @(
    "DB_HOST=127.0.0.1"
    "DB_PORT=54327"
    "DB_NAME=geosocial"
    "DB_USER=geosocial_app"
    "DB_PASSWORD=$($Credentials.DatabasePassword)"
    ""
    "DATABASE_URL=postgresql://geosocial_app:$($Credentials.DatabasePassword)@127.0.0.1:54327/geosocial"
    ""
    "ADMIN_IMPORT_TOKEN=$($Credentials.AdminImportToken)"
    "JWT_SECRET_KEY=$($Credentials.JwtSecret)"
)

$Content = $Lines -join "`r`n"

$Acl = New-Object System.Security.AccessControl.FileSecurity

$Acl.SetAccessRuleProtection($true, $false)

$SystemSid = New-Object System.Security.Principal.SecurityIdentifier(
    "S-1-5-18"
)

$AdminSid = New-Object System.Security.Principal.SecurityIdentifier(
    "S-1-5-32-544"
)

$LocalServiceSid = New-Object System.Security.Principal.SecurityIdentifier(
    "S-1-5-19"
)

$FullControl = [System.Security.AccessControl.FileSystemRights]::FullControl
$ReadAccess = [System.Security.AccessControl.FileSystemRights]::Read

$Inheritance = [System.Security.AccessControl.InheritanceFlags]::None
$Propagation = [System.Security.AccessControl.PropagationFlags]::None
$Allow = [System.Security.AccessControl.AccessControlType]::Allow

foreach ($Sid in @($SystemSid, $AdminSid)) {
    $Rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
        $Sid,
        $FullControl,
        $Inheritance,
        $Propagation,
        $Allow
    )

    $Acl.AddAccessRule($Rule)
}

$LocalServiceRule = [System.Security.AccessControl.FileSystemAccessRule]::new(
    $LocalServiceSid,
    $ReadAccess,
    $Inheritance,
    $Propagation,
    $Allow
)

$Acl.AddAccessRule($LocalServiceRule)

if (Test-Path $EnvFile) {
    throw "El archivo .env ya existe. No se sobrescribirá."
}

$Stream = [System.IO.File]::Open(
    $EnvFile,
    [System.IO.FileMode]::CreateNew,
    [System.IO.FileAccess]::Write,
    [System.IO.FileShare]::None
)

try {
    $Stream.Dispose()

    Set-Acl -Path $EnvFile -AclObject $Acl

    [System.IO.File]::WriteAllText(
        $EnvFile,
        $Content,
        [System.Text.UTF8Encoding]::new($false)
    )
}
catch {
    Remove-Item $EnvFile -Force -ErrorAction SilentlyContinue
    throw
}

Write-Output "Configuración creada correctamente."
Write-Output "Ruta: $EnvFile"
Write-Output "Permisos: SYSTEM y Administradores (control total)."
Write-Output "Permisos: LOCAL SERVICE (lectura)."