function Get-FileSha256 {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw [System.IO.FileNotFoundException]::new(("File not found for SHA256 hash: '{0}'." -f $Path))
    }

    $hashResult = Get-FileHash -LiteralPath $Path -Algorithm SHA256
    return $hashResult.Hash.ToLowerInvariant()
}
