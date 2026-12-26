#Requires -Version 7.2
# Shared by the skills of this plugin. Dot-source it; it only defines a function.

function Invoke-Gh {
    param(
        [Parameter(Mandatory)]
        [string[]]$Arguments,

        [string]$InputText,

        [switch]$AllowNotFound
    )

    # gh writes UTF-8. Without this, Windows consoles garble emoji in label names.
    $encoding = [Console]::OutputEncoding
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    $OutputEncoding = [Text.UTF8Encoding]::new($false)
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        $all = if ($InputText) { $InputText | gh @Arguments 2>&1 } else { gh @Arguments 2>&1 }
        $exitCode = $LASTEXITCODE
    } finally {
        [Console]::OutputEncoding = $encoding
    }

    $errorText = ($all | Where-Object { $_ -is [Management.Automation.ErrorRecord] }) -join ' '
    if ($exitCode -ne 0) {
        if ($AllowNotFound -and $errorText -match 'HTTP 404') { return $null }
        throw "gh $($Arguments[0]) failed: $errorText"
    }

    $all | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] }
}
