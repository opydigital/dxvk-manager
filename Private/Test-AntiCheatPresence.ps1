function Test-AntiCheatPresence {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath
    )

    $fp = Get-CompatDataFile -FileName 'fingerprints.json'
    $found = New-Object System.Collections.Generic.List[object]

    $entries = New-Object System.Collections.Generic.List[object]
    try {
        foreach ($e in [System.IO.Directory]::EnumerateFileSystemEntries($GamePath)) {
            [void]$entries.Add([PSCustomObject]@{ Name = [System.IO.Path]::GetFileName($e); FullName = $e })
        }
        foreach ($sub in [System.IO.Directory]::EnumerateDirectories($GamePath)) {
            $subName = [System.IO.Path]::GetFileName($sub)
            if ($subName -like '*_Data' -or $subName -in @('StreamingAssets', 'Resources', 'Content', 'Paks', '.compat', '.git')) { continue }
            foreach ($e2 in [System.IO.Directory]::EnumerateFileSystemEntries($sub)) {
                [void]$entries.Add([PSCustomObject]@{ Name = [System.IO.Path]::GetFileName($e2); FullName = $e2 })
            }
        }
    }
    catch {
        Write-Verbose ("Failed to scan anti-cheat entries in '{0}'." -f $GamePath)
    }

    foreach ($indicator in $fp.antiCheatIndicators) {
        foreach ($pat in $indicator.patterns) {
            $matched = $entries | Where-Object { $_.Name -like ("*{0}*" -f $pat) } | Select-Object -First 1
            if ($matched) {
                [void]$found.Add([PSCustomObject]@{
                    Name    = $indicator.name
                    Pattern = $pat
                    Path    = $matched.FullName
                })
                break
            }
        }
    }

    return [PSCustomObject]@{
        Detected   = ($found.Count -gt 0)
        Indicators = $found.ToArray()
    }
}
