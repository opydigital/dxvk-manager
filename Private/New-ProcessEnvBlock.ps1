function Get-ProcessEnvBlock {
    [CmdletBinding()]
    param(
        [Parameter()]
        [hashtable]$Env = @{},

        [Parameter()]
        [string[]]$CompatLayer = @()
    )

    $result = [ordered]@{}
    if ($Env) {
        foreach ($key in ($Env.Keys | Sort-Object)) {
            if ($null -ne $Env[$key] -and -not [string]::IsNullOrWhiteSpace([string]$Env[$key])) {
                $result[[string]$key] = [string]$Env[$key]
            }
        }
    }

    if ($CompatLayer -and $CompatLayer.Count -gt 0) {
        $joined = ($CompatLayer | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) -join ' '
        if (-not [string]::IsNullOrWhiteSpace($joined)) {
            $result['__COMPAT_LAYER'] = $joined
        }
    }

    return $result
}
