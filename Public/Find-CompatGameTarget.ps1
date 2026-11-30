function Find-CompatGameTarget {
    <#
    .SYNOPSIS
        Discovers the target directory and main executable of a game.
    .DESCRIPTION
        Scans -GamePath for original graphics DLLs (DllAnchored), analyzes
        PE/COFF headers and imports (ExeInferred), and detects ambiguities
        (Win32+Win64 or close candidate scores).
    .EXAMPLE
        Find-CompatGameTarget -GamePath "C:\Games\MyGame" -ListOnly
    .EXAMPLE
        Find-CompatGameTarget -GamePath "C:\Games\MyGame" -NonInteractive
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [switch]$Deep,

        [Parameter()]
        [ValidateRange(1, 15)]
        [int]$MaxDepth = 5,

        [Parameter()]
        [switch]$FromRunningProcess,

        [Parameter()]
        [switch]$ListOnly,

        [Parameter()]
        [switch]$NonInteractive,

        [Parameter()]
        [string]$ExePath,

        [Parameter()]
        [switch]$AllTargets
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath
    $scoring = Get-CompatDataFile -FileName 'scoring.json'

    $dllInv = Get-GraphicDllInventory -GamePath $safeGamePath -MaxDepth $MaxDepth -Deep:$Deep
    $exeInv = Get-GameExecutableInventory -GamePath $safeGamePath -Deep:$Deep -MaxDepth $MaxDepth -FromRunningProcess:$FromRunningProcess -DllInventory $dllInv

    $candidates = @($exeInv.Candidates)
    if ($candidates.Count -eq 0) {
        if ($ListOnly) {
            return [PSCustomObject]@{
                PSTypeName         = 'DXVKManager.GameTargetResult'
                GamePath           = $safeGamePath
                Mode               = 'NotFound'
                Confidence         = 0
                ConfidenceLabel    = 'baixa'
                SelectedTargets    = @()
                Candidates         = @()
                OriginalDlls       = @($dllInv | Where-Object { $_.Classification -eq 'original' -and $_.IsGraphicDll })
                WrapperDlls        = @($dllInv | Where-Object { $_.Classification -eq 'wrapper' -and $_.IsGraphicDll })
                DirectoriesChecked = $exeInv.DirectoriesChecked
                MaxDepth           = $MaxDepth
            }
        }
        Invoke-CompatFailure -ExitCode 21 -Message ("No executable found in '{0}'. Pass -ExePath explicitly." -f $safeGamePath) -GamePath $safeGamePath
    }

    # Se -ExePath foi explicitamente informado
    if (-not [string]::IsNullOrWhiteSpace($ExePath)) {
        $resolvedExe = if ([System.IO.Path]::IsPathRooted($ExePath)) { $ExePath } else { Join-Path -Path $safeGamePath -ChildPath $ExePath }
        $resolvedExe = (Resolve-Path -LiteralPath $resolvedExe -ErrorAction Stop).ProviderPath
        $matched = $candidates | Where-Object { $_.ExePath -eq $resolvedExe } | Select-Object -First 1
        if (-not $matched) {
            $pe = Get-PEArchitecture -Path $resolvedExe -IncludeImports
            $fallbackApis = @($pe.DetectedGraphicApi)
            $resolvedDir = Split-Path -Path $resolvedExe -Parent
            if (($fallbackApis -notcontains 'd3d12') -and (Test-DirectoryDx12Indicator -DirectoryPath $resolvedDir -GamePath $safeGamePath)) {
                $fallbackApis = @('d3d12') + $fallbackApis
            }
            $matched = [PSCustomObject]@{
                ExePath            = $resolvedExe
                RelativePath       = $resolvedExe
                TargetDir          = $resolvedDir
                Architecture       = $pe.Architecture
                DetectedGraphicApi = $fallbackApis
                Score              = 100
                HasOriginalDll     = $false
                HasWrapperDll      = $false
            }
        }

        return [PSCustomObject]@{
            PSTypeName         = 'DXVKManager.GameTargetResult'
            GamePath           = $safeGamePath
            Mode               = 'ExplicitExe'
            Confidence         = 100
            ConfidenceLabel    = 'alta'
            SelectedTargets    = @($matched)
            Candidates         = $candidates
            OriginalDlls       = @($dllInv | Where-Object { $_.Classification -eq 'original' -and $_.IsGraphicDll })
            WrapperDlls        = @($dllInv | Where-Object { $_.Classification -eq 'wrapper' -and $_.IsGraphicDll })
            DirectoriesChecked = $exeInv.DirectoriesChecked
            MaxDepth           = $MaxDepth
        }
    }

    $originalGraphicDlls = @($dllInv | Where-Object { $_.Classification -eq 'original' -and $_.IsGraphicDll })
    $wrapperGraphicDlls = @($dllInv | Where-Object { $_.Classification -eq 'wrapper' -and $_.IsGraphicDll })

    if ($wrapperGraphicDlls.Count -gt 0 -and $originalGraphicDlls.Count -eq 0) {
        Write-Warning 'Wrapper graphics DLL detected; this is NOT an original game DLL. Backup will target the wrapper.'
    }

    $origDirs = @($originalGraphicDlls | Select-Object -ExpandProperty DirectoryName -Unique)
    $validCandidates = @($candidates | Where-Object { $_.Classification -ne 'auxiliar' })
    if ($validCandidates.Count -eq 0) { $validCandidates = $candidates }

    $archs = @($validCandidates | Where-Object { $_.Architecture -in @('x32', 'x64') -and $_.DetectedGraphicApi.Count -gt 0 } | Select-Object -ExpandProperty Architecture -Unique)
    $hasMultiArch = ($archs.Count -gt 1)

    $mode = 'ExeInferred'
    if ($origDirs.Count -eq 1 -and -not $hasMultiArch) {
        $anchored = @($validCandidates | Where-Object { $_.TargetDir -eq $origDirs[0] })
        if ($anchored.Count -eq 1) {
            $mode = 'DllAnchored'
        }
        else {
            $mode = 'Ambiguous'
        }
    }
    elseif ($origDirs.Count -gt 1 -or $hasMultiArch) {
        $mode = 'Ambiguous'
    }
    elseif ($validCandidates.Count -gt 1) {
        $delta = $validCandidates[0].Score - $validCandidates[1].Score
        if ($delta -lt $scoring.ambiguityDelta) {
            $mode = 'Ambiguous'
        }
    }

    $topScore = [Math]::Max(0, [Math]::Min(100, $candidates[0].Score))
    $confLabel = if ($topScore -ge $scoring.confidence.highMin) { 'high' } elseif ($topScore -ge $scoring.confidence.mediumMin) { 'medium' } else { 'low' }

    if ($ListOnly) {
        return [PSCustomObject]@{
            PSTypeName         = 'DXVKManager.GameTargetResult'
            GamePath           = $safeGamePath
            Mode               = $mode
            Confidence         = $topScore
            ConfidenceLabel    = $confLabel
            SelectedTargets    = @()
            Candidates         = $candidates
            OriginalDlls       = $originalGraphicDlls
            WrapperDlls        = $wrapperGraphicDlls
            DirectoriesChecked = $exeInv.DirectoriesChecked
            MaxDepth           = $MaxDepth
        }
    }

    if ($AllTargets) {
        $allValid = @($validCandidates | Where-Object { $_.Architecture -in @('x32', 'x64') })
        return [PSCustomObject]@{
            PSTypeName         = 'DXVKManager.GameTargetResult'
            GamePath           = $safeGamePath
            Mode               = $mode
            Confidence         = $topScore
            ConfidenceLabel    = $confLabel
            SelectedTargets    = $allValid
            Candidates         = $candidates
            OriginalDlls       = $originalGraphicDlls
            WrapperDlls        = $wrapperGraphicDlls
            DirectoriesChecked = $exeInv.DirectoriesChecked
            MaxDepth           = $MaxDepth
        }
    }

    if ($NonInteractive) {
        if ($mode -eq 'DllAnchored' -and $topScore -ge $scoring.confidence.highMin) {
            $selected = @($validCandidates | Where-Object { $_.TargetDir -eq $origDirs[0] } | Select-Object -First 1)
            return [PSCustomObject]@{
                PSTypeName         = 'DXVKManager.GameTargetResult'
                GamePath           = $safeGamePath
                Mode               = $mode
                Confidence         = $topScore
                ConfidenceLabel    = $confLabel
                SelectedTargets    = $selected
                Candidates         = $candidates
                OriginalDlls       = $originalGraphicDlls
                WrapperDlls        = $wrapperGraphicDlls
                DirectoriesChecked = $exeInv.DirectoriesChecked
                MaxDepth           = $MaxDepth
            }
        }
        elseif ($mode -eq 'ExeInferred') {
            Invoke-CompatFailure -ExitCode 22 -Message ("No original graphics DLL found in '{0}'. In non-interactive mode, pass -ExePath." -f $safeGamePath) -GamePath $safeGamePath
        }
        else {
            Invoke-CompatFailure -ExitCode 20 -Message ("Ambiguous target in '{0}' (mode {1}). Pass -ExePath, -TargetDir, or -AllTargets." -f $safeGamePath, $mode) -GamePath $safeGamePath
        }
    }

    # Interactive mode (ASCII UX)
    if ($mode -eq 'DllAnchored') {
        $proposed = $validCandidates | Where-Object { $_.TargetDir -eq $origDirs[0] } | Select-Object -First 1
        Write-Information ("[i] Original graphics DLL found in '{0}' ({1})." -f $proposed.TargetDir, $proposed.RelativePath) -InformationAction Continue
        $ans = Read-Host 'Confirm this target? [Y/N]'
        if ($ans -match '^(Y|y|S|s)$') {
            return [PSCustomObject]@{
                PSTypeName         = 'DXVKManager.GameTargetResult'
                GamePath           = $safeGamePath
                Mode               = $mode
                Confidence         = $topScore
                ConfidenceLabel    = $confLabel
                SelectedTargets    = @($proposed)
                Candidates         = $candidates
                OriginalDlls       = $originalGraphicDlls
                WrapperDlls        = $wrapperGraphicDlls
                DirectoriesChecked = $exeInv.DirectoriesChecked
                MaxDepth           = $MaxDepth
            }
        }
        Invoke-CompatFailure -ExitCode 20 -Message 'Target selection cancelled by user.' -GamePath $safeGamePath
    }

    Write-Information '' -InformationAction Continue
    Write-Information ('[!] No original graphics DLL found in "{0}".' -f $safeGamePath) -InformationAction Continue
    Write-Information ('    Directories checked: {0}. Max depth: {1}.' -f $exeInv.DirectoriesChecked, $MaxDepth) -InformationAction Continue
    Write-Information '    This is normal: many games use Windows system graphics DLLs.' -InformationAction Continue
    Write-Information '    The compatibility layer will be placed next to the main rendering executable,' -InformationAction Continue
    Write-Information '    since Windows searches for DLLs in the executable directory first.' -InformationAction Continue
    Write-Information '' -InformationAction Continue
    Write-Information '    Confirm which executable is the game:' -InformationAction Continue

    $idx = 1
    foreach ($c in $candidates) {
        $apis = if ($c.DetectedGraphicApi.Count -gt 0) { $c.DetectedGraphicApi -join ',' } else { 'none' }
        Write-Information ('    [{0}] Score {1} | {2} | {3} | {4} | {5} MB | {6}' -f $idx, $c.Score, $c.Architecture, $apis, $c.RelativePath, $c.SizeMB, $c.Classification) -InformationAction Continue
        $idx++
    }
    Write-Information '    [A] Install on all valid targets' -InformationAction Continue
    Write-Information '    [M] Enter another path' -InformationAction Continue
    Write-Information '    [0] Cancel' -InformationAction Continue

    $choice = Read-Host '    Choice'
    if ($choice -eq '0' -or [string]::IsNullOrWhiteSpace($choice)) {
        Invoke-CompatFailure -ExitCode 20 -Message 'Operation cancelled by user.' -GamePath $safeGamePath
    }
    elseif ($choice -match '^(A|a)$') {
        $selectedAll = @($validCandidates | Where-Object { $_.Architecture -in @('x32', 'x64') })
        return [PSCustomObject]@{
            PSTypeName         = 'DXVKManager.GameTargetResult'
            GamePath           = $safeGamePath
            Mode               = $mode
            Confidence         = $topScore
            ConfidenceLabel    = $confLabel
            SelectedTargets    = $selectedAll
            Candidates         = $candidates
            OriginalDlls       = $originalGraphicDlls
            WrapperDlls        = $wrapperGraphicDlls
            DirectoriesChecked = $exeInv.DirectoriesChecked
            MaxDepth           = $MaxDepth
        }
    }
    elseif ($choice -match '^(M|m)$') {
        $custom = Read-Host '    Enter full path to .exe'
        return (Find-CompatGameTarget -GamePath $safeGamePath -ExePath $custom -MaxDepth $MaxDepth)
    }

    $num = 0
    if ([int]::TryParse($choice, [ref]$num) -and $num -ge 1 -and $num -le $candidates.Count) {
        $picked = $candidates[$num - 1]
        if ($picked.DetectedGraphicApi.Count -eq 0) {
            $confirmNoApi = Read-Host '    [!] This exe does not import graphics DLLs (likely a launcher). Confirm anyway? [Y/N]'
            if ($confirmNoApi -notmatch '^(Y|y|S|s)$') {
                Invoke-CompatFailure -ExitCode 20 -Message 'Selection of exe without graphics imports cancelled.' -GamePath $safeGamePath
            }
        }
        return [PSCustomObject]@{
            PSTypeName         = 'DXVKManager.GameTargetResult'
            GamePath           = $safeGamePath
            Mode               = $mode
            Confidence         = $topScore
            ConfidenceLabel    = $confLabel
            SelectedTargets    = @($picked)
            Candidates         = $candidates
            OriginalDlls       = $originalGraphicDlls
            WrapperDlls        = $wrapperGraphicDlls
            DirectoriesChecked = $exeInv.DirectoriesChecked
            MaxDepth           = $MaxDepth
        }
    }

    Invoke-CompatFailure -ExitCode 20 -Message ("Invalid choice: '{0}'." -f $choice) -GamePath $safeGamePath
}
