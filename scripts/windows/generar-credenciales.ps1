Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function New-GeoSocialSecurePassword {
    param(
        [ValidateRange(24, 128)]
        [int]$Length = 32
    )

    $Alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789"
    $MaxByte = 256 - (256 % $Alphabet.Length)

    $Rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()

    try {
        $Result = New-Object System.Text.StringBuilder

        while ($Result.Length -lt $Length) {
            $Bytes = New-Object byte[] 64
            $Rng.GetBytes($Bytes)

            foreach ($Byte in $Bytes) {
                if ($Byte -ge $MaxByte) {
                    continue
                }

                $Index = [int]($Byte % $Alphabet.Length)
                [void]$Result.Append($Alphabet[$Index])

                if ($Result.Length -eq $Length) {
                    break
                }
            }
        }

        return $Result.ToString()
    }
    finally {
        $Rng.Dispose()
    }
}

function New-GeoSocialSecret {
    param(
        [ValidateRange(32, 64)]
        [int]$ByteLength = 32
    )

    $Bytes = New-Object byte[] $ByteLength
    $Rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()

    try {
        $Rng.GetBytes($Bytes)
        return [System.BitConverter]::ToString($Bytes).Replace("-", "").ToLowerInvariant()
    }
    finally {
        $Rng.Dispose()
        [Array]::Clear($Bytes, 0, $Bytes.Length)
    }
}

function New-GeoSocialCredentials {
    return [PSCustomObject]@{
        PostgresPassword = New-GeoSocialSecurePassword -Length 40
        DatabasePassword = New-GeoSocialSecurePassword -Length 40
        AdminPassword    = New-GeoSocialSecurePassword -Length 40
        JwtSecret        = New-GeoSocialSecret -ByteLength 32
        AdminImportToken = New-GeoSocialSecret -ByteLength 32
    }
}