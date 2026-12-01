function Remove-CompatPurgeArtifact {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [AllowNull()]
        [string[]]$Directories,

        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.List[string]]$RemovedList
    )

    $exactNames = @(
        'dxvk.conf',
        'OptiScaler.ini', 'OptiScaler.log',
        'fakenvapi.ini', 'fakenvapi.log',
        'dxwrapper.ini', 'dxwrapper.log',
        'DDrawCompat.ini', 'ddraw.ini', 'cnc-ddraw.log',
        'dgVoodoo.conf', 'dgVoodoo.log',
        'alsoft.ini', 'dsound.ini', 'dinputto8.log',
        'vkd3d-proton.cache', 'vkd3d-proton.cache.write'
    )
    $patterns = @(
        '*_dxgi.log', '*_d3d11.log', '*_d3d10core.log', '*_d3d9.log', '*_d3d8.log',
        '*.dxvk-cache', 'DDrawCompat*.log', 'dxwrapper-*.log'
    )

    $seenDirs = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($dir in $Directories) {
        if ([string]::IsNullOrWhiteSpace($dir)) { continue }
        $norm = $dir.TrimEnd('\', '/')
        if (-not $seenDirs.Add($norm)) { continue }
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) { continue }

        foreach ($exact in $exactNames) {
            $candPath = Join-Path -Path $dir -ChildPath $exact
            if ((Test-Path -LiteralPath $candPath -PathType Leaf) -and $PSCmdlet.ShouldProcess($candPath, 'Remover configuracao/log de wrapper')) {
                Remove-Item -LiteralPath $candPath -Force -ErrorAction SilentlyContinue
                [void]$RemovedList.Add($candPath)
            }
        }

        foreach ($pat in $patterns) {
            $matched = Get-ChildItem -LiteralPath $dir -Filter $pat -File -ErrorAction SilentlyContinue
            foreach ($mf in $matched) {
                if ((Test-Path -LiteralPath $mf.FullName -PathType Leaf) -and $PSCmdlet.ShouldProcess($mf.FullName, 'Remover log/cache de wrapper')) {
                    Remove-Item -LiteralPath $mf.FullName -Force -ErrorAction SilentlyContinue
                    [void]$RemovedList.Add($mf.FullName)
                }
            }
        }
    }
}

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
        [string]$TargetDir,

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
    $safeTargetDir = if (-not [string]::IsNullOrWhiteSpace($TargetDir)) {
        Test-SafeGamePath -GamePath $TargetDir -RequireWritable
    }
    else {
        $null
    }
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

        $removedNoManifest = New-Object System.Collections.Generic.List[string]
        if ($Purge) {
            Remove-CompatPurgeArtifact -Directories @($safeTargetDir, $safeGamePath) -RemovedList $removedNoManifest
        }
        if ($Purge -and (Test-Path -LiteralPath $compatDir) -and $PSCmdlet.ShouldProcess($compatDir, 'Remover pasta .compat')) {
            Remove-Item -LiteralPath $compatDir -Recurse -Force -ErrorAction SilentlyContinue
            [void]$removedNoManifest.Add($compatDir)
        }
        if ($Purge -and $safeTargetDir -and ($safeTargetDir -ine $safeGamePath)) {
            $targetCompat = Join-Path -Path $safeTargetDir -ChildPath '.compat'
            if ((Test-Path -LiteralPath $targetCompat) -and $PSCmdlet.ShouldProcess($targetCompat, 'Remover pasta .compat')) {
                Remove-Item -LiteralPath $targetCompat -Recurse -Force -ErrorAction SilentlyContinue
                [void]$removedNoManifest.Add($targetCompat)
            }
        }

        return [PSCustomObject]@{
            PSTypeName    = 'DXVKManager.UninstallResult'
            GamePath      = $safeGamePath
            Status        = 'CleanedWithForce'
            RemovedFiles  = $removedNoManifest.ToArray()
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
        if ($Purge) {
            Remove-CompatPurgeArtifact -Directories @($manifest.targetDir, $safeTargetDir, $safeGamePath) -RemovedList $removedFiles
        }
        elseif (-not $KeepConfig -and $manifest.targetDir) {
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
        if ($Purge -and $safeTargetDir -and ($safeTargetDir -ine $safeGamePath)) {
            $targetCompat = Join-Path -Path $safeTargetDir -ChildPath '.compat'
            if ((Test-Path -LiteralPath $targetCompat) -and $PSCmdlet.ShouldProcess($targetCompat, 'Purge completo de .compat')) {
                Remove-Item -LiteralPath $targetCompat -Recurse -Force -ErrorAction SilentlyContinue
            }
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
