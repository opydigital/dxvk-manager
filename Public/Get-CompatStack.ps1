function Get-CompatStack {
    <#
    .SYNOPSIS
        Exibe a stack de compatibilidade instalada para um jogo.
    .DESCRIPTION
        Le <GamePath>\.compat\install.json (schemaVersion 2) e retorna
        camadas instaladas, slots ocupados, launcher, quirks e medicoes A/B.
    .EXAMPLE
        Get-CompatStack -GamePath "C:\Games\MyGame"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath
    $manifest = Read-CompatManifest -GamePath $safeGamePath

    if (-not $manifest) {
        return [PSCustomObject]@{
            PSTypeName   = 'DXVKManager.CompatStack'
            GamePath     = $safeGamePath
            Installed    = $false
            SchemaVersion= $null
            TargetDir    = $null
            ExePath      = $null
            Architecture = $null
            Track        = $null
            Layers       = @()
            Slots        = @{}
            Launcher     = $null
            QuirksApplied= @()
            Measurements = @()
        }
    }

    return [PSCustomObject]@{
        PSTypeName    = 'DXVKManager.CompatStack'
        GamePath      = $manifest.gamePath
        Installed     = ($manifest.layers -and $manifest.layers.Count -gt 0)
        SchemaVersion = $manifest.schemaVersion
        TargetDir     = $manifest.targetDir
        ExePath       = $manifest.exePath
        Architecture  = $manifest.architecture
        Track         = $manifest.track
        Layers        = @($manifest.layers)
        Slots         = $manifest.slots
        Launcher      = $manifest.launcher
        QuirksApplied = @($manifest.quirksApplied)
        Measurements  = @($manifest.measurements)
        InstalledAt   = $manifest.installedAt
    }
}
