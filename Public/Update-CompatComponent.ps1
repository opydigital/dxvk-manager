function Update-CompatComponent {
    <#
    .SYNOPSIS
        Atualiza um componente instalado em um jogo preservando configuracoes e backups.
    .DESCRIPTION
        Le o manifesto atual, baixa a versao solicitada (ou mais recente) do componente
        e substitui apenas os binarios do componente sem perder dxvk.conf ou backups originais.
    .EXAMPLE
        Update-CompatComponent -GamePath "C:\Games\MyGame" -Component dxvk
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [string]$Component,

        [Parameter()]
        [string]$Version,

        [Parameter()]
        [string]$LocalPackage
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath -RequireWritable
    $manifest = Read-CompatManifest -GamePath $safeGamePath
    if (-not $manifest -or -not $manifest.layers -or $manifest.layers.Count -eq 0) {
        throw [System.InvalidOperationException]::new(("Nenhuma camada instalada encontrada em '{0}'." -f $safeGamePath))
    }

    $targetComp = if ($Component) { $Component } else { $manifest.layers[0].componentId }
    $existing = $manifest.layers | Where-Object { $_.componentId -eq $targetComp } | Select-Object -First 1
    if (-not $existing) {
        throw [System.ArgumentException]::new(("Componente '{0}' nao esta instalado neste jogo." -f $targetComp))
    }

    if ($PSCmdlet.ShouldProcess($safeGamePath, ("Atualizar componente '{0}'" -f $targetComp))) {
        $res = Install-CompatLayer -GamePath $safeGamePath -Component $targetComp -ExePath $manifest.exePath -Architecture $manifest.architecture -Version $Version -LocalPackage $LocalPackage -SlotConflict replace -NonInteractive -Force -BypassCache
        return [PSCustomObject]@{
            PSTypeName = 'DXVKManager.UpdateResult'
            GamePath   = $safeGamePath
            Component  = $targetComp
            Result     = $res
        }
    }

    return $null
}
