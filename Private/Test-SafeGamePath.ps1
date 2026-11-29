function Test-SafeGamePath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [switch]$RequireWritable
    )

    if ([string]::IsNullOrWhiteSpace($GamePath)) {
        throw [System.ArgumentException]::new('Parameter -GamePath cannot be empty.')
    }

    $trimmed = $GamePath.Trim().Trim('"')
    $resolved = $null
    try {
        if (Test-Path -LiteralPath $trimmed) {
            $resolved = (Resolve-Path -LiteralPath $trimmed).ProviderPath
        }
        else {
            $resolved = [System.IO.Path]::GetFullPath($trimmed)
        }
    }
    catch {
        throw [System.ArgumentException]::new(("Invalid path in -GamePath: '{0}'." -f $GamePath))
    }

    $normalized = $resolved.TrimEnd('\', '/')
    if ($normalized -match '^[A-Za-z]:$') {
        throw [System.UnauthorizedAccessException]::new(("Operation blocked at drive root '{0}'." -f $resolved))
    }

    $blockedRoots = @()
    if ($env:SystemRoot) {
        $sysRoot = [System.IO.Path]::GetFullPath($env:SystemRoot).TrimEnd('\')
        $blockedRoots += $sysRoot
        $blockedRoots += (Join-Path -Path $sysRoot -ChildPath 'System32')
        $blockedRoots += (Join-Path -Path $sysRoot -ChildPath 'SysWOW64')
        $blockedRoots += (Join-Path -Path $sysRoot -ChildPath 'WinSxS')
    }
    $blockedRoots += 'C:\Windows'
    $blockedRoots += 'C:\Windows\System32'
    $blockedRoots += 'C:\Windows\SysWOW64'
    $blockedRoots += 'C:\Windows\WinSxS'

    foreach ($blocked in $blockedRoots) {
        if ([string]::IsNullOrWhiteSpace($blocked)) { continue }
        $bNorm = $blocked.TrimEnd('\')
        if ($normalized.Equals($bNorm, [System.StringComparison]::OrdinalIgnoreCase) -or
            $normalized.StartsWith(($bNorm + '\'), [System.StringComparison]::OrdinalIgnoreCase)) {
            throw [System.UnauthorizedAccessException]::new(("Protected system path is not allowed: '{0}'." -f $resolved))
        }
    }

    if (-not (Test-Path -LiteralPath $resolved -PathType Container)) {
        throw [System.IO.DirectoryNotFoundException]::new(("Game directory not found: '{0}'." -f $resolved))
    }

    if ($RequireWritable) {
        $probeFile = Join-Path -Path $resolved -ChildPath ('.dxvkmanager_write_probe_' + [guid]::NewGuid().ToString('N'))
        try {
            [System.IO.File]::WriteAllText($probeFile, 'ok')
            Remove-Item -LiteralPath $probeFile -Force -ErrorAction SilentlyContinue
        }
        catch {
            throw [System.UnauthorizedAccessException]::new(("No write permission in '{0}'. Run as administrator only if the game folder requires elevation." -f $resolved))
        }
    }

    return $resolved
}
