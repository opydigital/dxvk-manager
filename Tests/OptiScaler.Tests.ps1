BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $script:RepoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $script:RepoRoot -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'OptiScaler Parser, Perfis por Marca e Configuracao (OptiScaler.ini)' {
    It 'gera perfil AMD FSR sempre na ultima versao suportada por cada geracao' {
        InModuleScope DXVKManager {
            $rdna4 = Get-OptiScalerVendorProfile -Vendor AMD -GpuName 'AMD Radeon RX 9070 XT' -Generation 'RDNA4'
            $rdna4.Tier | Should -Be 'RDNA4'
            $rdna4.Sections['Upscalers']['Dx12Upscaler'] | Should -Be 'fsr31'
            $rdna4.Sections['Upscalers']['Dx11Upscaler'] | Should -Be 'fsr31_12'
            $rdna4.Sections['FSR']['UpscalerIndex'] | Should -Be '0'
            $rdna4.Sections['FSR']['FGIndex'] | Should -Be '0'
            $rdna4.Sections['FSR']['Fsr4Update'] | Should -Be 'true'
            $rdna4.Sections['FSR']['Fsr4ForceEnableInt8'] | Should -Be '0'
            $rdna4.Sections['FSR']['FsrAgilitySDKUpgrade'] | Should -Be 'true'
            $rdna4.Sections['Menu']['ShortcutKey'] | Should -Be '0x24'

            $rdna3 = Get-OptiScalerVendorProfile -Vendor AMD -GpuName 'AMD Radeon RX 7900 XTX' -Generation 'RDNA3'
            $rdna3.Tier | Should -Be 'RDNA3'
            $rdna3.Sections['Upscalers']['Dx12Upscaler'] | Should -Be 'fsr31'
            $rdna3.Sections['Upscalers']['Dx11Upscaler'] | Should -Be 'fsr31_12'
            $rdna3.Sections['Upscalers']['VulkanUpscaler'] | Should -Be 'fsr31_12'
            $rdna3.Sections['FSR']['UpscalerIndex'] | Should -Be '0'
            $rdna3.Sections['FSR']['FGIndex'] | Should -Be '0'
            $rdna3.Sections['FSR']['Fsr4Update'] | Should -Be 'true'
            $rdna3.Sections['FSR']['Fsr4ForceEnableInt8'] | Should -Be '1'
            $rdna3.Sections['FSR']['FsrAgilitySDKUpgrade'] | Should -Be 'true'

            $rdna2 = Get-OptiScalerVendorProfile -Vendor AMD -GpuName 'AMD Radeon RX 6800 XT' -Generation 'RDNA2'
            $rdna2.Tier | Should -Be 'RDNA2'
            $rdna2.Sections['Upscalers']['Dx11Upscaler'] | Should -Be 'fsr31'
            $rdna2.Sections['FSR']['UpscalerIndex'] | Should -Be '1'

            $gcn = Get-OptiScalerVendorProfile -Vendor AMD -GpuName 'Radeon RX 580 Series' -Generation 'GCN4'
            $gcn.Tier | Should -Be 'GCN'
            $gcn.Sections['Upscalers']['Dx12Upscaler'] | Should -Be 'fsr31'
            $gcn.Sections['Upscalers']['Dx11Upscaler'] | Should -Be 'fsr22'
            $gcn.Sections['FSR']['UpscalerIndex'] | Should -Be '1'
        }
    }

    It 'gera perfil Intel XeSS (Arc nativo vs UHD/Xe DX11on12) e NVIDIA DLSS com atalho Home/End' {
        InModuleScope DXVKManager {
            $arc = Get-OptiScalerVendorProfile -Vendor Intel -GpuName 'Intel(R) Arc(TM) A770 Graphics' -Generation 'Xe-HPG'
            $arc.Tier | Should -Be 'Arc'
            (Resolve-OptiScalerGpuTier -Vendor Intel -GpuName 'Intel Graphics' -Generation 'Xe2-HPG') | Should -Be 'Arc'
            (Resolve-OptiScalerGpuTier -Vendor Intel -GpuName 'Intel Graphics' -Generation 'Xe3') | Should -Be 'Arc'
            $arc.Sections['Upscalers']['Dx12Upscaler'] | Should -Be 'xess'
            $arc.Sections['Upscalers']['Dx11Upscaler'] | Should -Be 'xess'
            $arc.Sections['Upscalers']['VulkanUpscaler'] | Should -Be 'xess'
            $arc.Sections['XeSS']['BuildPipelines'] | Should -Be 'true'
            $arc.Sections['Menu']['ShortcutKey'] | Should -Be '0x24'

            $uhd = Get-OptiScalerVendorProfile -Vendor Intel -GpuName 'Intel(R) UHD Graphics 630' -Generation 'Gen9.5'
            $uhd.Tier | Should -Be 'IntelStandard'
            $uhd.Sections['Upscalers']['Dx11Upscaler'] | Should -Be 'xess_12'

            $nv = Get-OptiScalerVendorProfile -Vendor NVIDIA -GpuName 'NVIDIA GeForce RTX 3080' -Generation 'Ampere' -ShortcutKey '0x23'
            $nv.Sections['Upscalers']['Dx12Upscaler'] | Should -Be 'dlss'
            $nv.Sections['Upscalers']['Dx11Upscaler'] | Should -Be 'dlss'
            $nv.Sections['Upscalers']['VulkanUpscaler'] | Should -Be 'dlss'
            $nv.Sections['DLSS']['Enabled'] | Should -Be 'true'
            $nv.Sections['NvApi']['OverrideNvapiDll'] | Should -Be 'false'
            $nv.Sections['Spoofing']['Dxgi'] | Should -Be 'false'
            $nv.Sections['Menu']['ShortcutKey'] | Should -Be '0x23'
            $nv.Sections['Menu']['FGShortcutKey'] | Should -Be '0x24'

            $amdRec = Get-OptiScalerRecommendedPreset -PresetId 'rdna3-fsr4-fg-amd'
            $amdRec.Sections['NvApi']['OverrideNvapiDll'] | Should -Be 'true'
            $nvRec = Get-OptiScalerRecommendedPreset -PresetId 'nvidia-dlss-native'
            $nvRec.Sections['NvApi']['OverrideNvapiDll'] | Should -Be 'false'
        }
    }

    It 'valida opcoes oficiais v0.9.5 em todas as secoes, rejeita chaves obsoletas e grava fakenvapi.ini preservando comentarios' {
        InModuleScope DXVKManager {
            $check = Test-OptiScalerConfigOption -Settings ([ordered]@{
                'FrameGen.Enabled'                    = 'true'
                'FrameGen.FGInput'                    = 'nukems'
                'FrameGen.FGOutput'                   = 'nukems'
                'OptiFG.HUDFix'                       = 'true'
                'Framerate.FramerateLimit'            = '45'
                'NvApi.OverrideNvapiDll'              = 'true'
                'NvApi.DisableFlipMetering'           = 'true'
                'NvApi.DontUseFakenvapiForXeLLOnNvidia' = 'true'
                'FSR.FGIndex'                         = '1'
                'FSR.Fsr4Update'                      = 'true'
                'FSR.Fsr4ForceEnableInt8'             = '1'
                'FSR.FsrAgilitySDKUpgrade'            = 'true'
                'V-Sync.OverrideVsync'                = 'true'
                'V-Sync.ForceVsync'                   = 'true'
                'Anisotropy.AnisotropyOverride'       = '16'
                'Mipmap.MipmapBiasOverride'           = '-1.0'
                'Sharpness.OverrideSharpness'         = 'true'
                'OutputScaling.Enabled'               = 'true'
                'CAS.Enabled'                         = 'true'
                'CAS.UseDepthAwareSharpen'            = 'true'
                'CAS.UseDASDepthAwareSharpen'         = 'true'
                'CAS.MotionSharpnessEnabled'          = 'true'
                'CAS.ContrastEnabled'                 = 'true'
                'Spoofing.SpoofHAGS'                  = 'true'
                'Inputs.EnableHotSwapping'            = 'true'
                'Plugins.LoadAsiPlugins'              = 'true'
                'Menu.FGShortcutKey'                  = '0x24'
                'Menu.ExtendedLimits'                 = 'true'
            })
            $check.Rejected.Count | Should -Be 0
            $check.Accepted.Count | Should -Be 28

            $obsolete = Test-OptiScalerConfigOption -Settings ([ordered]@{
                'Sharpness.Shader'            = 'opti'
                'FrameGen.FGNvngxReplacement' = 'Nukems'
                'V-Sync.VulkanPresentMode'    = '2'
                'Menu.FpsOverlayShowRatio'    = 'true'
                'fakenvapi.LowLatencyOutput'  = '3'
            })
            $obsolete.Accepted.Count | Should -Be 0
            $obsolete.Rejected.Count | Should -Be 5
        }

        $fakeGameDir = Join-Path -Path $TestDrive -ChildPath 'FakeNvapiGame'
        New-Item -ItemType Directory -Path $fakeGameDir -Force | Out-Null
        InModuleScope DXVKManager -Parameters @{ GameDir = $fakeGameDir } {
            param($GameDir)
            $r1 = Set-FakeNvapiConfig -GamePath $GameDir -TargetDir $GameDir -Settings ([ordered]@{
                force_latencyflex = '0'
                latencyflex_mode  = '0'
                force_reflex      = '2'
            }) -Confirm:$false
            $raw1 = [System.IO.File]::ReadAllText($r1.ConfigPath, [System.Text.Encoding]::UTF8)
            $raw1 | Should -Match 'enable_logs=1'
            $raw1 | Should -Match 'force_latencyflex=0'
            $raw1 | Should -Match 'force_reflex=2'

            $customFake = @(
                '; Custom fakenvapi comment',
                '[fakenvapi]',
                'enable_logs=0',
                'force_latencyflex=0',
                'latencyflex_mode=0',
                'force_reflex=0'
            ) -join "`r`n"
            [System.IO.File]::WriteAllText($r1.ConfigPath, $customFake, (New-Object System.Text.UTF8Encoding($false)))

            [void](Set-FakeNvapiConfig -GamePath $GameDir -TargetDir $GameDir -Settings ([ordered]@{
                force_latencyflex = '1'
                latencyflex_mode  = '2'
                force_reflex      = '1'
            }) -Confirm:$false)
            $raw2 = [System.IO.File]::ReadAllText($r1.ConfigPath, [System.Text.Encoding]::UTF8)
            $raw2 | Should -Match '; Custom fakenvapi comment'
            $raw2 | Should -Match 'enable_logs=0'
            $raw2 | Should -Match 'force_latencyflex=1'
            $raw2 | Should -Match 'latencyflex_mode=2'
            $raw2 | Should -Match 'force_reflex=1'
        }

        $comp = Get-CompatComponent | Where-Object { $_.id -eq 'optiscaler' } | Select-Object -First 1
        $comp | Should -Not -BeNullOrEmpty
        $comp.raw.sourceUrl | Should -Be 'https://github.com/OptiScaler/OptiScaler'
        $comp.raw.repo | Should -Be 'OptiScaler/OptiScaler'
        $comp.raw.conflicts | Should -Not -Contain 'dxvk'
    }

    It 'suporta modo combinado DXVK + OptiScaler (sanitizacao DX11, winmm.dll e bloqueio x32)' {
        InModuleScope DXVKManager {
            $p = Get-OptiScalerRecommendedPreset -PresetId 'rdna3-fsr4-fg-xess' -MonitorHz 120
            $sanitized = ConvertTo-OptiScalerDxvkConfig -Sections $p.Sections -Vendor 'AMD' -Tier 'RDNA3' -HasDxvkFpsCap $true
            $sanitized.Sections['Upscalers']['Dx11Upscaler'] | Should -Be 'fsr31'
            $sanitized.Sections['FrameGen']['Enabled'] | Should -Be 'false'
            $sanitized.Sections['Inputs']['UseFsr2Dx11Inputs'] | Should -Be 'true'
            $sanitized.Sections.Contains('Framerate') | Should -Be $false
            $sanitized.Sections.Contains('OptiFG') | Should -Be $false
        }

        # Teste real de coexistencia DXVK (dxgi.dll + d3d11.dll) + OptiScaler (winmm.dll) em jogo x64
        $game64 = Join-Path -Path $TestDrive -ChildPath 'ComboGame64'
        New-Item -ItemType Directory -Path $game64 -Force | Out-Null
        $exe64 = Join-Path -Path $game64 -ChildPath 'game64.exe'
        New-MockPEFile -Path $exe64 -Architecture x64 -ImportedDlls @('d3d11.dll')

        $dxvkStage = Join-Path -Path $TestDrive -ChildPath 'dxvk_pkg'
        New-Item -ItemType Directory -Path $dxvkStage -Force | Out-Null
        New-MockPEFile -Path (Join-Path -Path $dxvkStage -ChildPath 'dxgi.dll') -Architecture x64
        New-MockPEFile -Path (Join-Path -Path $dxvkStage -ChildPath 'd3d11.dll') -Architecture x64
        $dxvkZip = Join-Path -Path $TestDrive -ChildPath 'dxvk64.zip'
        Compress-Archive -Path (Join-Path $dxvkStage '*') -DestinationPath $dxvkZip -Force

        $optiStage = Join-Path -Path $TestDrive -ChildPath 'opti_pkg'
        New-Item -ItemType Directory -Path $optiStage -Force | Out-Null
        New-MockPEFile -Path (Join-Path -Path $optiStage -ChildPath 'OptiScaler.dll') -Architecture x64
        New-MockPEFile -Path (Join-Path -Path $optiStage -ChildPath 'libxess.dll') -Architecture x64
        New-MockPEFile -Path (Join-Path -Path $optiStage -ChildPath 'amd_fidelityfx_dx12.dll') -Architecture x64
        New-MockPEFile -Path (Join-Path -Path $optiStage -ChildPath 'amd_fidelityfx_upscaler_dx12.dll') -Architecture x64
        New-MockPEFile -Path (Join-Path -Path $optiStage -ChildPath 'fakenvapi.dll') -Architecture x64
        Set-Content -LiteralPath (Join-Path -Path $optiStage -ChildPath 'fakenvapi.ini') -Value '[fakenvapi]' -Encoding ASCII
        $optiAgilityDir = Join-Path -Path $optiStage -ChildPath 'D3D12_Optiscaler'
        New-Item -ItemType Directory -Path $optiAgilityDir -Force | Out-Null
        New-MockPEFile -Path (Join-Path -Path $optiAgilityDir -ChildPath 'D3D12Core.dll') -Architecture x64
        $optiZip = Join-Path -Path $TestDrive -ChildPath 'opti64.zip'
        Compress-Archive -Path (Join-Path $optiStage '*') -DestinationPath $optiZip -Force

        $origFfxPath = Join-Path -Path $game64 -ChildPath 'amd_fidelityfx_dx12.dll'
        $origFfxBytes = [byte[]]@(0x4D, 0x5A, 0x90, 0x00, 0x01, 0x02, 0x03, 0x04)
        [System.IO.File]::WriteAllBytes($origFfxPath, $origFfxBytes)
        $origFfxSha = (Get-FileHash -LiteralPath $origFfxPath -Algorithm SHA256).Hash.ToLowerInvariant()

        Mock -ModuleName DXVKManager Get-CompatCapability {
            return [PSCustomObject]@{
                Gpus = @([PSCustomObject]@{ Index = 0; Name = 'AMD RX 7800 XT'; VendorId = '1002'; DeviceId = '747E'; Vendor = 'AMD'; DriverVersion = '31.0'; DriverAgeDays = 10; Generation = 'RDNA3'; WindowsVulkanCeiling = '1.3'; KnownNotes = $null; IsIntegrated = $false })
                ActiveAdapter = [PSCustomObject]@{ Name = 'AMD RX 7800 XT'; VendorId = '1002'; DeviceId = '747E'; Vendor = 'AMD'; Generation = 'RDNA3'; DriverVersion = '31.0' }
                VulkanPresent = $true; VulkanApiVersionMax = '1.3.280'
                Extensions = @('VK_KHR_swapchain', 'VK_KHR_timeline_semaphore')
                RegisteredIcds = @(); IsSoftwareRasterizer = $false; IsHybrid = $false
                DriverAgeDays = 10; Warnings = @(); RecommendedTrack = 'modern'; TrackReason = 'ok'; ProbeSource = 'mock'
            }
        }

        [void](Install-CompatLayer -GamePath $game64 -ExePath $exe64 -Component 'dxvk' -LocalPackage $dxvkZip -NonInteractive -Force -Confirm:$false)
        $resOpti = Install-CompatLayer -GamePath $game64 -ExePath $exe64 -Component 'optiscaler' -LocalPackage $optiZip -NonInteractive -Force -Confirm:$false

        Test-Path -LiteralPath (Join-Path $game64 'dxgi.dll') | Should -Be $true
        Test-Path -LiteralPath (Join-Path $game64 'd3d11.dll') | Should -Be $true
        Test-Path -LiteralPath (Join-Path $game64 'winmm.dll') | Should -Be $true
        Test-Path -LiteralPath (Join-Path $game64 'libxess.dll') | Should -Be $true
        Test-Path -LiteralPath (Join-Path $game64 'amd_fidelityfx_upscaler_dx12.dll') | Should -Be $true
        Test-Path -LiteralPath (Join-Path $game64 'fakenvapi.dll') | Should -Be $true
        Test-Path -LiteralPath (Join-Path $game64 'fakenvapi.ini') | Should -Be $true
        Test-Path -LiteralPath (Join-Path $game64 'D3D12_Optiscaler\D3D12Core.dll') | Should -Be $true
        $resOpti.Components | Should -Contain 'optiscaler'

        $stack = Get-CompatStack -GamePath $game64
        ($stack.Layers | Select-Object -ExpandProperty componentId) | Should -Contain 'dxvk'
        ($stack.Layers | Select-Object -ExpandProperty componentId) | Should -Contain 'optiscaler'
        $stack.Slots.'dxgi.dll'.owner | Should -Be 'dxvk'
        $stack.Slots.'winmm.dll'.owner | Should -Be 'optiscaler'

        [void](Uninstall-CompatLayer -GamePath $game64 -Force -Confirm:$false)
        Test-Path -LiteralPath (Join-Path $game64 'winmm.dll') | Should -Be $false
        Test-Path -LiteralPath (Join-Path $game64 'dxgi.dll') | Should -Be $false
        Test-Path -LiteralPath (Join-Path $game64 'libxess.dll') | Should -Be $false
        Test-Path -LiteralPath (Join-Path $game64 'D3D12_Optiscaler') | Should -Be $false
        Test-Path -LiteralPath $origFfxPath | Should -Be $true
        (Get-FileHash -LiteralPath $origFfxPath -Algorithm SHA256).Hash.ToLowerInvariant() | Should -Be $origFfxSha

        # Bloqueio x32 para OptiScaler (exit 23)
        $game32 = Join-Path -Path $TestDrive -ChildPath 'ComboGame32'
        New-Item -ItemType Directory -Path $game32 -Force | Out-Null
        $exe32 = Join-Path -Path $game32 -ChildPath 'game32.exe'
        New-MockPEFile -Path $exe32 -Architecture x32 -ImportedDlls @('d3d11.dll')
        $err32 = $null
        try {
            [void](Install-CompatLayer -GamePath $game32 -ExePath $exe32 -Component 'optiscaler' -LocalPackage $optiZip -NonInteractive -Force -Confirm:$false)
        }
        catch { $err32 = $_ }
        $err32 | Should -Not -BeNullOrEmpty
        (Get-CompatErrorExitCode -ErrorRecord $err32) | Should -Be 23

        $errCombo32 = $null
        try {
            [void](Install-CompatLayer -GamePath $game32 -ExePath $exe32 -Component 'dxvk+optiscaler' -NonInteractive -Force -Confirm:$false)
        }
        catch { $errCombo32 = $_ }
        $errCombo32 | Should -Not -BeNullOrEmpty
        (Get-CompatErrorExitCode -ErrorRecord $errCombo32) | Should -Be 23

        # Bloqueio de DXVK / dxvk+optiscaler em jogo DirectX 12 sem -Force (exit 24)
        $gameDx12 = Join-Path -Path $TestDrive -ChildPath 'Dx12BlockedGame'
        New-Item -ItemType Directory -Path $gameDx12 -Force | Out-Null
        $exeDx12 = Join-Path -Path $gameDx12 -ChildPath 'Game12.exe'
        [void](New-MockPEFile -Path $exeDx12 -Architecture x64 -ImportedDlls @('dxgi.dll', 'd3d11.dll'))
        [System.IO.File]::WriteAllBytes((Join-Path -Path $gameDx12 -ChildPath 'amd_fidelityfx_dx12.dll'), [byte[]]@(0x4D, 0x5A, 0x90, 0x00))
        $errDx12 = $null
        try {
            [void](Install-CompatLayer -GamePath $gameDx12 -ExePath $exeDx12 -Component 'dxvk+optiscaler' -NonInteractive -Confirm:$false)
        }
        catch { $errDx12 = $_ }
        $errDx12 | Should -Not -BeNullOrEmpty
        (Get-CompatErrorExitCode -ErrorRecord $errDx12) | Should -Be 24
        $errDx12.Exception.Message | Should -Match 'DirectX 12'
    }

    It 'disponibiliza presets recomendados para RX580, RDNA2 (FSR4+AMD/XeSS FG e FSR3.1+AMD), RDNA3, RDNA4 e Arc Gen1/2/3' {
        InModuleScope DXVKManager {
            $all = Get-OptiScalerRecommendedPreset
            $all.Count | Should -Be 13

            (Resolve-OptiScalerRecommendedPresetForGpu -Vendor AMD -GpuName 'Radeon RX 9070 XT' -Generation 'RDNA4') | Should -Be 'rdna4-fsr4-fg-amd'
            (Resolve-OptiScalerRecommendedPresetForGpu -Vendor AMD -GpuName 'Radeon RX 7900 XTX' -Generation 'RDNA3') | Should -Be 'rdna3-fsr4-fg-amd'
            (Resolve-OptiScalerRecommendedPresetForGpu -Vendor AMD -GpuName 'Radeon RX 6800 XT' -Generation 'RDNA2') | Should -Be 'rdna2-fsr4-fg-amd'
            (Resolve-OptiScalerRecommendedPresetForGpu -Vendor AMD -GpuName 'Radeon RX 580' -Generation 'GCN4') | Should -Be 'rx580-fsr31-balanced'
            (Resolve-OptiScalerRecommendedPresetForGpu -Vendor Intel -GpuName 'Intel Arc A770' -Generation 'Xe-HPG') | Should -Be 'arc-gen1-xess-xefg'
            (Resolve-OptiScalerRecommendedPresetForGpu -Vendor Intel -GpuName 'Intel Arc B580' -Generation 'Xe2-HPG') | Should -Be 'arc-gen2-xess-xefg'
            (Resolve-OptiScalerRecommendedPresetForGpu -Vendor NVIDIA -GpuName 'RTX 3080' -Generation 'Ampere') | Should -Be 'nvidia-dlss-native'

            $rx580 = Get-OptiScalerRecommendedPreset -PresetId 'rx580-fsr31-balanced'
            $rx580.Sections['Upscalers']['Dx11Upscaler'] | Should -Be 'fsr22'
            $rx580.Sections['NvApi']['OverrideNvapiDll'] | Should -Be 'true'

            $r2Amd = Get-OptiScalerRecommendedPreset -PresetId 'rdna2-fsr4-fg-amd'
            $r2Amd.Sections['FSR']['Fsr4Update'] | Should -Be 'true'
            $r2Amd.Sections['FSR']['Fsr4ForceEnableInt8'] | Should -Be '2'
            $r2Amd.Sections['FSR']['FsrAgilitySDKUpgrade'] | Should -Be 'true'
            $r2Amd.Sections['FrameGen']['FGOutput'] | Should -Be 'fsrfg'

            $r2Xess = Get-OptiScalerRecommendedPreset -PresetId 'rdna2-fsr4-fg-xess'
            $r2Xess.Sections['FSR']['Fsr4Update'] | Should -Be 'true'
            $r2Xess.Sections['FSR']['Fsr4ForceEnableInt8'] | Should -Be '2'
            $r2Xess.Sections['FrameGen']['FGOutput'] | Should -Be 'xefg'

            $r2Fsr31 = Get-OptiScalerRecommendedPreset -PresetId 'rdna2-fsr31-fg-amd'
            $r2Fsr31.Sections['FSR']['UpscalerIndex'] | Should -Be '1'
            $r2Fsr31.Sections['FrameGen']['FGOutput'] | Should -Be 'fsrfg'

            $r3Amd = Get-OptiScalerRecommendedPreset -PresetId 'rdna3-fsr4-fg-amd'
            $r3Amd.Sections['FSR']['Fsr4ForceEnableInt8'] | Should -Be '1'
            $r3Amd.Sections['FrameGen']['FGOutput'] | Should -Be 'fsrfg'
            $r3Xess = Get-OptiScalerRecommendedPreset -PresetId 'rdna3-fsr4-fg-xess'
            $r3Xess.Sections['FSR']['Fsr4ForceEnableInt8'] | Should -Be '1'
            $r3Xess.Sections['FrameGen']['FGOutput'] | Should -Be 'xefg'

            $r4 = Get-OptiScalerRecommendedPreset -PresetId 'rdna4-fsr4-fg-amd'
            $r4.Sections['FSR']['FGIndex'] | Should -Be '0'
            $r4.Sections['FSR']['Fsr4Update'] | Should -Be 'true'
            $r4.Sections['FSR']['Fsr4ForceEnableInt8'] | Should -Be '0'
            $r4.Sections['FrameGen']['FGOutput'] | Should -Be 'fsrfg'

            foreach ($arcId in @('arc-gen1-xess-xefg', 'arc-gen2-xess-xefg', 'arc-gen3-xess-xefg')) {
                $arcP = Get-OptiScalerRecommendedPreset -PresetId $arcId
                $arcP.Sections['Upscalers']['Dx12Upscaler'] | Should -Be 'xess'
                $arcP.Sections['FrameGen']['FGOutput'] | Should -Be 'xefg'
                $arcP.Sections['Spoofing']['UEIntelAtomics'] | Should -Be 'true'
            }
        }
    }

    It 'calcula metas de desempenho corretas para monitores 60Hz a 165Hz com e sem FrameGen' {
        InModuleScope DXVKManager {
            $cases = @(
                @{ Hz = 60;  Fg = '30'; Nat = '60' },
                @{ Hz = 75;  Fg = '37'; Nat = '75' },
                @{ Hz = 90;  Fg = '45'; Nat = '90' },
                @{ Hz = 100; Fg = '50'; Nat = '100' },
                @{ Hz = 120; Fg = '60'; Nat = '120' },
                @{ Hz = 144; Fg = '72'; Nat = '144' },
                @{ Hz = 165; Fg = '82'; Nat = '165' }
            )
            foreach ($c in $cases) {
                (Resolve-OptiScalerMonitorTarget -MonitorHz $c.Hz -FrameGenEnabled $true).FramerateLimit | Should -Be $c.Fg
                (Resolve-OptiScalerMonitorTarget -MonitorHz $c.Hz -FrameGenEnabled $false).FramerateLimit | Should -Be $c.Nat
            }
            $p120 = Get-OptiScalerRecommendedPreset -PresetId 'rdna3-fsr4-fg-xess' -MonitorHz 120
            $p120.Sections['Framerate']['FramerateLimit'] | Should -Be '60'
        }
    }

    It 'faz parse de OptiScaler.ini existente preservando comentarios e secoes nao relacionadas ao gravar' {
        $gameDir = Join-Path -Path $TestDrive -ChildPath 'OptiGame'
        New-Item -ItemType Directory -Path $gameDir -Force | Out-Null

        $initialIni = @(
            '; User custom header comment',
            '[Upscalers]',
            'Dx12Upscaler=auto',
            'Dx11Upscaler=auto',
            '',
            '[Menu]',
            '; Keep this comment',
            'ShortcutKey=0x2D',
            '',
            '[Spoofing]',
            'SpoofHAGS=true'
        ) -join "`r`n"
        $iniPath = Join-Path -Path $gameDir -ChildPath 'OptiScaler.ini'
        [System.IO.File]::WriteAllText($iniPath, $initialIni, (New-Object System.Text.UTF8Encoding($false)))

        InModuleScope DXVKManager -Parameters @{ IniPath = $iniPath } {
            param($IniPath)
            $parsed = ConvertFrom-OptiScalerIni -Path $IniPath
            $parsed['Upscalers']['Dx12Upscaler'] | Should -Be 'auto'
            $parsed['Menu']['ShortcutKey'] | Should -Be '0x2D'
            $parsed['Spoofing']['SpoofHAGS'] | Should -Be 'true'
        }

        $res = New-CompatConfig -GamePath $gameDir -Component optiscaler -Preset optiscaler-amd -Confirm:$false
        $res.ConfigPath | Should -Be $iniPath
        $updated = [System.IO.File]::ReadAllText($iniPath, [System.Text.Encoding]::UTF8)

        $updated | Should -Match '; User custom header comment'
        $updated | Should -Match '; Keep this comment'
        $updated | Should -Match '\[Spoofing\]'
        $updated | Should -Match 'SpoofHAGS=true'
        $updated | Should -Match 'Dx12Upscaler=fsr31'
        $updated | Should -Match 'Dx11Upscaler=fsr31'
        $updated | Should -Match 'VulkanUpscaler=fsr31'
        $updated | Should -Match 'ShortcutKey=0x24'
        $updated | Should -Match 'OverlayMenu=true'
    }
}
