function Uninstall-CompatLayer {
    <#
    .SYNOPSIS
        Remove camadas de compatibilidade instaladas e restaura o estado anterior.
    .DESCRIPTION
        Le .compat\install.json (schemaVersion 2), verifica SHA256 dos arquivos
        instalados, desfaz chains de slot na ordem inversa, restaura backups
        originais byte a byte e suporta -KeepConfig, -Purge e execucao idempotente.
    .EXAMPLE
        Uninstall-CompatLayer -GamePath "C:\Games\MyGame"
    .EXAMPLE
        Uninstall-CompatLayer -GamePath "C:\Games\MyGame" -Purge -Force
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [string[]]$Component = @(),

        [Parameter()]
        [switch]$KeepConfig,

        [Parameter()]
        [switch]$Purge,

        [Parameter()]
        [switch]$Force
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath -RequireWritable
    $manifest = Read-CompatManifest -GamePath $safeGamePath

    if (-not $manifest) {
        $compatDir = Join-Path -Path $safeGamePath -ChildPath '.compat'
        if (-not $Force) {
            $dlls = Get-GraphicDllInventory -GamePath $safeGamePath
            $wrappers = @($dlls | Where-Object { $_.Classification -ne 'original' })
            if ($wrappers.Count -gt 0) {
                Write-Warning 'No .compat\install.json manifest found. Detected wrapper files will not be removed without -Force.'
                return [PSCustomObject]@{
                    PSTypeName   = 'DXVKManager.UninstallResult'
                    GamePath     = $safeGamePath
                    Status       = 'NoManifestAborted'
                    RemovedFiles = @()
                    RestoredFiles= @()
                    Candidates   = $wrappers
                }
            }
            return [PSCustomObject]@{
                PSTypeName    = 'DXVKManager.UninstallResult'
                GamePath      = $safeGamePath
                Status        = 'AlreadyClean'
                RemovedFiles  = @()
                RestoredFiles = @()
            }
        }

        if ($Purge -and (Test-Path -LiteralPath $compatDir) -and $PSCmdlet.ShouldProcess($compatDir, 'Remover pasta .compat')) {
            Remove-Item -LiteralPath $compatDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        return [PSCustomObject]@{
            PSTypeName    = 'DXVKManager.UninstallResult'
            GamePath      = $safeGamePath
            Status        = 'CleanedWithForce'
            RemovedFiles  = @()
            RestoredFiles = @()
        }
    }

    $layers = @($manifest.layers)
    $targetLayers = if ($Component -and $Component.Count -gt 0) {
        @($layers | Where-Object { $Component -contains $_.componentId })
    }
    else {
        @($layers)
    }
    $targetLayers = @($targetLayers)

    $removedFiles = New-Object System.Collections.Generic.List[string]
    $restoredFiles = New-Object System.Collections.Generic.List[string]

    # Ordem inversa para desfazer chains corretamente
    for ($lIdx = $targetLayers.Count - 1; $lIdx -ge 0; $lIdx--) {
        $layer = $targetLayers[$lIdx]
        if (-not $PSCmdlet.ShouldProcess($safeGamePath, ("Remove layer '{0}'" -f $layer.componentId))) {
            continue
        }

        foreach ($f in @($layer.files)) {
            if (Test-Path -LiteralPath $f.path -PathType Leaf) {
                $currentSha = Get-FileSha256 -Path $f.path
                if ($f.sha256 -and ($currentSha -ne $f.sha256.ToLowerInvariant()) -and -not $Force) {
                    $ans = Read-Host ("File '{0}' was modified after installation (hash mismatch). Remove anyway? [Y/N]" -f $f.path)
                    if ($ans -notmatch '^(Y|y|S|s)$') {
                        continue
                    }
                }
                Remove-Item -LiteralPath $f.path -Force
                [void]$removedFiles.Add($f.path)
                if ($manifest.targetDir) {
                    $parentDir = Split-Path -Path $f.path -Parent
                    $normTarget = $manifest.targetDir.TrimEnd('\', '/')
                    $normParent = $parentDir.TrimEnd('\', '/')
                    if ($normParent -and ($normParent -ine $normTarget) -and $normParent.StartsWith($normTarget + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
                        $remaining = Get-ChildItem -LiteralPath $parentDir -Force -ErrorAction SilentlyContinue | Select-Object -First 1
                        if (-not $remaining) {
                            Remove-Item -LiteralPath $parentDir -Force -ErrorAction SilentlyContinue
                        }
                    }
                }
            }
        }

        # Restaurar backups desta camada na ordem inversa
        $baks = @($layer.backups)
        for ($bIdx = $baks.Count - 1; $bIdx -ge 0; $bIdx--) {
            $bak = $baks[$bIdx]
            if (Test-Path -LiteralPath $bak.backupPath -PathType Leaf) {
                $restored = Restore-CompatFile -BackupEntry $bak -GamePath $safeGamePath
                [void]$restoredFiles.Add($restored)
            }
        }

        if ($manifest.slots) {
            $slotPropsToRemove = @($manifest.slots.PSObject.Properties | Where-Object { $_.Value -and $_.Value.owner -eq $layer.componentId } | Select-Object -ExpandProperty Name)
            foreach ($spName in $slotPropsToRemove) {
                $manifest.slots.PSObject.Properties.Remove($spName)
            }
        }
    }

    $remainingLayers = @($layers | Where-Object { $targetLayers.componentId -notcontains $_.componentId })
    $manifest.layers = $remainingLayers
    $remainingLayerIds = @($remainingLayers | Select-Object -ExpandProperty componentId)
    if ($manifest.slots) {
        $orphanedSlots = @($manifest.slots.PSObject.Properties | Where-Object { -not $_.Value -or ($remainingLayerIds -notcontains $_.Value.owner) } | Select-Object -ExpandProperty Name)
        foreach ($osName in $orphanedSlots) {
            $manifest.slots.PSObject.Properties.Remove($osName)
        }
    }

    if ($remainingLayers.Count -eq 0) {
        if (-not $KeepConfig -and $manifest.targetDir) {
            $dxvkConf = Join-Path -Path $manifest.targetDir -ChildPath 'dxvk.conf'
            if (Test-Path -LiteralPath $dxvkConf -PathType Leaf) {
                Remove-Item -LiteralPath $dxvkConf -Force -ErrorAction SilentlyContinue
                [void]$removedFiles.Add($dxvkConf)
            }
        }

        $manifest.quirksApplied = @()
        $compatDir = Join-Path -Path $safeGamePath -ChildPath '.compat'

        if ($Purge -and (Test-Path -LiteralPath $compatDir) -and $PSCmdlet.ShouldProcess($compatDir, 'Purge completo de .compat')) {
            Remove-Item -LiteralPath $compatDir -Recurse -Force -ErrorAction SilentlyContinue
        }
        else {
            [void](Write-CompatManifest -GamePath $safeGamePath -Manifest $manifest)
        }
    }
    else {
        [void](Write-CompatManifest -GamePath $safeGamePath -Manifest $manifest)
    }

    return [PSCustomObject]@{
        PSTypeName    = 'DXVKManager.UninstallResult'
        GamePath      = $safeGamePath
        Status        = 'Uninstalled'
        RemovedFiles  = $removedFiles.ToArray()
        RestoredFiles = $restoredFiles.ToArray()
    }
}
