function Test-AntiCheatPresence {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath
    )

    $fp = Get-CompatDataFile -FileName 'fingerprints.json'
    $found = New-Object System.Collections.Generic.List[object]

    $items = Get-ChildItem -LiteralPath $GamePath -Recurse -Depth 3 -ErrorAction SilentlyContinue
    foreach ($indicator in $fp.antiCheatIndicators) {
        foreach ($pat in $indicator.patterns) {
            $matched = $items | Where-Object { $_.Name -like ("*{0}*" -f $pat) } | Select-Object -First 1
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
