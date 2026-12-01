function Resolve-OptiScalerGpuTier {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$Vendor,

        [Parameter()]
        [string]$GpuName,

        [Parameter()]
        [string]$Generation
    )

    $v = if ($Vendor) { $Vendor.Trim() } else { '' }
    $g = if ($GpuName) { $GpuName } else { '' }
    $gen = if ($Generation) { $Generation } else { '' }

    switch -Regex ($v) {
        '^AMD$' {
            if ($gen -match 'RDNA4' -or $g -match 'RX\s*9\d{3}|Navi\s*4|RDNA\s*4') {
                return 'RDNA4'
            }
            if ($gen -match 'RDNA3' -or $g -match 'RX\s*7\d{3}|Radeon\s*(7[68]0M|8[689]0M)|Navi\s*3|RDNA\s*3') {
                return 'RDNA3'
            }
            if ($gen -match 'RDNA2' -or $g -match 'RX\s*6\d{3}|Radeon\s*6[68]0M|Navi\s*2|RDNA\s*2') {
                return 'RDNA2'
            }
            if ($gen -match 'RDNA1' -or $g -match 'RX\s*5\d{3}|Navi\s*1|RDNA\s*1') {
                return 'RDNA1'
            }
            if ($gen -match 'GCN' -or $g -match 'RX\s*[45]\d{2}|Vega|R9|R7|Fury') {
                return 'GCN'
            }
            return 'Auto'
        }
        '^Intel$' {
            if ($gen -match 'Xe-HPG|Xe2|Xe3|Battlemage|Alchemist|Celestial' -or $g -match 'Arc') {
                return 'Arc'
            }
            return 'IntelStandard'
        }
        '^NVIDIA$' {
            return 'NVIDIA'
        }
        default {
            return 'Auto'
        }
    }
}

function Get-OptiScalerVendorProfile {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('AMD', 'Intel', 'NVIDIA')]
        [string]$Vendor = 'AMD',

        [Parameter()]
        [string]$GpuName,

        [Parameter()]
        [string]$Generation,

        [Parameter()]
        [ValidateSet('', 'Auto', 'RDNA4', 'RDNA3', 'RDNA2_FSR4', 'RDNA2', 'RDNA1', 'GCN', 'Arc', 'IntelStandard')]
        [string]$TierOverride = '',

        [Parameter()]
        [ValidateSet('0x24', '0x23', '0x2D', '0x7A', '0x7B', '0x08', '-1')]
        [string]$ShortcutKey = '0x24',

        [Parameter()]
        [bool]$OverlayMenu = $true,

        [Parameter()]
        [bool]$ShowFps = $false,

        [Parameter()]
        [bool]$DisableSplash = $false
    )

    $tier = if (-not [string]::IsNullOrWhiteSpace($TierOverride)) {
        $TierOverride
    }
    else {
        Resolve-OptiScalerGpuTier -Vendor $Vendor -GpuName $GpuName -Generation $Generation
    }

    $sections = [ordered]@{}
    $label = ''

    switch ($Vendor) {
        'AMD' {
            switch ($tier) {
                'RDNA4' {
                    $sections['Upscalers'] = [ordered]@{
                        Dx12Upscaler   = 'fsr31'
                        Dx11Upscaler   = 'fsr31_12'
                        VulkanUpscaler = 'fsr31_12'
                    }
                    $sections['FSR'] = [ordered]@{
                        UpscalerIndex        = '0'
                        FGIndex              = '0'
                        Fsr4Update           = 'true'
                        Fsr4ForceEnableInt8  = '0'
                        FsrAgilitySDKUpgrade = 'true'
                    }
                    $label = 'FSR 4.0.2 (RDNA 4 FP8)'
                }
                'RDNA3' {
                    $sections['Upscalers'] = [ordered]@{
                        Dx12Upscaler   = 'fsr31'
                        Dx11Upscaler   = 'fsr31_12'
                        VulkanUpscaler = 'fsr31_12'
                    }
                    $sections['FSR'] = [ordered]@{
                        UpscalerIndex        = '0'
                        FGIndex              = '0'
                        Fsr4Update           = 'true'
                        Fsr4ForceEnableInt8  = '1'
                        FsrAgilitySDKUpgrade = 'true'
                    }
                    $label = 'FSR 4 (RDNA 3 INT8)'
                }
                'RDNA2_FSR4' {
                    $sections['Upscalers'] = [ordered]@{
                        Dx12Upscaler   = 'fsr31'
                        Dx11Upscaler   = 'fsr31_12'
                        VulkanUpscaler = 'fsr31_12'
                    }
                    $sections['FSR'] = [ordered]@{
                        UpscalerIndex        = '0'
                        FGIndex              = '1'
                        Fsr4Update           = 'true'
                        Fsr4ForceEnableInt8  = '2'
                        FsrAgilitySDKUpgrade = 'true'
                    }
                    $label = 'FSR 4 (RDNA 2 INT8)'
                }
                'RDNA2' {
                    $sections['Upscalers'] = [ordered]@{
                        Dx12Upscaler   = 'fsr31'
                        Dx11Upscaler   = 'fsr31'
                        VulkanUpscaler = 'fsr31'
                    }
                    $sections['FSR'] = [ordered]@{
                        UpscalerIndex = '1'
                        FGIndex       = '1'
                    }
                    $label = 'FSR 3.1.5 (RDNA 2)'
                }
                { $_ -in @('RDNA1', 'GCN') } {
                    $sections['Upscalers'] = [ordered]@{
                        Dx12Upscaler   = 'fsr31'
                        Dx11Upscaler   = 'fsr22'
                        VulkanUpscaler = 'fsr31'
                    }
                    $sections['FSR'] = [ordered]@{
                        UpscalerIndex = '1'
                        FGIndex       = '1'
                    }
                    $label = 'FSR 3.1.5 / 2.2 (RDNA 1 / GCN)'
                }
                default {
                    $tier = 'Auto'
                    $sections['Upscalers'] = [ordered]@{
                        Dx12Upscaler   = 'fsr31'
                        Dx11Upscaler   = 'fsr31'
                        VulkanUpscaler = 'fsr31'
                    }
                    $sections['FSR'] = [ordered]@{
                        UpscalerIndex = '0'
                        FGIndex       = '0'
                    }
                    $label = 'FSR Auto (FSR 4 RDNA 3/4 / FSR 3.1.5)'
                }
            }
            $sections['NvApi'] = [ordered]@{
                OverrideNvapiDll = 'true'
            }
        }
        'Intel' {
            if ($tier -eq 'Arc') {
                $sections['Upscalers'] = [ordered]@{
                    Dx12Upscaler   = 'xess'
                    Dx11Upscaler   = 'xess'
                    VulkanUpscaler = 'xess'
                }
                $label = 'XeSS (Intel Arc Native)'
            }
            else {
                $tier = 'IntelStandard'
                $sections['Upscalers'] = [ordered]@{
                    Dx12Upscaler   = 'xess'
                    Dx11Upscaler   = 'xess_12'
                    VulkanUpscaler = 'xess'
                }
                $label = 'XeSS (DX11on12 / DX12 / Vulkan)'
            }
            $sections['XeSS'] = [ordered]@{
                BuildPipelines = 'true'
                CreateHeaps    = 'true'
            }
            $sections['NvApi'] = [ordered]@{
                OverrideNvapiDll = 'true'
            }
            $sections['Spoofing'] = [ordered]@{
                UEIntelAtomics = 'true'
            }
        }
        'NVIDIA' {
            $tier = 'NVIDIA'
            $sections['Upscalers'] = [ordered]@{
                Dx12Upscaler   = 'dlss'
                Dx11Upscaler   = 'dlss'
                VulkanUpscaler = 'dlss'
            }
            $sections['DLSS'] = [ordered]@{
                Enabled = 'true'
            }
            $sections['NvApi'] = [ordered]@{
                OverrideNvapiDll = 'false'
            }
            $sections['Spoofing'] = [ordered]@{
                Dxgi = 'false'
            }
            $label = 'DLSS (NVIDIA Native)'
        }
    }

    $menuSection = [ordered]@{
        OverlayMenu = if ($OverlayMenu) { 'true' } else { 'false' }
        ShortcutKey = $ShortcutKey
    }
    if ($ShortcutKey -eq '0x23') {
        $menuSection['FGShortcutKey'] = '0x24'
    }
    if ($ShowFps) {
        $menuSection['ShowFps'] = 'true'
    }
    if ($DisableSplash) {
        $menuSection['DisableSplash'] = 'true'
    }
    $sections['Menu'] = $menuSection

    $flat = [ordered]@{}
    foreach ($secName in $sections.Keys) {
        foreach ($keyName in $sections[$secName].Keys) {
            $flat[("{0}.{1}" -f $secName, $keyName)] = [string]$sections[$secName][$keyName]
        }
    }

    return [PSCustomObject]@{
        Vendor       = $Vendor
        Tier         = $tier
        Label        = $label
        ShortcutKey  = $ShortcutKey
        Sections     = $sections
        FlatSettings = $flat
    }
}

function ConvertFrom-OptiScalerIni {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$Content,

        [Parameter()]
        [string]$Path
    )

    if ([string]::IsNullOrEmpty($Content) -and -not [string]::IsNullOrWhiteSpace($Path)) {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            throw [System.IO.FileNotFoundException]::new(("OptiScaler.ini not found: '{0}'." -f $Path))
        }
        $Content = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
    }

    $result = [ordered]@{}
    if ([string]::IsNullOrWhiteSpace($Content)) {
        return $result
    }

    $currentSection = ''
    foreach ($rawLine in ($Content -split "`r?`n")) {
        $line = $rawLine.Trim()
        if ([string]::IsNullOrWhiteSpace($line) -or $line.StartsWith(';') -or $line.StartsWith('#')) {
            continue
        }
        if ($line -match '^\[([^\]]+)\]$') {
            $currentSection = $Matches[1].Trim()
            if (-not $result.Contains($currentSection)) {
                $result[$currentSection] = [ordered]@{}
            }
            continue
        }
        $eqIdx = $line.IndexOf('=')
        if ($eqIdx -gt 0 -and -not [string]::IsNullOrWhiteSpace($currentSection)) {
            $k = $line.Substring(0, $eqIdx).Trim()
            $v = $line.Substring($eqIdx + 1).Trim()
            $result[$currentSection][$k] = $v
        }
    }

    return $result
}

function Test-OptiScalerConfigOption {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Settings
    )

    $allowedSchema = @{
        'Upscalers'     = @('Dx11Upscaler', 'Dx12Upscaler', 'VulkanUpscaler', 'RRUpscaler', 'RRAllowRegularUpscalers')
        'FSR'           = @('UpscalerIndex', 'FGIndex', 'Fsr4Update', 'Fsr4ForceEnableInt8', 'Fsr4EnableDebugView', 'Fsr4Preset', 'UseFsrInputValues', 'VelocityFactor', 'ReactiveScale', 'ShadingScale', 'AccAddPerFrame', 'MinDisOccAcc', 'UseReactiveMaskForTransparency', 'DlssReactiveMaskBias', 'Fsr4EnableWatermark', 'Fsr4DoNotLoadAmdxc64', 'FsrNonLinearColorSpace', 'FsrNonLinearSRGB', 'FsrNonLinearPQ', 'FsrAgilitySDKUpgrade')
        'XeSS'          = @('BuildPipelines', 'CreateHeaps', 'NetworkModel')
        'DLSS'          = @('Enabled', 'RenderPresetOverride', 'RenderPresetForAll', 'RenderPresetDLAA', 'RenderPresetUltraQuality', 'RenderPresetQuality', 'RenderPresetBalanced', 'RenderPresetPerformance', 'RenderPresetUltraPerformance', 'UseGenericAppIdWithDlss')
        'FrameGen'      = @('Enabled', 'FGInput', 'FGOutput', 'FTInput', 'DebugView', 'DrawUIOverFG', 'UIPremultipliedAlpha', 'DisableHudless', 'DisableUI', 'SkipReset', 'AllowedFrameAhead', 'PreserveSwapChain', 'SkipResizeBuffers', 'HudCutoff')
        'FSRFG'         = @('AllowAsync', 'UseMutexForSwapchain', 'DisableFlipMetering', 'Provider', 'FramePacingTuning')
        'OptiFG'        = @('DisableHUDFix', 'HUDFix', 'HUDLimit', 'HUDFixExtended', 'HUDFixUITexture', 'HUDFixUIUnblend')
        'Framerate'     = @('FramerateLimit')
        'V-Sync'        = @('OverrideVsync', 'ForceVsync', 'SyncInterval')
        'Anisotropy'    = @('AnisotropyOverride', 'ModifyComparison', 'ModifyMinMax', 'SkipPointFilter')
        'Mipmap'        = @('MipmapBiasOverride', 'MipmapBiasFixedOverride', 'MipmapBiasScaleOverride', 'MipmapBiasOverrideAll')
        'Sharpness'     = @('OverrideSharpness', 'Sharpness')
        'OutputScaling' = @('Enabled', 'Multiplier', 'Downscaler')
        'CAS'           = @('Enabled', 'UseDepthAwareSharpen', 'UseDASDepthAwareSharpen', 'MotionSharpnessEnabled', 'MotionSharpness', 'ContrastEnabled', 'Contrast')
        'Inputs'        = @('EnableDlssInputs', 'EnableXeSSInputs', 'EnableFsr2Inputs', 'UseFsr2Dx11Inputs', 'UseFsr2VulkanInputs', 'UseFsr2Inputs', 'Fsr2Pattern', 'EnableFsr3Inputs', 'UseFsr3Inputs', 'Fsr3Pattern', 'EnableFfxInputs', 'UseFfxInputs', 'EnableHotSwapping')
        'Spoofing'      = @('SpoofedVendorId', 'SpoofedDeviceId', 'SpoofedGPUName', 'StreamlineSpoofing', 'Dxgi', 'DxgiFactoryWrapping', 'DxgiVRAM', 'Vulkan', 'VulkanExtensionSpoofing', 'VulkanVRAM', 'SpoofHAGS', 'D3DFeatureLevel', 'UEIntelAtomics', 'Registry', 'User32')
        'Plugins'       = @('Path', 'LoadAsiPlugins', 'LateAsiPluginsDelay', 'LoadSpecialK', 'LoadReshade', 'LoadCustomAmdxc64OnRdna2')
        'Menu'          = @('OverlayMenu', 'ShortcutKey', 'FGShortcutKey', 'FpsShortcutKey', 'FpsCycleShortcutKey', 'Scale', 'Height', 'ExtendedLimits', 'UseHQFont', 'FontSize', 'DisableSplash', 'ShowFps', 'FpsScale', 'FpsOverlayPos', 'FpsOverlayType', 'FpsOverlayHorizontal', 'FpsOverlayCompactLabels', 'FpsOverlayHideAverages', 'LightTheme', 'Blur', 'BlurStrength')
        'NvApi'         = @('OverrideNvapiDll', 'DisableFlipMetering', 'DontUseFakenvapiForXeLLOnNvidia')
        'Log'           = @('LogLevel', 'LogToFile', 'LogToConsole')
    }
    $keybindKeys = @('ShortcutKey', 'FGShortcutKey', 'FpsShortcutKey', 'FpsCycleShortcutKey')
    $boolKeys = @(
        'OverlayMenu', 'ShowFps', 'DisableSplash', 'BuildPipelines', 'CreateHeaps', 'Enabled',
        'ExtendedLimits', 'UseHQFont', 'AllowAsync', 'OverrideSharpness', 'LogToFile', 'LogToConsole',
        'Dxgi', 'Vulkan', 'StreamlineSpoofing', 'SpoofHAGS', 'UEIntelAtomics',
        'LoadAsiPlugins', 'LoadReshade', 'LoadSpecialK', 'EnableHotSwapping',
        'OverrideVsync', 'ForceVsync', 'MipmapBiasFixedOverride', 'MipmapBiasOverrideAll',
        'DrawUIOverFG', 'HUDFix', 'DisableHUDFix', 'FpsOverlayHorizontal', 'LightTheme',
        'UseDepthAwareSharpen', 'UseDASDepthAwareSharpen', 'MotionSharpnessEnabled', 'ContrastEnabled',
        'Fsr4Update', 'FsrAgilitySDKUpgrade', 'Fsr4EnableDebugView',
        'OverrideNvapiDll', 'DisableFlipMetering', 'DontUseFakenvapiForXeLLOnNvidia', 'UseFsr2Dx11Inputs'
    )

    $accepted = [ordered]@{}
    $sections = [ordered]@{}
    $rejected = New-Object System.Collections.Generic.List[string]

    foreach ($fullKey in $Settings.Keys) {
        $dotIdx = ([string]$fullKey).IndexOf('.')
        if ($dotIdx -le 0 -or $dotIdx -ge ([string]$fullKey).Length - 1) {
            [void]$rejected.Add([string]$fullKey)
            continue
        }
        $sec = ([string]$fullKey).Substring(0, $dotIdx).Trim()
        $key = ([string]$fullKey).Substring($dotIdx + 1).Trim()
        $val = [string]$Settings[$fullKey]

        $matchedSec = $allowedSchema.Keys | Where-Object { $_ -ieq $sec } | Select-Object -First 1
        if (-not $matchedSec) {
            [void]$rejected.Add([string]$fullKey)
            continue
        }
        $matchedKey = $allowedSchema[$matchedSec] | Where-Object { $_ -ieq $key } | Select-Object -First 1
        if (-not $matchedKey) {
            [void]$rejected.Add([string]$fullKey)
            continue
        }

        if ($matchedSec -eq 'Menu' -and ($keybindKeys -contains $matchedKey) -and ($val -notmatch '^(auto|-1|0x[0-9A-Fa-f]+|\d+)$')) {
            [void]$rejected.Add([string]$fullKey)
            continue
        }
        if (($boolKeys -contains $matchedKey) -and ($val -notmatch '^(auto|true|false)$')) {
            [void]$rejected.Add([string]$fullKey)
            continue
        }

        $canonical = "{0}.{1}" -f $matchedSec, $matchedKey
        $accepted[$canonical] = $val
        if (-not $sections.Contains($matchedSec)) {
            $sections[$matchedSec] = [ordered]@{}
        }
        $sections[$matchedSec][$matchedKey] = $val
    }

    return [PSCustomObject]@{
        Accepted = $accepted
        Sections = $sections
        Rejected = $rejected.ToArray()
    }
}

function Merge-OptiScalerIniContent {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$ExistingContent = '',

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Sections
    )

    if ([string]::IsNullOrWhiteSpace($ExistingContent)) {
        $out = New-Object System.Collections.Generic.List[string]
        [void]$out.Add('; Generated by DXVKManager v0.0.3')
        foreach ($secName in $Sections.Keys) {
            [void]$out.Add('')
            [void]$out.Add(("[{0}]" -f $secName))
            foreach ($k in $Sections[$secName].Keys) {
                [void]$out.Add(("{0}={1}" -f $k, $Sections[$secName][$k]))
            }
        }
        return ($out.ToArray() -join "`r`n")
    }

    $pending = [ordered]@{}
    foreach ($secName in $Sections.Keys) {
        $pending[$secName] = [ordered]@{}
        foreach ($k in $Sections[$secName].Keys) {
            $pending[$secName][$k] = [string]$Sections[$secName][$k]
        }
    }

    $lines = $ExistingContent -split "`r?`n"
    $outLines = New-Object System.Collections.Generic.List[string]
    $currentPendingSec = $null

    $flushPendingKeys = {
        param($ListObj, $SecDict, [string]$SecName)
        if ($SecName -and $SecDict.Contains($SecName) -and $SecDict[$SecName].Count -gt 0) {
            $trailingBlanks = New-Object System.Collections.Generic.List[string]
            while ($ListObj.Count -gt 0 -and [string]::IsNullOrWhiteSpace($ListObj[$ListObj.Count - 1])) {
                [void]$trailingBlanks.Add($ListObj[$ListObj.Count - 1])
                $ListObj.RemoveAt($ListObj.Count - 1)
            }
            foreach ($remKey in $SecDict[$SecName].Keys) {
                [void]$ListObj.Add(("{0}={1}" -f $remKey, $SecDict[$SecName][$remKey]))
            }
            foreach ($tb in $trailingBlanks) {
                [void]$ListObj.Add($tb)
            }
            $SecDict.Remove($SecName)
        }
    }

    foreach ($rawLine in $lines) {
        $trimmed = $rawLine.Trim()
        if ($trimmed -match '^\[([^\]]+)\]$') {
            & $flushPendingKeys $outLines $pending $currentPendingSec
            $headerName = $Matches[1].Trim()
            $currentPendingSec = $pending.Keys | Where-Object { $_ -ieq $headerName } | Select-Object -First 1
            [void]$outLines.Add($rawLine)
            continue
        }

        if ($currentPendingSec -and -not [string]::IsNullOrWhiteSpace($trimmed) -and -not $trimmed.StartsWith(';') -and -not $trimmed.StartsWith('#')) {
            $eqIdx = $trimmed.IndexOf('=')
            if ($eqIdx -gt 0) {
                $lineKey = $trimmed.Substring(0, $eqIdx).Trim()
                $matchedKey = $pending[$currentPendingSec].Keys | Where-Object { $_ -ieq $lineKey } | Select-Object -First 1
                if ($matchedKey) {
                    [void]$outLines.Add(("{0}={1}" -f $matchedKey, $pending[$currentPendingSec][$matchedKey]))
                    $pending[$currentPendingSec].Remove($matchedKey)
                    continue
                }
            }
        }

        [void]$outLines.Add($rawLine)
    }

    & $flushPendingKeys $outLines $pending $currentPendingSec

    foreach ($remSec in $pending.Keys) {
        if ($pending[$remSec].Count -gt 0) {
            if ($outLines.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($outLines[$outLines.Count - 1])) {
                [void]$outLines.Add('')
            }
            [void]$outLines.Add(("[{0}]" -f $remSec))
            foreach ($k in $pending[$remSec].Keys) {
                [void]$outLines.Add(("{0}={1}" -f $k, $pending[$remSec][$k]))
            }
        }
    }

    return ($outLines.ToArray() -join "`r`n")
}

function Set-FakeNvapiConfig {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [string]$TargetDir,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Settings
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath -RequireWritable
    $destDir = if (-not [string]::IsNullOrWhiteSpace($TargetDir)) { $TargetDir } else { $safeGamePath }
    $fakeIniPath = Join-Path -Path $destDir -ChildPath 'fakenvapi.ini'

    $orderedKeys = [ordered]@{}
    foreach ($k in @('force_latencyflex', 'latencyflex_mode', 'force_reflex')) {
        if ($Settings.Contains($k)) {
            $val = [string]$Settings[$k]
            if ($k -eq 'force_latencyflex' -and $val -notmatch '^(0|1)$') {
                throw [System.ArgumentException]::new(("Invalid fakenvapi value for {0}: '{1}'." -f $k, $val))
            }
            if ($k -in @('latencyflex_mode', 'force_reflex') -and $val -notmatch '^(0|1|2)$') {
                throw [System.ArgumentException]::new(("Invalid fakenvapi value for {0}: '{1}'." -f $k, $val))
            }
            $orderedKeys[$k] = $val
        }
    }

    if ($PSCmdlet.ShouldProcess($fakeIniPath, 'Write fakenvapi.ini')) {
        $existing = ''
        $sectionsToWrite = [ordered]@{}
        if (Test-Path -LiteralPath $fakeIniPath -PathType Leaf) {
            $existing = [System.IO.File]::ReadAllText($fakeIniPath, [System.Text.Encoding]::UTF8)
            [void](Backup-CompatFile -SourcePath $fakeIniPath -GamePath $safeGamePath -PreviousOwner 'config')
            $sectionsToWrite['fakenvapi'] = $orderedKeys
        }
        else {
            $defaultSec = [ordered]@{
                enable_logs       = '1'
                enable_trace_logs = '0'
            }
            foreach ($k in $orderedKeys.Keys) {
                $defaultSec[$k] = $orderedKeys[$k]
            }
            $sectionsToWrite['fakenvapi'] = $defaultSec
        }
        $mergedIni = Merge-OptiScalerIniContent -ExistingContent $existing -Sections $sectionsToWrite
        $tmpConf = Join-Path -Path $destDir -ChildPath ('.tmp_fakenvapi_' + [guid]::NewGuid().ToString('N') + '.ini')
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($tmpConf, $mergedIni, $utf8NoBom)
        Move-Item -LiteralPath $tmpConf -Destination $fakeIniPath -Force
    }

    return [PSCustomObject]@{
        ConfigPath = $fakeIniPath
        Settings   = $orderedKeys
    }
}

function Resolve-OptiScalerMonitorTarget {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet(0, 60, 75, 90, 100, 120, 144, 165)]
        [int]$MonitorHz = 0,

        [Parameter()]
        [bool]$FrameGenEnabled = $false
    )

    $limit = switch ($MonitorHz) {
        0   { 'auto' }
        60  { if ($FrameGenEnabled) { '30' } else { '60' } }
        75  { if ($FrameGenEnabled) { '37' } else { '75' } }
        90  { if ($FrameGenEnabled) { '45' } else { '90' } }
        100 { if ($FrameGenEnabled) { '50' } else { '100' } }
        120 { if ($FrameGenEnabled) { '60' } else { '120' } }
        144 { if ($FrameGenEnabled) { '72' } else { '144' } }
        165 { if ($FrameGenEnabled) { '82' } else { '165' } }
    }

    $summary = if ($MonitorHz -eq 0) {
        'Unlocked (FramerateLimit=auto)'
    }
    elseif ($FrameGenEnabled) {
        "{0} Hz target -> base FPS capped at {1} (2x FG -> ~{0} Hz)" -f $MonitorHz, $limit
    }
    else {
        "{0} Hz target -> FPS capped at {1} (Native)" -f $MonitorHz, $limit
    }

    return [PSCustomObject]@{
        MonitorHz       = $MonitorHz
        FrameGenEnabled = $FrameGenEnabled
        FramerateLimit  = $limit
        Summary         = $summary
    }
}

function Get-OptiScalerRecommendedPreset {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$PresetId = '',

        [Parameter()]
        [ValidateSet(0, 60, 75, 90, 100, 120, 144, 165)]
        [int]$MonitorHz = 0,

        [Parameter()]
        [ValidateSet('0x24', '0x23', '0x2D', '0x7A', '0x7B', '0x08', '-1')]
        [string]$ShortcutKey = '0x24'
    )

    $fgKey = if ($ShortcutKey -eq '0x23') { '0x24' } else { 'auto' }

    $defs = @(
        @{
            Id = 'rx580-fsr31-balanced'; Name = 'AMD RX 580 (Classic GCN4) - FSR 3.1.5 + LatencyFlex (No FG)'; Vendor = 'AMD'; Tier = 'GCN'; FgEnabled = $false; FgMode = 'None'
            Dx12 = 'fsr31'; Dx11 = 'fsr22'; Vk = 'fsr31'
            DescEn = 'Balanced for classic RX 580: FSR 3.1.5/2.2 upscaling with LatencyFlex and no Frame Gen overhead.'
            DescPt = 'Equilibrado para RX 580 classica: upscaling FSR 3.1.5/2.2 com LatencyFlex e sem peso extra de Frame Gen.'
            DescEs = 'Equilibrado para RX 580 clasica: reescalado FSR 3.1.5/2.2 con LatencyFlex y sin carga extra de Frame Gen.'
            Extras = @{
                'FSR.UpscalerIndex' = '1'; 'FSR.FGIndex' = '1'
                'NvApi.OverrideNvapiDll' = 'true'
            }
        },
        @{
            Id = 'rx580-fsr31-fg-amd'; Name = 'AMD RX 580 (Classic GCN4) - FSR 3.1.5 + AMD FSR FG'; Vendor = 'AMD'; Tier = 'GCN'; FgEnabled = $true; FgMode = 'AMD FSR FG'
            Dx12 = 'fsr31'; Dx11 = 'fsr22'; Vk = 'fsr31'
            DescEn = 'Classic RX 580 with FSR 3.1.5 + AMD Frame Generation and HUDFix for extra smoothness.'
            DescPt = 'RX 580 classica com FSR 3.1.5 + Frame Generation AMD e HUDFix para maior fluidez.'
            DescEs = 'RX 580 clasica con FSR 3.1.5 + Frame Generation AMD y HUDFix para mayor fluidez.'
            Extras = @{
                'FSR.UpscalerIndex' = '1'; 'FSR.FGIndex' = '1'
                'FrameGen.Enabled' = 'true'; 'FrameGen.FGInput' = 'upscaler'; 'FrameGen.FGOutput' = 'fsrfg'; 'FrameGen.DrawUIOverFG' = 'true'
                'OptiFG.HUDFix' = 'true'
                'NvApi.OverrideNvapiDll' = 'true'
            }
        },
        @{
            Id = 'rdna2-fsr4-fg-amd'; Name = 'AMD RDNA 2 (RX 6000) - FSR 4 (INT8) + AMD FSR FG'; Vendor = 'AMD'; Tier = 'RDNA2_FSR4'; FgEnabled = $true; FgMode = 'AMD FSR FG'
            Dx12 = 'fsr31'; Dx11 = 'fsr31_12'; Vk = 'fsr31_12'
            DescEn = 'RDNA 2 (RX 6000) with FSR 4 INT8 upscaling + AMD FSR Frame Gen and Anti-Lag 2.'
            DescPt = 'RDNA 2 (RX 6000) com upscaling FSR 4 INT8 + Frame Gen AMD e Anti-Lag 2.'
            DescEs = 'RDNA 2 (RX 6000) con reescalado FSR 4 INT8 + Frame Gen AMD y Anti-Lag 2.'
            Extras = @{
                'FSR.UpscalerIndex' = '0'; 'FSR.FGIndex' = '1'; 'FSR.Fsr4Update' = 'true'; 'FSR.Fsr4ForceEnableInt8' = '2'; 'FSR.FsrAgilitySDKUpgrade' = 'true'
                'FrameGen.Enabled' = 'true'; 'FrameGen.FGInput' = 'upscaler'; 'FrameGen.FGOutput' = 'fsrfg'; 'FrameGen.DrawUIOverFG' = 'true'
                'FSRFG.AllowAsync' = 'true'; 'OptiFG.HUDFix' = 'true'
                'NvApi.OverrideNvapiDll' = 'true'
            }
        },
        @{
            Id = 'rdna2-fsr4-fg-xess'; Name = 'AMD RDNA 2 (RX 6000) - FSR 4 (INT8) + Intel XeSS FG'; Vendor = 'AMD'; Tier = 'RDNA2_FSR4'; FgEnabled = $true; FgMode = 'Intel XeSS FG'
            Dx12 = 'fsr31'; Dx11 = 'fsr31_12'; Vk = 'fsr31_12'
            DescEn = 'RDNA 2 (RX 6000) with FSR 4 INT8 + Intel XeSS Frame Gen (cleaner HUD and less ghosting).'
            DescPt = 'RDNA 2 (RX 6000) com FSR 4 INT8 + Intel XeSS Frame Gen (HUD mais limpo e menos ghosting).'
            DescEs = 'RDNA 2 (RX 6000) con FSR 4 INT8 + Intel XeSS Frame Gen (HUD mas limpio y menos ghosting).'
            Extras = @{
                'FSR.UpscalerIndex' = '0'; 'FSR.Fsr4Update' = 'true'; 'FSR.Fsr4ForceEnableInt8' = '2'; 'FSR.FsrAgilitySDKUpgrade' = 'true'
                'FrameGen.Enabled' = 'true'; 'FrameGen.FGInput' = 'upscaler'; 'FrameGen.FGOutput' = 'xefg'
                'NvApi.OverrideNvapiDll' = 'true'
            }
        },
        @{
            Id = 'rdna2-fsr31-fg-amd'; Name = 'AMD RDNA 2 (RX 6000) - FSR 3.1.5 + AMD FSR FG (Compat)'; Vendor = 'AMD'; Tier = 'RDNA2'; FgEnabled = $true; FgMode = 'AMD FSR FG'
            Dx12 = 'fsr31'; Dx11 = 'fsr31'; Vk = 'fsr31'
            DescEn = 'Maximum compatibility for RDNA 2: FSR 3.1.5 + AMD FSR Frame Gen.'
            DescPt = 'Maxima compatibilidade para RDNA 2: FSR 3.1.5 + Frame Gen AMD.'
            DescEs = 'Maxima compatibilidad para RDNA 2: FSR 3.1.5 + Frame Gen AMD.'
            Extras = @{
                'FSR.UpscalerIndex' = '1'; 'FSR.FGIndex' = '1'
                'FrameGen.Enabled' = 'true'; 'FrameGen.FGInput' = 'upscaler'; 'FrameGen.FGOutput' = 'fsrfg'; 'FrameGen.DrawUIOverFG' = 'true'
                'FSRFG.AllowAsync' = 'true'; 'OptiFG.HUDFix' = 'true'
                'NvApi.OverrideNvapiDll' = 'true'
            }
        },
        @{
            Id = 'rdna3-fsr4-fg-amd'; Name = 'AMD RDNA 3 (RX 7000) - FSR 4 (INT8) + AMD FSR FG (Max FPS)'; Vendor = 'AMD'; Tier = 'RDNA3'; FgEnabled = $true; FgMode = 'AMD FSR FG'
            Dx12 = 'fsr31'; Dx11 = 'fsr31_12'; Vk = 'fsr31_12'
            DescEn = 'Best raw FPS on RX 7000: FSR 4 INT8 upscaling + AMD FSR Frame Gen + Anti-Lag 2.'
            DescPt = 'Maior FPS bruto na RX 7000: upscaling FSR 4 INT8 + Frame Gen AMD + Anti-Lag 2.'
            DescEs = 'Mayor FPS bruto en RX 7000: reescalado FSR 4 INT8 + Frame Gen AMD + Anti-Lag 2.'
            Extras = @{
                'FSR.UpscalerIndex' = '0'; 'FSR.FGIndex' = '1'; 'FSR.Fsr4Update' = 'true'; 'FSR.Fsr4ForceEnableInt8' = '1'; 'FSR.FsrAgilitySDKUpgrade' = 'true'
                'FrameGen.Enabled' = 'true'; 'FrameGen.FGInput' = 'upscaler'; 'FrameGen.FGOutput' = 'fsrfg'; 'FrameGen.DrawUIOverFG' = 'true'
                'FSRFG.AllowAsync' = 'true'; 'OptiFG.HUDFix' = 'true'
                'NvApi.OverrideNvapiDll' = 'true'
            }
        },
        @{
            Id = 'rdna3-fsr4-fg-xess'; Name = 'AMD RDNA 3 (RX 7000) - FSR 4 (INT8) + Intel XeSS FG (Best Quality)'; Vendor = 'AMD'; Tier = 'RDNA3'; FgEnabled = $true; FgMode = 'Intel XeSS FG'
            Dx12 = 'fsr31'; Dx11 = 'fsr31_12'; Vk = 'fsr31_12'
            DescEn = 'Best image quality on RX 7000: FSR 4 INT8 + Intel XeSS Frame Gen (less ghosting, cleaner HUD).'
            DescPt = 'Melhor qualidade de imagem na RX 7000: FSR 4 INT8 + Intel XeSS FG (menos ghosting e HUD limpo).'
            DescEs = 'Mejor calidad de imagen en RX 7000: FSR 4 INT8 + Intel XeSS FG (menos ghosting y HUD limpio).'
            Extras = @{
                'FSR.UpscalerIndex' = '0'; 'FSR.Fsr4Update' = 'true'; 'FSR.Fsr4ForceEnableInt8' = '1'; 'FSR.FsrAgilitySDKUpgrade' = 'true'
                'FrameGen.Enabled' = 'true'; 'FrameGen.FGInput' = 'upscaler'; 'FrameGen.FGOutput' = 'xefg'
                'NvApi.OverrideNvapiDll' = 'true'
            }
        },
        @{
            Id = 'rdna4-fsr4-fg-amd'; Name = 'AMD RDNA 4 (RX 9000) - FSR 4.0.2 (FP8) + FSR 4 ML FG'; Vendor = 'AMD'; Tier = 'RDNA4'; FgEnabled = $true; FgMode = 'FSR 4 ML FG'
            Dx12 = 'fsr31'; Dx11 = 'fsr31_12'; Vk = 'fsr31_12'
            DescEn = 'Native RDNA 4 (RX 9000): FSR 4.0.2 FP8 upscaling + ML Frame Gen + Anti-Lag 2.'
            DescPt = 'Nativo para RDNA 4 (RX 9000): upscaling FSR 4.0.2 FP8 + Frame Gen ML + Anti-Lag 2.'
            DescEs = 'Nativo para RDNA 4 (RX 9000): reescalado FSR 4.0.2 FP8 + Frame Gen ML + Anti-Lag 2.'
            Extras = @{
                'FSR.UpscalerIndex' = '0'; 'FSR.FGIndex' = '0'; 'FSR.Fsr4Update' = 'true'; 'FSR.Fsr4ForceEnableInt8' = '0'; 'FSR.FsrAgilitySDKUpgrade' = 'true'
                'FrameGen.Enabled' = 'true'; 'FrameGen.FGInput' = 'upscaler'; 'FrameGen.FGOutput' = 'fsrfg'
                'OptiFG.DisableHUDFix' = 'true'
                'NvApi.OverrideNvapiDll' = 'true'
            }
        },
        @{
            Id = 'arc-gen1-xess-xefg'; Name = 'Intel Arc 1st Gen (Alchemist A-Series) - XeSS + XeFG + XeLL'; Vendor = 'Intel'; Tier = 'Arc'; FgEnabled = $true; FgMode = 'Intel XeFG'
            Dx12 = 'xess'; Dx11 = 'xess'; Vk = 'xess'
            DescEn = 'Intel Arc A-Series (Alchemist): native XeSS + XeFG Frame Gen + XeLL low latency.'
            DescPt = 'Intel Arc Serie A (Alchemist): XeSS nativo + XeFG Frame Gen + XeLL baixa latencia.'
            DescEs = 'Intel Arc Serie A (Alchemist): XeSS nativo + XeFG Frame Gen + XeLL baja latencia.'
            Extras = @{
                'XeSS.BuildPipelines' = 'true'; 'XeSS.CreateHeaps' = 'true'
                'FrameGen.Enabled' = 'true'; 'FrameGen.FGInput' = 'upscaler'; 'FrameGen.FGOutput' = 'xefg'
                'NvApi.OverrideNvapiDll' = 'true'
                'Spoofing.UEIntelAtomics' = 'true'
            }
        },
        @{
            Id = 'arc-gen2-xess-xefg'; Name = 'Intel Arc 2nd Gen (Battlemage B-Series) - XeSS + XeFG + XeLL'; Vendor = 'Intel'; Tier = 'Arc'; FgEnabled = $true; FgMode = 'Intel XeFG'
            Dx12 = 'xess'; Dx11 = 'xess'; Vk = 'xess'
            DescEn = 'Intel Arc B-Series (Battlemage): native XeSS 2 + XeFG Frame Gen + XeLL low latency.'
            DescPt = 'Intel Arc Serie B (Battlemage): XeSS 2 nativo + XeFG Frame Gen + XeLL baixa latencia.'
            DescEs = 'Intel Arc Serie B (Battlemage): XeSS 2 nativo + XeFG Frame Gen + XeLL baja latencia.'
            Extras = @{
                'XeSS.BuildPipelines' = 'true'; 'XeSS.CreateHeaps' = 'true'
                'FrameGen.Enabled' = 'true'; 'FrameGen.FGInput' = 'upscaler'; 'FrameGen.FGOutput' = 'xefg'
                'NvApi.OverrideNvapiDll' = 'true'
                'Spoofing.UEIntelAtomics' = 'true'
            }
        },
        @{
            Id = 'arc-gen3-xess-xefg'; Name = 'Intel Arc 3rd Gen (Celestial / Xe3) - XeSS + XeFG + XeLL'; Vendor = 'Intel'; Tier = 'Arc'; FgEnabled = $true; FgMode = 'Intel XeFG'
            Dx12 = 'xess'; Dx11 = 'xess'; Vk = 'xess'
            DescEn = 'Intel Arc 3rd Gen (Celestial / Xe3): native XeSS + XeFG Frame Gen + XeLL low latency.'
            DescPt = 'Intel Arc 3a Geracao (Celestial / Xe3): XeSS nativo + XeFG Frame Gen + XeLL baixa latencia.'
            DescEs = 'Intel Arc 3a Generacion (Celestial / Xe3): XeSS nativo + XeFG Frame Gen + XeLL baja latencia.'
            Extras = @{
                'XeSS.BuildPipelines' = 'true'; 'XeSS.CreateHeaps' = 'true'
                'FrameGen.Enabled' = 'true'; 'FrameGen.FGInput' = 'upscaler'; 'FrameGen.FGOutput' = 'xefg'
                'NvApi.OverrideNvapiDll' = 'true'
                'Spoofing.UEIntelAtomics' = 'true'
            }
        },
        @{
            Id = 'nvidia-dlss-native'; Name = 'NVIDIA (RTX / GTX) - DLSS Native + Reflex'; Vendor = 'NVIDIA'; Tier = 'NVIDIA'; FgEnabled = $false; FgMode = 'None'
            Dx12 = 'dlss'; Dx11 = 'dlss'; Vk = 'dlss'
            DescEn = 'Native NVIDIA DLSS across DX12/DX11/Vulkan with DXGI spoofing disabled.'
            DescPt = 'NVIDIA DLSS nativo em DX12/DX11/Vulkan sem spoofing DXGI.'
            DescEs = 'NVIDIA DLSS nativo en DX12/DX11/Vulkan sin spoofing DXGI.'
            Extras = @{
                'DLSS.Enabled' = 'true'
                'NvApi.OverrideNvapiDll' = 'false'
                'Spoofing.Dxgi' = 'false'
            }
        },
        @{
            Id = 'dxvk-optiscaler-combo'; Name = 'DXVK + OptiScaler (DX11 x64 Combined Mode - winmm.dll)'; Vendor = 'AMD'; Tier = 'RDNA3'; FgEnabled = $false; FgMode = 'None'
            Dx12 = 'fsr31'; Dx11 = 'fsr31'; Vk = 'fsr31'
            DescEn = 'Combined DXVK + OptiScaler for 64-bit DX11 games: uses winmm.dll proxy, native DX11 FSR 3.1, and disables Frame Gen for stability.'
            DescPt = 'Modo combinado DXVK + OptiScaler para jogos DX11 64-bit: usa winmm.dll, FSR 3.1 nativo em DX11 e desativa Frame Gen para estabilidade.'
            DescEs = 'Modo combinado DXVK + OptiScaler para juegos DX11 64-bit: usa winmm.dll, FSR 3.1 nativo en DX11 y desactiva Frame Gen para estabilidad.'
            Extras = @{
                'FSR.UpscalerIndex' = '1'
                'FrameGen.Enabled' = 'false'
                'Inputs.UseFsr2Dx11Inputs' = 'true'
            }
        }
    )

    $built = New-Object System.Collections.Generic.List[object]
    foreach ($d in $defs) {
        $mon = Resolve-OptiScalerMonitorTarget -MonitorHz $MonitorHz -FrameGenEnabled $d.FgEnabled
        $secs = [ordered]@{
            Upscalers = [ordered]@{
                Dx12Upscaler   = $d.Dx12
                Dx11Upscaler   = $d.Dx11
                VulkanUpscaler = $d.Vk
            }
        }
        foreach ($ek in ($d.Extras.Keys | Sort-Object)) {
            $dot = $ek.IndexOf('.')
            $sName = $ek.Substring(0, $dot)
            $kName = $ek.Substring($dot + 1)
            if (-not $secs.Contains($sName)) { $secs[$sName] = [ordered]@{} }
            $secs[$sName][$kName] = $d.Extras[$ek]
        }
        if ($mon.FramerateLimit -ne 'auto') {
            $secs['Framerate'] = [ordered]@{ FramerateLimit = $mon.FramerateLimit }
        }
        $menuSec = [ordered]@{
            OverlayMenu = 'true'
            ShortcutKey = $ShortcutKey
        }
        if ($fgKey -ne 'auto') { $menuSec['FGShortcutKey'] = $fgKey }
        $secs['Menu'] = $menuSec

        $flat = [ordered]@{}
        foreach ($sn in $secs.Keys) {
            foreach ($kn in $secs[$sn].Keys) {
                $flat[("{0}.{1}" -f $sn, $kn)] = [string]$secs[$sn][$kn]
            }
        }

        [void]$built.Add([PSCustomObject]@{
            Id              = $d.Id
            Name            = $d.Name
            Vendor          = $d.Vendor
            Tier            = $d.Tier
            FrameGenEnabled = $d.FgEnabled
            FrameGenMode    = $d.FgMode
            DescriptionEn   = $d.DescEn
            DescriptionPt   = $d.DescPt
            DescriptionEs   = $d.DescEs
            MonitorTarget   = $mon
            Sections        = $secs
            FlatSettings    = $flat
        })
    }

    if ([string]::IsNullOrWhiteSpace($PresetId)) {
        return $built.ToArray()
    }

    $match = $built | Where-Object { $_.Id -eq $PresetId } | Select-Object -First 1
    if (-not $match) {
        throw [System.ArgumentException]::new(("Recommended OptiScaler preset '{0}' not found." -f $PresetId))
    }
    return $match
}

function Resolve-OptiScalerRecommendedPresetForGpu {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$Vendor,

        [Parameter()]
        [string]$GpuName,

        [Parameter()]
        [string]$Generation
    )

    $v = if ($Vendor) { $Vendor.Trim() } else { '' }
    $g = if ($GpuName) { $GpuName } else { '' }
    $gen = if ($Generation) { $Generation } else { '' }

    switch -Regex ($v) {
        '^AMD$' {
            $tier = Resolve-OptiScalerGpuTier -Vendor 'AMD' -GpuName $g -Generation $gen
            switch ($tier) {
                'RDNA4' { return 'rdna4-fsr4-fg-amd' }
                'RDNA3' { return 'rdna3-fsr4-fg-amd' }
                'RDNA2' { return 'rdna2-fsr4-fg-amd' }
                { $_ -in @('RDNA1', 'GCN') } { return 'rx580-fsr31-balanced' }
                default { return 'rdna3-fsr4-fg-amd' }
            }
        }
        '^Intel$' {
            if ($gen -match 'Xe3|Celestial' -or $g -match 'Arc\s*C\d{3}|Celestial') {
                return 'arc-gen3-xess-xefg'
            }
            if ($gen -match 'Xe2|Battlemage' -or $g -match 'Arc\s*B\d{3}|Battlemage') {
                return 'arc-gen2-xess-xefg'
            }
            return 'arc-gen1-xess-xefg'
        }
        '^NVIDIA$' {
            return 'nvidia-dlss-native'
        }
        default {
            return 'rdna3-fsr4-fg-amd'
        }
    }
}

function ConvertTo-OptiScalerDxvkConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Sections,

        [Parameter()]
        [string]$Vendor = 'AMD',

        [Parameter()]
        [string]$Tier = 'Auto',

        [Parameter()]
        [bool]$HasDxvkFpsCap = $false
    )

    $outSecs = [ordered]@{}
    foreach ($sn in $Sections.Keys) {
        $outSecs[$sn] = [ordered]@{}
        foreach ($kn in $Sections[$sn].Keys) {
            $outSecs[$sn][$kn] = [string]$Sections[$sn][$kn]
        }
    }

    if (-not $outSecs.Contains('Upscalers')) {
        $outSecs['Upscalers'] = [ordered]@{}
    }
    $dx11 = if ($outSecs['Upscalers'].Contains('Dx11Upscaler')) { [string]$outSecs['Upscalers']['Dx11Upscaler'] } else { 'auto' }
    if ($dx11 -in @('fsr31_12', 'ffx_12', 'xess_12', 'fsr22_12', 'fsr21_12', 'auto')) {
        $nativeDx11 = switch ($Vendor) {
            'Intel'  { if ($Tier -eq 'Arc') { 'xess' } else { 'fsr31' } }
            'NVIDIA' { 'dlss' }
            default  { if ($Tier -in @('GCN', 'RDNA1')) { 'fsr22' } else { 'fsr31' } }
        }
        $outSecs['Upscalers']['Dx11Upscaler'] = $nativeDx11
    }

    if ($outSecs.Contains('FSR')) {
        if ($outSecs['FSR']['UpscalerIndex'] -eq '0') {
            $outSecs['FSR']['UpscalerIndex'] = '1'
        }
        foreach ($k in @('Fsr4Update', 'Fsr4ForceEnableInt8', 'FsrAgilitySDKUpgrade', 'Fsr4GpuSupport', 'Fsr4Model', 'FGIndex')) {
            if ($outSecs['FSR'].Contains($k)) {
                $outSecs['FSR'].Remove($k)
            }
        }
    }

    $outSecs['FrameGen'] = [ordered]@{ Enabled = 'false' }
    foreach ($rmSec in @('FSRFG', 'OptiFG')) {
        if ($outSecs.Contains($rmSec)) {
            $outSecs.Remove($rmSec)
        }
    }

    if (-not $outSecs.Contains('Inputs')) {
        $outSecs['Inputs'] = [ordered]@{}
    }
    $outSecs['Inputs']['UseFsr2Dx11Inputs'] = 'true'

    if ($HasDxvkFpsCap -and $outSecs.Contains('Framerate')) {
        $outSecs.Remove('Framerate')
    }

    $flat = [ordered]@{}
    foreach ($sn in $outSecs.Keys) {
        foreach ($kn in $outSecs[$sn].Keys) {
            $flat[("{0}.{1}" -f $sn, $kn)] = [string]$outSecs[$sn][$kn]
        }
    }

    return [PSCustomObject]@{
        Sections     = $outSecs
        FlatSettings = $flat
    }
}
