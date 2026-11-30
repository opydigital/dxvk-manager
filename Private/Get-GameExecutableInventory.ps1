function Get-StoreSuggestedExePath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath
    )

    $suggested = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

    # Epic .egstore / .item manifests
    $itemFiles = Get-ChildItem -LiteralPath $GamePath -Filter '*.item' -Recurse -Depth 2 -File -ErrorAction SilentlyContinue
    foreach ($it in $itemFiles) {
        try {
            $json = Get-Content -LiteralPath $it.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($json.LaunchExecutable) {
                $cand = Join-Path -Path $GamePath -ChildPath $json.LaunchExecutable
                if (Test-Path -LiteralPath $cand -PathType Leaf) {
                    [void]$suggested.Add((Resolve-Path -LiteralPath $cand).ProviderPath)
                }
            }
        }
        catch {
            Write-Verbose ("Falha ao ler manifesto Epic '{0}'." -f $it.FullName)
        }
    }

    return $suggested
}

function Get-RunningProcessModulesInGamePath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath
    )

    $matchedExes = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $normGame = $GamePath.TrimEnd('\') + '\'

    try {
        $procs = Get-Process -ErrorAction SilentlyContinue
        foreach ($p in $procs) {
            try {
                $exe = $p.MainModule.FileName
                if ($exe -and $exe.StartsWith($normGame, [System.StringComparison]::OrdinalIgnoreCase)) {
                    [void]$matchedExes.Add($exe)
                }
            }
            catch {
                # Acesso negado ou processo protegido apenas reduz confianca
                Write-Verbose 'Processo inacessivel durante inspecao.'
            }
        }
    }
    catch {
        Write-Verbose 'Falha ao enumerar processos.'
    }

    return $matchedExes
}

function Test-DirectoryDx12Indicator {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$DirectoryPath,

        [Parameter()]
        [string]$GamePath
    )

    $dx12RelativeIndicators = @(
        'D3D12\D3D12Core.dll',
        'D3D12Core.dll',
        'amd_fidelityfx_dx12.dll',
        'ffx_backend_dx12_x64.dll',
        'ffx_fsr2_api_dx12_x64.dll',
        'sl.interposer.dll',
        'nvngx_dlssg.dll'
    )

    $optiOnlyPaths = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $manifestRoot = if (-not [string]::IsNullOrWhiteSpace($GamePath)) { $GamePath } else { $DirectoryPath }
    $manifest = Read-CompatManifest -GamePath $manifestRoot
    if ($manifest -and $manifest.layers) {
        $optiLayer = $manifest.layers | Where-Object { $_.componentId -eq 'optiscaler' } | Select-Object -First 1
        if ($optiLayer) {
            $backedUpOrig = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($b in @($optiLayer.backups)) {
                if ($b.originalPath) { [void]$backedUpOrig.Add([string]$b.originalPath) }
            }
            foreach ($lf in @($optiLayer.files)) {
                if ($lf.path -and -not $backedUpOrig.Contains([string]$lf.path)) {
                    [void]$optiOnlyPaths.Add([string]$lf.path)
                }
            }
        }
    }

    foreach ($rel in $dx12RelativeIndicators) {
        $full = Join-Path -Path $DirectoryPath -ChildPath $rel
        if ((Test-Path -LiteralPath $full -PathType Leaf) -and -not $optiOnlyPaths.Contains($full)) {
            return $true
        }
    }

    return $false
}

function Get-GameExecutableInventory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [switch]$Deep,

        [Parameter()]
        [int]$MaxDepth = 5,

        [Parameter()]
        [switch]$FromRunningProcess,

        [Parameter()]
        [object[]]$DllInventory = @()
    )

    $fp = Get-CompatDataFile -FileName 'fingerprints.json'
    $scoring = Get-CompatDataFile -FileName 'scoring.json'
    $weights = $scoring.weights

    $ignoredDirs = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($ig in $fp.ignoredDirectories) { [void]$ignoredDirs.Add($ig) }

    $exeList = New-Object System.Collections.Generic.List[System.IO.FileInfo]
    $seenPaths = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $dirsChecked = 0

    if (-not $Deep) {
        foreach ($relSub in $fp.fastPathDirectories) {
            $dirPath = if ($relSub -eq '.') { $GamePath } else { Join-Path -Path $GamePath -ChildPath $relSub }
            if (Test-Path -LiteralPath $dirPath -PathType Container) {
                $dirsChecked++
                $found = Get-ChildItem -LiteralPath $dirPath -Filter '*.exe' -File -ErrorAction SilentlyContinue
                foreach ($f in $found) {
                    if ($seenPaths.Add($f.FullName)) {
                        [void]$exeList.Add($f)
                    }
                }
            }
        }
    }

    if ($Deep -or $exeList.Count -eq 0) {
        foreach ($assetDir in @('StreamingAssets', 'Resources', 'Content', 'Paks', 'Movies', 'Audio', 'Textures', 'Managed')) {
            [void]$ignoredDirs.Add($assetDir)
        }
        $queue = New-Object 'System.Collections.Generic.Queue[object]'
        $queue.Enqueue([PSCustomObject]@{ Path = $GamePath; Depth = 0 })
        while ($queue.Count -gt 0) {
            $node = $queue.Dequeue()
            $dirsChecked++
            try {
                foreach ($fPath in [System.IO.Directory]::EnumerateFiles($node.Path, '*.exe')) {
                    if ($seenPaths.Add($fPath)) {
                        [void]$exeList.Add((Get-Item -LiteralPath $fPath))
                    }
                }
            }
            catch {
                Write-Verbose ("Failed to enumerate EXEs in '{0}'." -f $node.Path)
            }

            if ($node.Depth -lt $MaxDepth) {
                try {
                    foreach ($subDir in [System.IO.Directory]::EnumerateDirectories($node.Path)) {
                        $dirName = [System.IO.Path]::GetFileName($subDir)
                        if (-not $ignoredDirs.Contains($dirName) -and $dirName -notlike '*_Data') {
                            $queue.Enqueue([PSCustomObject]@{ Path = $subDir; Depth = ($node.Depth + 1) })
                        }
                    }
                }
                catch {
                    Write-Verbose ("Failed to enumerate subdirectories in '{0}'." -f $node.Path)
                }
            }
        }
    }

    if ($exeList.Count -eq 0) {
        return [PSCustomObject]@{
            Candidates         = @()
            DirectoriesChecked = $dirsChecked
        }
    }

    $maxSize = ($exeList | Measure-Object -Property Length -Maximum).Maximum
    $storeHints = Get-StoreSuggestedExePath -GamePath $GamePath
    $runningHints = if ($FromRunningProcess) { Get-RunningProcessModulesInGamePath -GamePath $GamePath } else { New-Object 'System.Collections.Generic.HashSet[string]' }

    $gameFolderName = Split-Path -Path $GamePath -Leaf
    $hasLargerSubfolderExe = ($null -ne ($exeList | Where-Object { $_.DirectoryName -ne $GamePath.TrimEnd('\') -and $_.Length -ge ($maxSize * 0.5) } | Select-Object -First 1))

    $candidates = New-Object System.Collections.Generic.List[object]

    foreach ($exe in $exeList) {
        $pe = Get-PEArchitecture -Path $exe.FullName -IncludeImports
        $detectedApis = @($pe.DetectedGraphicApi)
        if (($detectedApis -notcontains 'd3d12') -and (Test-DirectoryDx12Indicator -DirectoryPath $exe.DirectoryName -GamePath $GamePath)) {
            $detectedApis = @('d3d12') + $detectedApis
        }
        $vi = $null
        try { $vi = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($exe.FullName) } catch { $vi = $null }

        $prodName = if ($vi -and $vi.ProductName) { $vi.ProductName } else { '' }
        $fileDesc = if ($vi -and $vi.FileDescription) { $vi.FileDescription } else { '' }
        $companyName = if ($vi -and $vi.CompanyName) { $vi.CompanyName } else { '' }
        $origName = if ($vi -and $vi.OriginalFilename) { $vi.OriginalFilename } else { '' }

        $dirDlls = @($DllInventory | Where-Object { $_.DirectoryName -eq $exe.DirectoryName })
        $hasOriginalDll = (@($dirDlls | Where-Object { $_.Classification -eq 'original' -and $_.IsGraphicDll }).Count -gt 0)
        $hasWrapperDll = (@($dirDlls | Where-Object { $_.Classification -eq 'wrapper' -and $_.IsGraphicDll }).Count -gt 0)

        $engineDetected = $null
        foreach ($eng in $fp.engines) {
            foreach ($fpat in $eng.files) {
                if (Get-ChildItem -LiteralPath $exe.DirectoryName -Filter $fpat -File -ErrorAction SilentlyContinue | Select-Object -First 1) {
                    $engineDetected = $eng.name
                    break
                }
            }
            if ($engineDetected) { break }
            foreach ($dpat in $eng.dirPatterns) {
                $targetCheck = Join-Path -Path $exe.DirectoryName -ChildPath $dpat
                if (Get-Item -Path $targetCheck -ErrorAction SilentlyContinue | Select-Object -First 1) {
                    $engineDetected = $eng.name
                    break
                }
            }
            if ($engineDetected) { break }
        }

        $score = 0
        $reasons = @()

        if ($hasOriginalDll) { $score += $weights.originalGraphicDllInDir; $reasons += '+DLL_original' }
        if ($detectedApis.Count -gt 0) { $score += $weights.exeImportsGraphicApi; $reasons += '+Imports_API' }
        if ($null -ne $runningHints -and $runningHints.Contains($exe.FullName)) { $score += $weights.runningProcessMatchesExe; $reasons += '+RunningProcess' }
        if ($engineDetected) { $score += $weights.engineRuntimeAdjacent; $reasons += "+Engine($engineDetected)" }
        if ($null -ne $storeHints -and $storeHints.Contains($exe.FullName)) { $score += $weights.storeMetadataPointsToExe; $reasons += '+StoreMetadata' }
        if ($hasWrapperDll) { $score += $weights.wrapperDllInDir; $reasons += '+WrapperPresent' }

        $dirLeaf = Split-Path -Path $exe.DirectoryName -Leaf
        if ($dirLeaf -match '^(bin|Binaries|Win32|Win64|game|x64|x86|system)$') {
            $score += $weights.preferredSubdirName
            $reasons += '+PreferredDir'
        }
        if ($exe.Length -eq $maxSize -and $maxSize -gt 0) {
            $score += $weights.largestExeInSet
            $reasons += '+LargestExe'
        }
        if ($gameFolderName -and (($prodName -like "*$gameFolderName*") -or ($fileDesc -like "*$gameFolderName*"))) {
            $score += $weights.productNameMatchesFolder
            $reasons += '+NameMatchesFolder'
        }

        $isAux = $false
        foreach ($auxPat in $fp.auxiliaryExePatterns) {
            if ($exe.BaseName -match $auxPat) {
                $isAux = $true
                break
            }
        }
        if ($isAux) {
            $score += $weights.auxiliaryOrInstallerExe
            $reasons += '-AuxOrInstaller'
        }
        if ($exe.DirectoryName -eq $GamePath.TrimEnd('\') -and $pe.DetectedGraphicApi.Count -eq 0 -and $hasLargerSubfolderExe) {
            $score += $weights.rootLauncherPattern
            $reasons += '-RootLauncher'
        }
        if ($pe.IsAnyCpu -and $pe.DetectedGraphicApi.Count -eq 0) {
            $score += $weights.dotNetAnyCpuNoGraphicImports
            $reasons += '-DotNetAnyCpu'
        }
        if ($exe.BaseName -match 'launcher|config|settings|updater') {
            $score += $weights.auxiliaryHint
            $reasons += '-AuxiliaryHint'
        }
        if ($maxSize -gt 0 -and ($exe.Length -lt ($maxSize * 0.05))) {
            $score += $weights.tinyRelativeExe
            $reasons += '-TinyRelative'
        }

        $relPath = $exe.FullName.Substring($GamePath.TrimEnd('\').Length).TrimStart('\')
        $clsLabel = if ($isAux) { 'auxiliar' } elseif ($pe.DetectedGraphicApi.Count -eq 0 -and $exe.BaseName -match 'launcher') { 'provavel launcher' } elseif ($score -ge 70) { 'recomendado' } else { 'candidato' }

        [void]$candidates.Add([PSCustomObject]@{
            ExePath            = $exe.FullName
            RelativePath       = $relPath
            TargetDir          = $exe.DirectoryName
            Architecture       = $pe.Architecture
            Machine            = $pe.Machine
            SizeBytes          = $exe.Length
            SizeMB             = [Math]::Round($exe.Length / 1MB, 1)
            FileDescription    = $fileDesc
            ProductName        = $prodName
            CompanyName        = $companyName
            OriginalFilename   = $origName
            IsDotNet           = $pe.IsDotNet
            Is32BitRequired    = $pe.Is32BitRequired
            DetectedGraphicApi = $detectedApis
            ImportedDlls       = $pe.ImportedDlls
            Engine             = $engineDetected
            HasOriginalDll     = $hasOriginalDll
            HasWrapperDll      = $hasWrapperDll
            Score              = $score
            Classification     = $clsLabel
            ScoreReasons       = $reasons
        })
    }

    $sorted = $candidates | Sort-Object -Property Score, SizeBytes -Descending
    return [PSCustomObject]@{
        Candidates         = @($sorted)
        DirectoriesChecked = $dirsChecked
    }
}
