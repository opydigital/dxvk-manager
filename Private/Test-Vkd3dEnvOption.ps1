function Test-Vkd3dEnvOption {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Env
    )

    $catalog = Get-CompatDataFile -FileName 'components.json'
    $vkd3d = $catalog.components | Where-Object { $_.id -eq 'vkd3d-proton' } | Select-Object -First 1
    $allowed = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    if ($vkd3d -and $vkd3d.envVars) {
        foreach ($v in $vkd3d.envVars) { [void]$allowed.Add($v) }
    }

    $accepted = [ordered]@{}
    $unknown = @()
    foreach ($k in $Env.Keys) {
        if ($k -like 'VKD3D_*' -and $allowed.Count -gt 0 -and -not $allowed.Contains($k)) {
            $unknown += $k
            Write-Warning ("Variable '{0}' is not in the verified VKD3D-Proton list (V04)." -f $k)
        }
        else {
            $accepted[$k] = $Env[$k]
        }
    }

    return [PSCustomObject]@{
        Accepted = $accepted
        Unknown  = $unknown
    }
}
