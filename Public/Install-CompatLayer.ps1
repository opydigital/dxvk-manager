function Select-DefaultComponentForApi {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Api,

        [Parameter(Mandatory = $true)]
        [string]$Track
    )

    $apiLower = $Api.ToLowerInvariant()
    switch ($Track) {
        'modern' {
            switch ($apiLower) {
                'd3d12' { return 'optiscaler' }
                'ddraw' { return 'dxwrapper' }
                'glide' { return 'dgvoodoo2' }
                default { return 'dxvk' }
            }
        }
        'legacy' {
            switch ($apiLower) {
                'd3d12' { return 'optiscaler' }
                'd3d8' { return 'd8vk' }
                'ddraw' { return 'dxwrapper' }
                'glide' { return 'dgvoodoo2' }
                default { return 'dxvk-legacy' }
            }
        }
        'novulkan' {
            switch ($apiLower) {
                'ddraw' { return 'dxwrapper' }
                'glide' { return 'nglide' }
                'd3d8' { return 'dgvoodoo2' }
                'd3d12' {
                    Invoke-CompatFailure -ExitCode 24 -Message 'DirectX 12 games on Windows should use the native D3D12 driver (or install optiscaler for x64 upscaling/FG).'
                }
                default { return 'wined3d-win' }
            }
        }
    }
    return 'dxvk'
}

function Install-CompatLayer {
    <#
    .SYNOPSIS
        Instala uma ou mais camadas de compatibilidade em um jogo de forma segura.
    .DESCRIPTION
        Executa validacao de caminho, gate anti-cheat, descoberta do executavel-alvo,
        capability probe GPU/Vulkan, resolucao de slots com deteccao de mod loaders,
        download/extracao em staging, backup, copia atomica, configuracao, launcher
        isolado e manifesto v2 com rollback automatico em falha.
    .EXAMPLE
        Install-CompatLayer -GamePath "C:\Games\MyGame" -Component dxvk
    .EXAMPLE
        Install-CompatLayer -GamePath "C:\Games\MyGame" -Component dxvk,dsoal -LocalPackage "C:\pkgs\dxvk.tar.gz"
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [string[]]$Component = @(),

        [Parameter()]
        [string]$TargetDir,

        [Parameter()]
        [string]$ExePath,

        [Parameter()]
        [ValidateSet('auto', 'd3d8', 'd3d9', 'd3d10', 'd3d11', 'd3d12', 'ddraw', 'glide')]
        [string]$Api = 'auto',

        [Parameter()]
        [ValidateSet('auto', 'modern', 'legacy', 'novulkan')]
        [string]$Track = 'auto',

        [Parameter()]
        [string]$Version,

        [Parameter()]
        [ValidateSet('auto', 'x32', 'x64')]
        [string]$Architecture = 'auto',

        [Parameter()]
        [hashtable]$Config = @{},

        [Parameter()]
        [hashtable]$Env = @{},

        [Parameter()]
        [string]$LocalPackage,

        [Parameter()]
        [ValidateSet('ask', 'replace', 'abort')]
        [string]$SlotConflict = 'ask',

        [Parameter()]
        [switch]$AllTargets,

        [Parameter()]
        [switch]$NonInteractive,

        [Parameter()]
        [switch]$ListOnly,

        [Parameter()]
        [switch]$IAcceptBanRisk,

        [Parameter()]
        [switch]$Force,

        [Parameter()]
        [string]$Preset,

        [Parameter()]
        [string]$Proxy,

        [Parameter()]
        [System.Management.Automation.PSCredential]$ProxyCredential,

        [Parameter()]
        [switch]$ProxyUseDefaultCredentials,

        [Parameter()]
        [switch]$BypassCache,

        [Parameter()]
        [ValidateSet('auto', 'dxgi.dll', 'winmm.dll', 'version.dll', 'dbghelp.dll', 'd3d12.dll', 'wininet.dll', 'winhttp.dll')]
        [string]$OptiScalerProxyDll = 'auto'
    )

    # 1. Validar GamePath, escrita e bloquear caminhos de sistema
    $safeGamePath = Test-SafeGamePath -GamePath $GamePath -RequireWritable:(-not $ListOnly)

    # 2. Anti-cheat gate
    $acCheck = Test-AntiCheatPresence -GamePath $safeGamePath
    if ($acCheck.Detected -and -not $IAcceptBanRisk) {
        $names = ($acCheck.Indicators | Select-Object -ExpandProperty Name) -join ', '
        Invoke-CompatFailure -ExitCode 29 -Message ("Anti-cheat detected ({0}). Installing graphics DLLs may trigger a ban. Pass -IAcceptBanRisk to accept the risk." -f $names) -GamePath $safeGamePath
    }

    # 3. Descoberta do alvo
    $discovery = Find-CompatGameTarget -GamePath $safeGamePath -ExePath $ExePath -AllTargets:$AllTargets -ListOnly:$ListOnly -NonInteractive:$NonInteractive
    $targets = @($discovery.SelectedTargets)
    if ($ListOnly) {
        return $discovery
    }

    if ($TargetDir) {
        $resolvedTargetDir = Test-SafeGamePath -GamePath $TargetDir -RequireWritable
        if ($targets.Count -gt 0) {
            $targets[0].TargetDir = $resolvedTargetDir
        }
    }

    if ($targets.Count -eq 0) {
        Invoke-CompatFailure -ExitCode 21 -Message 'Nenhum alvo selecionado para instalacao.' -GamePath $safeGamePath
    }

    # 4 & 5. Mandatory capability probe before choosing component
    $cap = Get-CompatCapability -Detailed
    if ($cap.IsSoftwareRasterizer) {
        Write-Warning 'Software Vulkan renderer detected; performance will be severely degraded.'
    }

    $catalog = Get-CompatComponent
    $installedSummary = New-Object System.Collections.Generic.List[object]

    foreach ($target in $targets) {
        $targetArch = if ($Architecture -ne 'auto') { $Architecture } else { $target.Architecture }
        if ($targetArch -eq 'ARM64') {
            Invoke-CompatFailure -ExitCode 23 -Message ("Executavel '{0}' e ARM64; nao suportado." -f $target.ExePath) -GamePath $safeGamePath
        }
        if ($targetArch -notin @('x32', 'x64')) {
            Invoke-CompatFailure -ExitCode 23 -Message ("Arquitetura desconhecida para '{0}'." -f $target.ExePath) -GamePath $safeGamePath
        }

        $detectedApis = @($target.DetectedGraphicApi)
        $effectiveApi = if ($Api -ne 'auto') { $Api } elseif ($detectedApis.Count -gt 0) { $detectedApis[0] } else { 'd3d11' }

        $trackInfo = Resolve-CompatTrack -Capability $cap -RequestedTrack $Track -Architecture $targetArch
        $dxvkVariant = if ($trackInfo.Track -eq 'legacy') { 'dxvk-legacy' } else { 'dxvk' }
        $expandedComponents = foreach ($cItem in @($Component)) {
            if ($cItem -ieq 'dxvk+optiscaler') {
                $dxvkVariant
                'optiscaler'
            }
            else {
                $cItem
            }
        }
        $selectedComponents = @($expandedComponents | Select-Object -Unique)
        if ($selectedComponents.Count -eq 0) {
            $selectedComponents = @(Select-DefaultComponentForApi -Api $effectiveApi -Track $trackInfo.Track)
        }

        if (($selectedComponents -contains 'optiscaler') -and $targetArch -ne 'x64') {
            Invoke-CompatFailure -ExitCode 23 -Message ("OptiScaler requires a 64-bit (x64) game executable; detected '{0}'." -f $targetArch) -GamePath $safeGamePath
        }

        $manifest = Read-CompatManifest -GamePath $safeGamePath
        $wantsDxvk = (($selectedComponents -contains 'dxvk') -or ($selectedComponents -contains 'dxvk-legacy'))
        $isDx12Game = ($detectedApis -contains 'd3d12') -or (Test-DirectoryDx12Indicator -DirectoryPath $target.TargetDir -GamePath $safeGamePath)
        if ($wantsDxvk -and $isDx12Game -and -not $Force) {
            Invoke-CompatFailure -ExitCode 24 -Message ("DirectX 12 game detected in '{0}'. DXVK only supports DirectX 8/9/10/11 and its dxgi.dll will crash DX12 games. Use 'optiscaler' alone for native DX12 upscaling/FG. Pass -Force to override." -f $target.TargetDir) -GamePath $safeGamePath
        }

        if (-not $manifest) {
            $manifest = [PSCustomObject]@{
                schemaVersion    = 2
                gamePath         = $safeGamePath
                targetDir        = $target.TargetDir
                exePath          = $target.ExePath
                architecture     = $targetArch
                api              = @($effectiveApi)
                discovery        = [PSCustomObject]@{
                    mode         = $discovery.Mode
                    confidence   = $discovery.Confidence
                    originalDlls = @($discovery.OriginalDlls | Select-Object -ExpandProperty RelativePath)
                    candidates   = @($discovery.Candidates | Select-Object RelativePath, Score, Architecture)
                }
                capability       = [PSCustomObject]@{
                    gpu              = if ($cap.ActiveAdapter) { $cap.ActiveAdapter.Name } else { 'unknown' }
                    vendorId         = if ($cap.ActiveAdapter) { $cap.ActiveAdapter.VendorId } else { $null }
                    deviceId         = if ($cap.ActiveAdapter) { $cap.ActiveAdapter.DeviceId } else { $null }
                    driver           = if ($cap.ActiveAdapter) { $cap.ActiveAdapter.DriverVersion } else { $null }
                    vulkanApiVersion = $cap.VulkanApiVersionMax
                    isSoftware       = $cap.IsSoftwareRasterizer
                    isHybrid         = $cap.IsHybrid
                    extensions       = @($cap.Extensions | Select-Object -First 25)
                }
                track            = $trackInfo.Track
                layers           = @()
                slots            = [PSCustomObject]@{}
                launcher         = $null
                quirksApplied    = @()
                measurements     = @()
                installerVersion = $script:ModuleVersion
                installedAt      = (Get-Date).ToUniversalTime().ToString('o')
            }
        }

        $backupsMade = New-Object System.Collections.Generic.List[object]
        $filesCopied = New-Object System.Collections.Generic.List[string]
        $stagingDirs = New-Object System.Collections.Generic.List[string]

        try {
            foreach ($compId in $selectedComponents) {
                $compEntry = $catalog | Where-Object { $_.id -eq $compId } | Select-Object -First 1
                if (-not $compEntry) {
                    throw [System.ArgumentException]::new(("Componente '{0}' nao encontrado no catalogo." -f $compId))
                }
                $compRaw = $compEntry.raw

                if ($compRaw.detectionOnly) {
                    throw [System.InvalidOperationException]::new(("Componente '{0}' e apenas para deteccao e nao pode ser instalado." -f $compId))
                }

                # Gate de capability por componente (Vulkan, extensoes, ARM64)
                [void](Resolve-CompatTrack -Capability $cap -RequestedComponent $compId -RequestedTrack $Track -Architecture $targetArch)

                # Gate for third-party / unofficial builds
                if (-not $compRaw.official -and -not $Force) {
                    if ($NonInteractive) {
                        Write-Warning ("Component '{0}' is an unofficial third-party build. Pass -Force to confirm in non-interactive mode." -f $compId)
                    }
                    else {
                        $confirmThird = Read-Host ("Component '{0}' is an unofficial third-party build ({1}). Continue? [Y/N]" -f $compId, $compRaw.sourceUrl)
                        if ($confirmThird -notmatch '^(Y|y|S|s)$') {
                            Invoke-CompatFailure -ExitCode 27 -Message ("Installation of '{0}' cancelled by user." -f $compId) -GamePath $safeGamePath
                        }
                    }
                }

                # Resolver asset (rede com retry/cache ou -LocalPackage)
                $netParams = @{}
                if ($Proxy) { $netParams['Proxy'] = $Proxy }
                if ($ProxyCredential) { $netParams['ProxyCredential'] = $ProxyCredential }
                if ($ProxyUseDefaultCredentials) { $netParams['ProxyUseDefaultCredentials'] = $true }
                if ($BypassCache) { $netParams['BypassCache'] = $true }

                $assetInfo = Get-ComponentAsset -Component $compRaw -Version $Version -LocalPackage $LocalPackage @netParams

                # Extrair em staging (nunca direto na pasta do jogo)
                $staging = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('dxvkmgr_stage_' + [guid]::NewGuid().ToString('N'))
                [void]$stagingDirs.Add($staging)

                $releaseConfPath = $null
                $sourceDllPaths = @()

                if ($assetInfo.LocalDir) {
                    $allLocalDlls = Get-ChildItem -LiteralPath $assetInfo.LocalDir -Filter '*.dll' -Recurse -File -ErrorAction SilentlyContinue
                    foreach ($ld in $allLocalDlls) {
                        $peLd = Get-PEArchitecture -Path $ld.FullName
                        if ($peLd.Architecture -eq $targetArch) {
                            $sourceDllPaths += $ld.FullName
                        }
                    }
                    $confFound = Get-ChildItem -LiteralPath $assetInfo.LocalDir -Filter 'dxvk.conf' -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($confFound) { $releaseConfPath = $confFound.FullName }
                }
                else {
                    $expanded = Expand-CompatArchive -ArchivePath $assetInfo.ArchivePath -DestinationDir $staging
                    $sourceDllPaths = @($expanded.DiscoveredDlls[$targetArch])
                    $confFound = $expanded.ConfigFiles | Where-Object { (Split-Path -Path $_ -Leaf) -eq 'dxvk.conf' } | Select-Object -First 1
                    if ($confFound) { $releaseConfPath = $confFound }
                }

                $allowedSlotsForArch = @($compRaw.slots.$targetArch)
                $installPlan = New-Object System.Collections.Generic.List[object]
                $companionPlan = New-Object System.Collections.Generic.List[object]

                if ($compId -eq 'optiscaler') {
                    if ($targetArch -ne 'x64') {
                        Invoke-CompatFailure -ExitCode 23 -Message ("OptiScaler requires a 64-bit (x64) game executable; detected '{0}'." -f $targetArch) -GamePath $safeGamePath
                    }

                    $chosenProxy = $OptiScalerProxyDll.ToLowerInvariant()
                    if ($chosenProxy -eq 'auto') {
                        $dxgiPath = Join-Path -Path $target.TargetDir -ChildPath 'dxgi.dll'
                        $dxvkCoInstalled = ($selectedComponents | Where-Object { $_ -in @('dxvk', 'dxvk-legacy', 'd8vk') }).Count -gt 0 -or
                            ($manifest.layers | Where-Object { $_.componentId -in @('dxvk', 'dxvk-legacy', 'd8vk') }).Count -gt 0 -or
                            (Test-Path -LiteralPath $dxgiPath -PathType Leaf)
                        if ($dxvkCoInstalled) {
                            $winmmPath = Join-Path -Path $target.TargetDir -ChildPath 'winmm.dll'
                            $chosenProxy = if (Test-Path -LiteralPath $winmmPath -PathType Leaf) { 'version.dll' } else { 'winmm.dll' }
                            Write-Warning ("DXVK/wrapper detected on dxgi.dll; installing OptiScaler in combined mode as '{0}'." -f $chosenProxy)
                        }
                        else {
                            $chosenProxy = 'dxgi.dll'
                        }
                    }

                    $optiSrc = $sourceDllPaths | Where-Object { (Split-Path -Path $_ -Leaf) -ieq 'OptiScaler.dll' } | Select-Object -First 1
                    if (-not $optiSrc) {
                        $optiSrc = $sourceDllPaths | Where-Object { (Split-Path -Path $_ -Leaf) -ieq $chosenProxy } | Select-Object -First 1
                    }
                    if (-not $optiSrc) {
                        $optiSrc = $sourceDllPaths | Select-Object -First 1
                    }
                    if (-not $optiSrc) {
                        throw [System.InvalidOperationException]::new(("Nenhuma DLL compativel com arquitetura '{0}' encontrada no pacote de '{1}'." -f $targetArch, $compId))
                    }
                    [void]$installPlan.Add([PSCustomObject]@{ SourcePath = $optiSrc; TargetSlot = $chosenProxy })

                    $optiRootDir = Split-Path -Path $optiSrc -Parent
                    $reservedRootSlots = @('dxgi.dll', 'd3d8.dll', 'd3d9.dll', 'd3d10core.dll', 'd3d11.dll', 'd3d12.dll', 'winmm.dll', 'version.dll', 'dbghelp.dll', 'wininet.dll', 'winhttp.dll', $chosenProxy)
                    $allOptiFiles = Get-ChildItem -LiteralPath $optiRootDir -Recurse -File -ErrorAction SilentlyContinue
                    foreach ($of in $allOptiFiles) {
                        $relPath = $of.FullName.Substring($optiRootDir.Length).TrimStart('\', '/')
                        if ([string]::IsNullOrWhiteSpace($relPath) -or ($relPath -match '^(?i)Licenses[\\/]')) {
                            continue
                        }
                        $isCompanionDll = ($of.Extension -ieq '.dll' -and $of.Name -ine 'OptiScaler.dll')
                        $isCompanionIni = ($of.Name -ieq 'fakenvapi.ini')
                        if (-not $isCompanionDll -and -not $isCompanionIni) {
                            continue
                        }
                        $hasSubdir = ($relPath.IndexOf('\') -ge 0 -or $relPath.IndexOf('/') -ge 0)
                        if (-not $hasSubdir -and ($reservedRootSlots -contains $of.Name.ToLowerInvariant())) {
                            continue
                        }
                        [void]$companionPlan.Add([PSCustomObject]@{
                            SourcePath   = $of.FullName
                            RelativePath = $relPath
                        })
                    }
                }
                else {
                    if ($compId -eq 'dgvoodoo2') {
                        $dgvSearchDir = if ($assetInfo.LocalDir) { $assetInfo.LocalDir } else { $staging }
                        $dgvFiltered = @()
                        foreach ($sp in $sourceDllPaths) {
                            $relSp = if ($sp.StartsWith($dgvSearchDir, [System.StringComparison]::OrdinalIgnoreCase)) {
                                $sp.Substring($dgvSearchDir.Length).TrimStart('\', '/')
                            }
                            else {
                                $sp
                            }
                            if ($relSp -notmatch '(?i)(^|[\\/])(arm64[^\\/]*|napalm)([\\/]|$)') {
                                $dgvFiltered += $sp
                            }
                        }
                        $archDirPattern = if ($targetArch -eq 'x32') { '(?i)(^|[\\/])x86([\\/]|$)' } else { '(?i)(^|[\\/])x64([\\/]|$)' }
                        $archMatches = @($dgvFiltered | Where-Object {
                            $r = if ($_.StartsWith($dgvSearchDir, [System.StringComparison]::OrdinalIgnoreCase)) {
                                $_.Substring($dgvSearchDir.Length).TrimStart('\', '/')
                            }
                            else {
                                $_
                            }
                            $r -match $archDirPattern
                        })
                        $dgvCandidates = if ($archMatches.Count -gt 0) { $archMatches } else { $dgvFiltered }
                        $seenSlots = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
                        foreach ($sp in $dgvCandidates) {
                            $leaf = (Split-Path -Path $sp -Leaf).ToLowerInvariant()
                            if (($allowedSlotsForArch.Count -eq 0 -or ($allowedSlotsForArch -contains $leaf)) -and $seenSlots.Add($leaf)) {
                                [void]$installPlan.Add([PSCustomObject]@{ SourcePath = $sp; TargetSlot = $leaf })
                            }
                        }
                        $dgvConf = Get-ChildItem -LiteralPath $dgvSearchDir -Filter 'dgVoodoo.conf' -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1
                        if ($dgvConf) {
                            [void]$companionPlan.Add([PSCustomObject]@{
                                SourcePath   = $dgvConf.FullName
                                RelativePath = 'dgVoodoo.conf'
                            })
                        }
                    }
                    else {
                        foreach ($sp in $sourceDllPaths) {
                            $leaf = (Split-Path -Path $sp -Leaf).ToLowerInvariant()
                            if ($allowedSlotsForArch.Count -eq 0 -or ($allowedSlotsForArch -contains $leaf)) {
                                [void]$installPlan.Add([PSCustomObject]@{ SourcePath = $sp; TargetSlot = $leaf })
                            }
                        }
                        if ($compId -eq 'dxwrapper') {
                            $dxwSearchDir = if ($assetInfo.LocalDir) { $assetInfo.LocalDir } else { $staging }
                            $dxwIni = Get-ChildItem -LiteralPath $dxwSearchDir -Filter 'dxwrapper.ini' -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1
                            if ($dxwIni) {
                                [void]$companionPlan.Add([PSCustomObject]@{
                                    SourcePath   = $dxwIni.FullName
                                    RelativePath = 'dxwrapper.ini'
                                })
                            }
                        }
                    }
                    if ($installPlan.Count -eq 0) {
                        throw [System.InvalidOperationException]::new(("Nenhuma DLL compativel com arquitetura '{0}' encontrada no pacote de '{1}'." -f $targetArch, $compId))
                    }
                }

                $slotNames = @($installPlan | ForEach-Object { $_.TargetSlot } | Select-Object -Unique)
                $slotResolutions = Resolve-CompatSlot -TargetDir $target.TargetDir -RequiredSlots $slotNames -NewComponentId $compId -SlotConflict $SlotConflict -NonInteractive:$NonInteractive -Force:$Force

                if (-not $PSCmdlet.ShouldProcess($target.TargetDir, ("Instalar {0} ({1})" -f $compId, $targetArch))) {
                    continue
                }

                $layerFiles = New-Object System.Collections.Generic.List[object]
                $layerBackups = New-Object System.Collections.Generic.List[object]

                foreach ($planItem in $installPlan) {
                    $srcDll = $planItem.SourcePath
                    $slotLeaf = $planItem.TargetSlot
                    $res = $slotResolutions | Where-Object { $_.Slot -eq $slotLeaf } | Select-Object -First 1
                    $destDll = Join-Path -Path $target.TargetDir -ChildPath $slotLeaf

                    if ($res -and $res.Occupied -and ($res.Action -in @('replace', 'update'))) {
                        $bak = Backup-CompatFile -SourcePath $destDll -GamePath $safeGamePath -PreviousOwner $res.CurrentOwner
                        if ($bak) {
                            [void]$backupsMade.Add($bak)
                            [void]$layerBackups.Add($bak)
                        }
                    }

                    $copiedSha = Copy-CompatFileAtomic -SourcePath $srcDll -DestinationPath $destDll
                    [void]$filesCopied.Add($destDll)

                    [void]$layerFiles.Add([PSCustomObject]@{
                        slot   = $slotLeaf
                        path   = $destDll
                        sha256 = $copiedSha
                    })

                    # Verificar integridade pos-copia
                    $verifySha = Get-FileSha256 -Path $destDll
                    if ($verifySha -ne $copiedSha) {
                        Invoke-CompatFailure -ExitCode 25 -Message ("Falha de integridade pos-copia em '{0}'." -f $destDll) -GamePath $safeGamePath
                    }

                    # Atualizar mapa de slots no manifesto
                    $prevOwner = if ($res -and $res.Occupied) { $res.CurrentOwner } else { $null }
                    $chainArr = if ($res -and $res.Action -eq 'chain' -and $res.ChainInfo) { @($res.ChainInfo.outerComponent, $res.ChainInfo.innerComponent) } else { @() }
                    $slotRecord = [PSCustomObject]@{
                        owner         = $compId
                        previousOwner = $prevOwner
                        chain         = $chainArr
                    }
                    $manifest.slots | Add-Member -MemberType NoteProperty -Name $slotLeaf -Value $slotRecord -Force
                }

                foreach ($compItem in $companionPlan) {
                    $destComp = Join-Path -Path $target.TargetDir -ChildPath $compItem.RelativePath
                    if (Test-Path -LiteralPath $destComp -PathType Leaf) {
                        $bak = Backup-CompatFile -SourcePath $destComp -GamePath $safeGamePath -PreviousOwner 'existing'
                        if ($bak) {
                            [void]$backupsMade.Add($bak)
                            [void]$layerBackups.Add($bak)
                        }
                    }

                    $copiedSha = Copy-CompatFileAtomic -SourcePath $compItem.SourcePath -DestinationPath $destComp
                    [void]$filesCopied.Add($destComp)

                    $verifySha = Get-FileSha256 -Path $destComp
                    if ($verifySha -ne $copiedSha) {
                        Invoke-CompatFailure -ExitCode 25 -Message ("Falha de integridade pos-copia em '{0}'." -f $destComp) -GamePath $safeGamePath
                    }

                    [void]$layerFiles.Add([PSCustomObject]@{
                        slot   = $compItem.RelativePath
                        path   = $destComp
                        sha256 = $copiedSha
                    })
                }

                # Config
                $configApplied = @{}
                if (($Config -and $Config.Count -gt 0) -or $Preset) {
                    if ($compRaw.configModel -eq 'file' -and ($compId -in @('dxvk', 'dxvk-legacy', 'd8vk', 'optiscaler'))) {
                        $cfgRes = New-CompatConfig -GamePath $safeGamePath -Component $compId -Preset $Preset -Settings $Config -TargetDir $target.TargetDir -ReleaseConfPath $releaseConfPath
                        if ($cfgRes) { $configApplied = $cfgRes.Applied }
                    }
                }

                $newLayer = [PSCustomObject]@{
                    componentId = $compId
                    version     = $assetInfo.Version
                    source      = $assetInfo.Source
                    license     = $compRaw.license
                    files       = $layerFiles.ToArray()
                    backups     = $layerBackups.ToArray()
                    env         = $Env
                    config      = $configApplied
                    installedAt = (Get-Date).ToUniversalTime().ToString('o')
                }

                $existingLayers = @($manifest.layers | Where-Object { $_.componentId -ne $compId })
                $manifest.layers = @($existingLayers) + @($newLayer)
            }

            if ($PSCmdlet.ShouldProcess($safeGamePath, 'Gerar launcher isolado e gravar manifesto v2')) {
                $launcherRes = New-CompatLauncher -GamePath $safeGamePath -Env $Env -ExePath $target.ExePath -NoLaunch
                $manifest.launcher = [PSCustomObject]@{
                    path        = $launcherRes.CmdPath
                    ps1Path     = $launcherRes.Ps1Path
                    env         = $launcherRes.Env
                    compatLayer = $launcherRes.CompatLayer
                    affinity    = $launcherRes.Affinity
                    priority    = $launcherRes.Priority
                }
                [void](Write-CompatManifest -GamePath $safeGamePath -Manifest $manifest)
                Write-CompatLog -Level 'INFO' -Message ("Instalacao concluida em '{0}' ({1})." -f $target.TargetDir, ($selectedComponents -join ', ')) -GamePath $safeGamePath
            }

            [void]$installedSummary.Add([PSCustomObject]@{
                PSTypeName       = 'DXVKManager.InstallResult'
                GamePath         = $safeGamePath
                TargetDir        = $target.TargetDir
                ExePath          = $target.ExePath
                Architecture     = $targetArch
                Track            = $trackInfo.Track
                Components       = $selectedComponents
                BackupsCount     = $backupsMade.Count
                UninstallCommand = ("Uninstall-CompatLayer -GamePath `"{0}`"" -f $safeGamePath)
                BenchmarkHint    = ("Measure-CompatPerformance -GamePath `"{0}`" -Mode compare" -f $safeGamePath)
            })
        }
        catch {
            # Rollback automatico completo entre backup/copia/manifesto
            Write-Warning ("Erro durante instalacao; iniciando rollback automatico: {0}" -f $_.Exception.Message)
            foreach ($copied in $filesCopied) {
                if (Test-Path -LiteralPath $copied -PathType Leaf) {
                    Remove-Item -LiteralPath $copied -Force -ErrorAction SilentlyContinue
                }
            }
            for ($bIdx = $backupsMade.Count - 1; $bIdx -ge 0; $bIdx--) {
                try {
                    [void](Restore-CompatFile -BackupEntry $backupsMade[$bIdx] -GamePath $safeGamePath)
                }
                catch {
                    Write-Verbose ("Falha no rollback do backup '{0}'." -f $backupsMade[$bIdx].backupPath)
                }
            }
            throw
        }
        finally {
            foreach ($sd in $stagingDirs) {
                if (Test-Path -LiteralPath $sd) {
                    Remove-Item -LiteralPath $sd -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }

    if ($installedSummary.Count -eq 1) { return $installedSummary[0] }
    return $installedSummary.ToArray()
}
