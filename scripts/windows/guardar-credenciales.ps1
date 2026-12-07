param(
    [Parameter(Mandatory = $true)]
    [PSCustomObject]$Credentials,

    [string]$DestinationRoot = (
        Join-Path $env:PROGRAMDATA "GeoSocial"
    )
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$SecurityDir = Join-Path $DestinationRoot "seguridad"
$CredentialFile = Join-Path $SecurityDir "Credenciales-iniciales.txt"

if (Test-Path $CredentialFile) {
    throw "Ya existe un archivo de credenciales. No se sobrescribira."
}

$RequiredProperties = @(
    "PostgresPassword",
    "DatabasePassword",
    "AdminPassword",
    "JwtSecret",
    "AdminImportToken"
)

foreach ($Property in $RequiredProperties) {
    if ([string]::IsNullOrWhiteSpace([string]$Credentials.$Property)) {
        throw "Falta una credencial requerida."
    }
}

$SystemSid = [System.Security.Principal.SecurityIdentifier]::new("S-1-5-18")
$AdminsSid = [System.Security.Principal.SecurityIdentifier]::new("S-1-5-32-544")

New-Item -ItemType Directory -Path $SecurityDir -Force |
    Out-Null

$Acl = [System.Security.AccessControl.DirectorySecurity]::new()
$Acl.SetAccessRuleProtection($true, $false)
$Acl.SetOwner($AdminsSid)

$Inheritance = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor
               [System.Security.AccessControl.InheritanceFlags]::ObjectInherit

$SystemRule = [System.Security.AccessControl.FileSystemAccessRule]::new(
    $SystemSid,
    [System.Security.AccessControl.FileSystemRights]::FullControl,
    $Inheritance,
    [System.Security.AccessControl.PropagationFlags]::None,
    [System.Security.AccessControl.AccessControlType]::Allow
)

$AdminsRule = [System.Security.AccessControl.FileSystemAccessRule]::new(
    $AdminsSid,
    [System.Security.AccessControl.FileSystemRights]::FullControl,
    $Inheritance,
    [System.Security.AccessControl.PropagationFlags]::None,
    [System.Security.AccessControl.AccessControlType]::Allow
)

[void]$Acl.AddAccessRule($SystemRule)
[void]$Acl.AddAccessRule($AdminsRule)

Set-Acl -Path $SecurityDir -AclObject $Acl

$Content = @"
GEOSOCIAL - CREDENCIALES INICIALES
==================================

Fecha de instalacion: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")

ADMINISTRADOR DE GEOSOCIAL
Usuario: Geosocial
Contrasena inicial: Geosocial2026
Cambio obligatorio en el primer inicio de sesion.

POSTGRESQL - ADMINISTRACION INTERNA
Usuario: postgres
Contrasena: $($Credentials.PostgresPassword)

POSTGRESQL - APLICACION
Usuario: geosocial_app
Contrasena: $($Credentials.DatabasePassword)

SECRETOS DE APLICACION
JWT_SECRET_KEY: $($Credentials.JwtSecret)
ADMIN_IMPORT_TOKEN: $($Credentials.AdminImportToken)

IMPORTANTE:
Guarde una copia de seguridad de este archivo en un lugar seguro.
No lo comparta ni lo deje en carpetas publicas.
La cuenta Geosocial debe cambiar su contrasena en el primer inicio de sesion.
"@

$Utf8 = [System.Text.UTF8Encoding]::new($false)

$Stream = [System.IO.File]::Open(
    $CredentialFile,
    [System.IO.FileMode]::CreateNew,
    [System.IO.FileAccess]::Write,
    [System.IO.FileShare]::None
)

try {
    $Bytes = $Utf8.GetBytes($Content)
    $Stream.Write($Bytes, 0, $Bytes.Length)
}
finally {
    $Stream.Dispose()
}

$FileAcl = [System.Security.AccessControl.FileSecurity]::new()
$FileAcl.SetAccessRuleProtection($true, $false)
$FileAcl.SetOwner($AdminsSid)

[void]$FileAcl.AddAccessRule(
    [System.Security.AccessControl.FileSystemAccessRule]::new(
        $SystemSid,
        [System.Security.AccessControl.FileSystemRights]::FullControl,
        [System.Security.AccessControl.AccessControlType]::Allow
    )
)

[void]$FileAcl.AddAccessRule(
    [System.Security.AccessControl.FileSystemAccessRule]::new(
        $AdminsSid,
        [System.Security.AccessControl.FileSystemRights]::FullControl,
        [System.Security.AccessControl.AccessControlType]::Allow
    )
)

Set-Acl -Path $CredentialFile -AclObject $FileAcl

Write-Output "Archivo de credenciales guardado y protegido."
Write-Output "Ubicacion: $CredentialFile"
Write-Output "Permisos: SYSTEM y Administradores."