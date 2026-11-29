function Set-CompatQuirk {
    <#
    .SYNOPSIS
        Aplica um quirk declarativo validado ao perfil do jogo.
    .DESCRIPTION
        Valida o quirk por allowlist estrita (nunca executa codigo), mostra
        exatamente o que sera alterado, aplica config/env/compatLayer/affinity
        e registra em quirksApplied no manifesto v2.
    .EXAMPLE
        Set-CompatQuirk -GamePath "C:\Games\MyGame" -Id "example-game"
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [string]$Id,

        [Parameter()]
        [string]$QuirkFilePath,

        [Parameter()]
        [switch]$Force
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath -RequireWritable
    $qObj = $null

    if (-not [string]::IsNullOrWhiteSpace($QuirkFilePath)) {
        if (-not (Test-Path -LiteralPath $QuirkFilePath -PathType Leaf)) {
            throw [System.IO.FileNotFoundException]::new(("Arquivo de quirk nao encontrado: '{0}'." -f $QuirkFilePath))
        }
        $qObj = Get-Content -LiteralPath $QuirkFilePath -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    else {
        $matchesList = Get-CompatQuirk -GamePath $safeGamePath
        $picked = if ($Id) { $matchesList | Where-Object { $_.Id -eq $Id } | Select-Object -First 1 } else { $matchesList | Select-Object -First 1 }
        if ($picked) {
            $qObj = $picked.Quirk
        }
        elseif ($Id) {
            $directPath = Join-Path -Path (Join-Path -Path (Join-Path -Path $script:ModuleRoot -ChildPath 'Data') -ChildPath 'quirks') -ChildPath ("{0}.json" -f $Id)
            if (Test-Path -LiteralPath $directPath -PathType Leaf) {
                $qObj = Get-Content -LiteralPath $directPath -Raw -Encoding UTF8 | ConvertFrom-Json
            }
        }
    }

    if (-not $qObj) {
        throw [System.InvalidOperationException]::new(("Nenhum quirk aplicavel encontrado para '{0}'." -f $safeGamePath))
    }

    $validation = Test-CompatQuirkSchema -QuirkObject $qObj
    if (-not $validation.IsValid) {
        throw [System.Security.SecurityException]::new(("Quirk rejeitado por seguranca: {0}" -f $validation.Reason))
    }

    if (-not $Force) {
        $ans = Read-Host ("Aplicar quirk '{0}' em '{1}'? [S/N]" -f $qObj.id, $safeGamePath)
        if ($ans -notmatch '^(S|s|Y|y)$') {
            return $null
        }
    }

    if ($PSCmdlet.ShouldProcess($safeGamePath, ("Aplicar quirk '{0}'" -f $qObj.id))) {
        $cfgTable = ConvertTo-CompatHashtable -InputObject $qObj.configOverrides
        if ($qObj.preset -or $cfgTable.Count -gt 0) {
            [void](New-CompatConfig -GamePath $safeGamePath -Preset $qObj.preset -Settings $cfgTable)
        }

        $envTable = ConvertTo-CompatHashtable -InputObject $qObj.env
        $compatLayers = @($qObj.compatLayer)
        $affinityVal = if ($null -ne $qObj.affinityMask) { [int64]$qObj.affinityMask } else { $null }
        if ($envTable.Count -gt 0 -or $compatLayers.Count -gt 0 -or $null -ne $affinityVal) {
            [void](New-CompatLauncher -GamePath $safeGamePath -Env $envTable -CompatLayer $compatLayers -Affinity $affinityVal -NoLaunch)
        }

        $manifest = Read-CompatManifest -GamePath $safeGamePath
        if ($manifest) {
            $applied = @($manifest.quirksApplied | Where-Object { $_ -ne $qObj.id }) + @($qObj.id)
            $manifest.quirksApplied = $applied
            [void](Write-CompatManifest -GamePath $safeGamePath -Manifest $manifest)
        }

        return [PSCustomObject]@{
            PSTypeName  = 'DXVKManager.QuirkApplyResult'
            GamePath    = $safeGamePath
            QuirkId     = $qObj.id
            Applied     = $true
            Warnings    = @($qObj.warnings)
        }
    }

    return $null
}
