function Test-CompatQuirkSchema {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        $QuirkObject
    )

    $allowedTopKeys = @(
        'schemaVersion', 'id', 'match', 'recommendedComponents',
        'preset', 'configOverrides', 'env', 'compatLayer',
        'affinityMask', 'warnings', 'references'
    )

    $forbiddenKeyPattern = 'script|command|exec|run|shell|postInstall|preLaunch|powershell|cmd'
    $forbiddenValuePattern = '\$\(|Invoke-Expression|\biex\b|Start-Process|cmd\.exe|powershell\.exe|pwsh'

    foreach ($prop in $QuirkObject.PSObject.Properties) {
        if ($allowedTopKeys -notcontains $prop.Name) {
            return [PSCustomObject]@{
                IsValid = $false
                Reason  = ("Disallowed field in quirk: '{0}'." -f $prop.Name)
            }
        }
        if ($prop.Name -match $forbiddenKeyPattern) {
            return [PSCustomObject]@{
                IsValid = $false
                Reason  = ("Potentially executable field rejected: '{0}'." -f $prop.Name)
            }
        }
    }

    $rawJson = $QuirkObject | ConvertTo-Json -Depth 8 -Compress
    if ($rawJson -match $forbiddenValuePattern) {
        return [PSCustomObject]@{
            IsValid = $false
            Reason  = 'Potentially executable payload detected in quirk.'
        }
    }

    if ([string]::IsNullOrWhiteSpace($QuirkObject.id) -or $null -eq $QuirkObject.match) {
        return [PSCustomObject]@{
            IsValid = $false
            Reason  = 'Quirk must define id and match.'
        }
    }

    return [PSCustomObject]@{
        IsValid = $true
        Reason  = $null
    }
}
