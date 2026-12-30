$ErrorActionPreference = "Stop"

# New runtime configuration uses machine-scoped DPAPI so Windows scheduled tasks
# running as LocalSystem can decrypt it after reboot without an interactive logon.
# File ACLs under ProgramData remain restricted to SYSTEM and Administrators.
Add-Type -AssemblyName System.Security

$script:FieldClimateDpapiPrefix = "FIELDCLIMATE-DPAPI-MACHINE-V1:"
$script:FieldClimateDpapiEntropy = [System.Text.Encoding]::UTF8.GetBytes(
    "FieldClimate|LocalConfiguration|v1"
)

function Protect-DpapiText([string]$Path, [string]$PlainText) {
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw "A destination path is required for protected FieldClimate configuration."
    }
    if ($null -eq $PlainText) {
        throw "Plain text cannot be null when protecting FieldClimate configuration."
    }

    $directory = Split-Path -Parent $Path
    if ($directory) {
        New-Item -ItemType Directory -Force -Path $directory | Out-Null
    }

    $plainBytes = [System.Text.Encoding]::UTF8.GetBytes($PlainText)
    $protectedBytes = $null
    try {
        $protectedBytes = [System.Security.Cryptography.ProtectedData]::Protect(
            $plainBytes,
            $script:FieldClimateDpapiEntropy,
            [System.Security.Cryptography.DataProtectionScope]::LocalMachine
        )
        $encoded = $script:FieldClimateDpapiPrefix + [Convert]::ToBase64String($protectedBytes)
        [System.IO.File]::WriteAllText($Path, $encoded, [System.Text.Encoding]::ASCII)
    }
    finally {
        if ($plainBytes) { [Array]::Clear($plainBytes, 0, $plainBytes.Length) }
        if ($protectedBytes) { [Array]::Clear($protectedBytes, 0, $protectedBytes.Length) }
        $encoded = $null
    }
}

function Unprotect-DpapiText([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) {
        return $null
    }

    $encrypted = (Get-Content -Raw -LiteralPath $Path).Trim()
    if ($encrypted.StartsWith($script:FieldClimateDpapiPrefix, [System.StringComparison]::Ordinal)) {
        $payload = $encrypted.Substring($script:FieldClimateDpapiPrefix.Length)
        $protectedBytes = [Convert]::FromBase64String($payload)
        $plainBytes = $null
        try {
            $plainBytes = [System.Security.Cryptography.ProtectedData]::Unprotect(
                $protectedBytes,
                $script:FieldClimateDpapiEntropy,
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
