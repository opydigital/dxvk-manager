function Test-DxvkConfigOption {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Settings,

        [Parameter()]
        [string]$ReleaseConfPath
    )

    $validKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

    if (-not [string]::IsNullOrWhiteSpace($ReleaseConfPath) -and (Test-Path -LiteralPath $ReleaseConfPath -PathType Leaf)) {
        $lines = Get-Content -LiteralPath $ReleaseConfPath -Encoding UTF8
        foreach ($line in $lines) {
            if ($line -match '^\s*#?\s*((dxvk|d3d9|d3d10|d3d11|dxgi)\.[A-Za-z0-9_]+)\s*=') {
                [void]$validKeys.Add($Matches[1])
            }
        }
    }

    $accepted = [ordered]@{}
    $rejected = @()

    foreach ($k in $Settings.Keys) {
        if ($validKeys.Count -gt 0) {
            if ($validKeys.Contains($k)) {
                $accepted[$k] = $Settings[$k]
            }
            else {
                $rejected += $k
                Write-Warning ("Option '{0}' does not exist in release dxvk.conf and was ignored (V03)." -f $k)
            }
        }
        else {
            if ($k -match '^(dxvk|d3d9|d3d10|d3d11|dxgi)\.[A-Za-z0-9_]+$') {
                $accepted[$k] = $Settings[$k]
            }
            else {
                $rejected += $k
                Write-Warning ("Option '{0}' has invalid dxvk.conf format." -f $k)
            }
        }
    }

    return [PSCustomObject]@{
        Accepted = $accepted
        Rejected = $rejected
        ValidatedAgainstRelease = ($validKeys.Count -gt 0)
    }
}
