$ErrorActionPreference = "Stop"

# LocalMachine DPAPI allows the SYSTEM startup tasks to decrypt configuration
# after reboot. ProgramData ACLs remain restricted to SYSTEM and Administrators.
Add-Type -AssemblyName System.Security

function Protect-DpapiText([string]$Path, [string]$PlainText) {
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw "A destination path is required for protected FieldClimate configuration."
    }
    if ($null -eq $PlainText) {
        throw "Plain text cannot be null when protecting FieldClimate configuration."
    }

    $prefix = "FIELDCLIMATE-DPAPI-MACHINE-V1:"
    $entropy = [System.Text.Encoding]::UTF8.GetBytes("FieldClimate|LocalConfiguration|v1")
    $directory = Split-Path -Parent $Path
    if ($directory) {
        New-Item -ItemType Directory -Force -Path $directory | Out-Null
    }

    $plainBytes = [System.Text.Encoding]::UTF8.GetBytes($PlainText)
    $protectedBytes = $null
    try {
        $protectedBytes = [System.Security.Cryptography.ProtectedData]::Protect(
            $plainBytes,
            $entropy,
            [System.Security.Cryptography.DataProtectionScope]::LocalMachine
        )
        $encoded = $prefix + [Convert]::ToBase64String($protectedBytes)
        [System.IO.File]::WriteAllText($Path, $encoded, [System.Text.Encoding]::ASCII)
    }
    finally {
        if ($plainBytes) { [Array]::Clear($plainBytes, 0, $plainBytes.Length) }
        if ($protectedBytes) { [Array]::Clear($protectedBytes, 0, $protectedBytes.Length) }
        if ($entropy) { [Array]::Clear($entropy, 0, $entropy.Length) }
        $encoded = $null
    }
}

function Unprotect-DpapiText([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) {
        return $null
    }

    $prefix = "FIELDCLIMATE-DPAPI-MACHINE-V1:"
    $entropy = [System.Text.Encoding]::UTF8.GetBytes("FieldClimate|LocalConfiguration|v1")
    $encrypted = (Get-Content -Raw -LiteralPath $Path).Trim()
    try {
        if ($encrypted.StartsWith($prefix, [System.StringComparison]::Ordinal)) {
            $payload = $encrypted.Substring($prefix.Length)
            $protectedBytes = [Convert]::FromBase64String($payload)
            $plainBytes = $null
            try {
                $plainBytes = [System.Security.Cryptography.ProtectedData]::Unprotect(
                    $protectedBytes,
                    $entropy,
                    [System.Security.Cryptography.DataProtectionScope]::LocalMachine
                )
                return [System.Text.Encoding]::UTF8.GetString($plainBytes)
            }
            finally {
                if ($protectedBytes) { [Array]::Clear($protectedBytes, 0, $protectedBytes.Length) }
                if ($plainBytes) { [Array]::Clear($plainBytes, 0, $plainBytes.Length) }
            }
        }

        # Backward compatibility: installations made before machine-scoped DPAPI
        # used ConvertFrom-SecureString (CurrentUser scope). The elevated installer
        # can decrypt those files once, then rewrites them in machine-scoped format.
        $secure = ConvertTo-SecureString $encrypted
        $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
        try {
            return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
        }
        finally {
            [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
            $secure.Dispose()
        }
    }
    finally {
        if ($entropy) { [Array]::Clear($entropy, 0, $entropy.Length) }
    }
}
