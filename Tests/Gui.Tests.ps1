BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $script:RepoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $script:RepoRoot -ChildPath 'DXVKManager.psd1') -Force
}

Describe 'WPF GUI (Show-CompatGui) e Console Maximizer Seguro' {
    It 'UI\MainWindow.xaml e XML valido' {
        $xamlPath = Join-Path -Path (Join-Path -Path $script:RepoRoot -ChildPath 'UI') -ChildPath 'MainWindow.xaml'
        Test-Path -LiteralPath $xamlPath -PathType Leaf | Should -Be $true
        { [xml](Get-Content -LiteralPath $xamlPath -Raw -Encoding UTF8) } | Should -Not -Throw
    }

    It 'Set-CompatConsoleMaximized respeita DXVKMANAGER_NO_MAXIMIZE sem erro' {
        InModuleScope DXVKManager {
            $env:DXVKMANAGER_NO_MAXIMIZE = '1'
            (Set-CompatConsoleMaximized) | Should -Be $false
        }
    }

    It 'Start-DXVKManager.cmd nao usa ponto-e-virgula no wt.exe e nao maximiza o console' {
        $cmdPath = Join-Path -Path $script:RepoRoot -ChildPath 'Start-DXVKManager.cmd'
        $rawCmd = Get-Content -LiteralPath $cmdPath -Raw
        $wtLine = ($rawCmd -split "`r?`n" | Where-Object { $_ -match 'wt\.exe' } | Select-Object -First 1)
        $wtLine | Should -Not -BeNullOrEmpty
        $wtLine | Should -Not -Match ';'
        $rawCmd | Should -Not -Match 'wt\.exe\s+-M'
        $rawCmd | Should -Not -Match 'start\s+""\s+/max'

        $menuPath = Join-Path -Path (Join-Path -Path $script:RepoRoot -ChildPath 'Public') -ChildPath 'Show-CompatMenu.ps1'
        $menuRaw = Get-Content -LiteralPath $menuPath -Raw -Encoding UTF8
        $menuRaw | Should -Not -Match 'Set-CompatConsoleMaximized'
    }

    It 'carrega nova GUI com sidebar, otimizacoes Intel/AMD/NVIDIA e troca de idioma en-us e pt-br' {
        if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne [System.Threading.ApartmentState]::STA) {
            Set-ItResult -Skipped -Because 'WPF requer thread STA'
            return
        }

        $gui = Show-CompatGui -Language 'en-us' -NoShow
        try {
            $gui.Window | Should -Not -BeNullOrEmpty
            $gui.Controls['txtGamePath'] | Should -Not -BeNullOrEmpty
            $gui.Controls['cmbLanguage'] | Should -Not -BeNullOrEmpty
            $gui.Controls['cmbTargetExe'] | Should -Not -BeNullOrEmpty
            $gui.Controls['dgCandidates'] | Should -Not -BeNullOrEmpty
            $gui.Controls['dgSlots'] | Should -Not -BeNullOrEmpty
            $gui.Controls['dgGpus'] | Should -Not -BeNullOrEmpty
            $gui.Controls['cmbComponent'].Items.Count | Should -BeGreaterThan 1
            $gui.Controls['cmbComponent'].Items | Should -Contain 'dxvk+optiscaler'
            $gui.Controls['cmbComponent'].Items | Should -Contain 'dxwrapper'
            $gui.Controls['cmbComponent'].Items | Should -Not -Contain 'vkd3d-proton'
            $gui.Controls['cmbComponent'].Items | Should -Not -Contain 'vkd3d-proton+optiscaler'
            $gui.Controls['cmbComponent'].SelectedItem = 'dxvk+optiscaler'
            $gui.Controls['txtComponentHelp'].Text | Should -Match 'Combined Mode'
            $gui.Controls['cmbComponent'].SelectedItem = 'dxwrapper'
            $gui.Controls['txtComponentHelp'].Text | Should -Match 'DirectX 1'
            $gui.Controls['cmbComponent'].SelectedIndex = 0
            $gui.Controls['cmbPreset'].Items.Count | Should -BeGreaterThan 1
            $gui.Controls['pbBusy'].Visibility.ToString() | Should -Be 'Collapsed'
            $gui.Controls['txtLog'].Visibility.ToString() | Should -Be 'Collapsed'
            $gui.Controls['btnNavHome'].Content | Should -Be 'Quick Setup'
            $gui.Controls['btnNavOptimize'].Content | Should -Be 'DXVK Optimizations'
            $gui.Controls['btnNavOptiScaler'].Content | Should -Be 'OptiScaler'
            $gui.Controls['lblStep1Title'].Text | Should -Be '1. Select Your Game'
            $gui.Controls['txtOptPreview'].Text | Should -Match 'dxvk\.enableGraphicsPipelineLibrary'
            $gui.Controls['cmbOptFpsCap'].Items.Content | Should -Contain '30'
            $gui.Controls['cmbOptFpsCap'].Items.Content | Should -Contain '45'
            $gui.Controls['cmbOsShortcutKey'].SelectedItem.Tag | Should -Be '0x24'
            $gui.Controls['cmbOsShortcutKey'].Items.Tag | Should -Contain '0x23'
            $gui.Controls['cmbOsFpsLimit'].Items.Content | Should -Contain '30'
            $gui.Controls['cmbOsFpsLimit'].Items.Content | Should -Contain '45'
            $gui.Controls['txtOsPreview'].Text | Should -Match '\[Upscalers\]'
            $gui.Controls['txtOsPreview'].Text | Should -Match 'ShortcutKey=0x24'
            $gui.Controls['pnlOsTabUpscaling'].Visibility.ToString() | Should -Be 'Visible'
            $gui.Controls['pnlOsTabFrameGen'].Visibility.ToString() | Should -Be 'Collapsed'
            $gui.Controls['btnOsTabFrameGen'].RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            $gui.Controls['pnlOsTabFrameGen'].Visibility.ToString() | Should -Be 'Visible'
            $gui.Controls['pnlOsTabUpscaling'].Visibility.ToString() | Should -Be 'Collapsed'
            $gui.Controls['btnOsTabUpscaling'].RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))

            $gui.Controls['cmbOsRecommendedPreset'].Items.Count | Should -Be 13
            $gui.Controls['pnlOsAdvancedWrap'].Visibility.ToString() | Should -Be 'Collapsed'
            $gui.Controls['btnOsToggleAdvanced'].RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            $gui.Controls['pnlOsAdvancedWrap'].Visibility.ToString() | Should -Be 'Visible'
            $gui.Controls['btnOsToggleAdvanced'].RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            $gui.Controls['pnlOsAdvancedWrap'].Visibility.ToString() | Should -Be 'Collapsed'

            $gui.Controls['cmbOsMonitorHz'].Items.Tag | Should -Contain '60'
            $gui.Controls['cmbOsMonitorHz'].Items.Tag | Should -Contain '75'
            $gui.Controls['cmbOsMonitorHz'].Items.Tag | Should -Contain '90'
            $gui.Controls['cmbOsMonitorHz'].Items.Tag | Should -Contain '100'
            $gui.Controls['cmbOsMonitorHz'].Items.Tag | Should -Contain '120'
            $gui.Controls['cmbOsMonitorHz'].Items.Tag | Should -Contain '144'
            $gui.Controls['cmbOsMonitorHz'].Items.Tag | Should -Contain '165'

            # Selecionar RDNA3 FSR4 + XeSS FG e clicar em 144 Hz + End (0x23)
            $idxR3 = for ($i = 0; $i -lt $gui.Controls['cmbOsRecommendedPreset'].Items.Count; $i++) {
                if ($gui.Controls['cmbOsRecommendedPreset'].Items[$i].Tag -eq 'rdna3-fsr4-fg-xess') { $i; break }
            }
            $gui.Controls['cmbOsRecommendedPreset'].SelectedIndex = $idxR3
            $gui.Controls['btnOsHz144'].RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            $gui.Controls['btnOsKeyEnd'].RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            $gui.Controls['txtOsPreview'].Text | Should -Match 'FramerateLimit=72'
            $gui.Controls['txtOsPreview'].Text | Should -Match 'FGOutput=xefg'
            $gui.Controls['txtOsPreview'].Text | Should -Match 'ShortcutKey=0x23'
            $gui.Controls['txtOsPreview'].Text | Should -Match 'FGShortcutKey=0x24'
            $gui.Controls['txtOsQuickSummary'].Text | Should -Match '144 Hz'

            # Ativar Modo Combinado DXVK + OptiScaler -> winmm.dll + DX11 seguro + FG desativado
            $gui.Controls['chkOsDxvkCombo'].IsChecked = $true
            $gui.Controls['cmbOsProxyDll'].SelectedItem.Content | Should -Be 'winmm.dll'
            $gui.Controls['txtOsPreview'].Text | Should -Match 'Dx11Upscaler=fsr31'
            $gui.Controls['txtOsPreview'].Text | Should -Match 'Enabled=false'
            $gui.Controls['txtOsPreview'].Text | Should -Match 'UseFsr2Dx11Inputs=true'
            $gui.Controls['chkOsDxvkCombo'].IsChecked = $false

            # Selecionar preset combinado e depois trocar para outro preset deve desmarcar chkOsDxvkCombo
            $idxCombo = for ($i = 0; $i -lt $gui.Controls['cmbOsRecommendedPreset'].Items.Count; $i++) {
                if ($gui.Controls['cmbOsRecommendedPreset'].Items[$i].Tag -eq 'dxvk-optiscaler-combo') { $i; break }
            }
            $gui.Controls['cmbOsRecommendedPreset'].SelectedIndex = $idxCombo
            $gui.Controls['chkOsDxvkCombo'].IsChecked | Should -Be $true
            $gui.Controls['cmbOsProxyDll'].SelectedItem.Content | Should -Be 'winmm.dll'

            $gui.Controls['cmbOsRecommendedPreset'].SelectedIndex = $idxR3
            $gui.Controls['chkOsDxvkCombo'].IsChecked | Should -Be $false
            $gui.Controls['cmbOsProxyDll'].SelectedItem.Content | Should -Be 'auto'

            # Alternar idioma para pt-br via ComboBox
            $gui.Controls['cmbLanguage'].SelectedIndex = 1
            $gui.Controls['btnPurgeAll'].Content | Should -Be 'Remocao Completa'
            $gui.Controls['btnNavHome'].Content | Should -Be 'Inicio Rapido'
            $gui.Controls['btnNavOptimize'].Content | Should -Be 'Otimizacoes DXVK'
            $gui.Controls['btnOsTabLatency'].Content | Should -Be 'Latencia'
            $gui.Controls['btnOsTabMenu'].Content | Should -Be 'Menu e Teclas'
            $gui.Controls['txtOsQuickSummary'].Text | Should -Match 'Pronto para salvar:'
            $gui.Controls['lblStep1Title'].Text | Should -Be '1. Escolha o Jogo'
            $gui.Controls['cmbComponent'].SelectedItem = 'dxvk+optiscaler'
            $gui.Controls['txtComponentHelp'].Text | Should -Match 'Modo Combinado'

            # Alternar idioma para es-es via ComboBox
            $gui.Controls['cmbLanguage'].SelectedIndex = 2
            $gui.Controls['btnNavHome'].Content | Should -Be 'Inicio Rapido'
            $gui.Controls['btnNavOptimize'].Content | Should -Be 'Optimizaciones DXVK'
            $gui.Controls['btnOsTabLatency'].Content | Should -Be 'Latencia'
            $gui.Controls['btnOsTabMenu'].Content | Should -Be 'Menu y Teclas'
            $gui.Controls['txtOsQuickSummary'].Text | Should -Match 'Listo para guardar:'
            $gui.Controls['lblStep1Title'].Text | Should -Be '1. Selecciona Tu Juego'
            $gui.Controls['cmbComponent'].SelectedItem = 'dxvk+optiscaler'
            $gui.Controls['txtComponentHelp'].Text | Should -Match 'Modo Combinado'

            # Restaurar para en-us
            $gui.Controls['cmbLanguage'].SelectedIndex = 0
            $gui.Controls['cmbComponent'].SelectedIndex = 0
            $gui.Controls['btnNavHome'].Content | Should -Be 'Quick Setup'
        }
        finally {
            if ($gui -and $gui.Window) {
                $gui.Window.Close()
            }
        }
    }

    It 'atualiza o preview e faz round-trip save/load para todos os controles das 6 abas avancadas do OptiScaler e fakenvapi.ini' {
        if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne [System.Threading.ApartmentState]::STA) {
            Set-ItResult -Skipped -Because 'WPF requer thread STA'
            return
        }

        $roundTripDir = Join-Path -Path $TestDrive -ChildPath 'OptiGuiRoundTrip'
        New-Item -ItemType Directory -Path $roundTripDir -Force | Out-Null

        $selectTag = {
            param($Combo, [string]$Val)
            for ($i = 0; $i -lt $Combo.Items.Count; $i++) {
                $item = $Combo.Items[$i]
                $t = if ($item.Tag) { [string]$item.Tag } else { '' }
                $c = if ($item.Content) { [string]$item.Content } else { [string]$item }
                if ($t -ieq $Val -or $c -ieq $Val) {
                    $Combo.SelectedIndex = $i
                    return
                }
            }
            throw ("Item '{0}' not found in ComboBox '{1}'" -f $Val, $Combo.Name)
        }

        $gui = Show-CompatGui -GamePath $roundTripDir -Language 'en-us' -NoShow
        try {
            $c = $gui.Controls
            $c['btnOsToggleAdvanced'].RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))

            # Tab 1: Upscaling + CAS Sharpening
            & $selectTag $c['cmbOsAmdTier'] 'RDNA2'
            & $selectTag $c['cmbOsDx12'] 'xess'
            & $selectTag $c['cmbOsDx11'] 'fsr22'
            & $selectTag $c['cmbOsVulkan'] 'dlss'
            & $selectTag $c['cmbOsSharpShader'] 'da'
            & $selectTag $c['cmbOsSharpStrength'] '0.7'
            & $selectTag $c['cmbOsOutputMult'] '1.5'
            & $selectTag $c['cmbOsDownscaler'] '3'
            $c['chkOsOverrideSharpness'].IsChecked = $true
            $c['chkOsCasEnabled'].IsChecked = $true
            $c['chkOsOutputScaling'].IsChecked = $true
            $c['txtOsPreview'].Text | Should -Match 'Dx12Upscaler=xess'
            $c['txtOsPreview'].Text | Should -Match 'Dx11Upscaler=fsr22'
            $c['txtOsPreview'].Text | Should -Match 'VulkanUpscaler=dlss'
            $c['txtOsPreview'].Text | Should -Match 'UseDepthAwareSharpen=true'
            $c['txtOsPreview'].Text | Should -Match 'Sharpness=0\.7'
            $c['txtOsPreview'].Text | Should -Match 'OverrideSharpness=true'
            $c['txtOsPreview'].Text | Should -Match 'Multiplier=1\.5'
            $c['txtOsPreview'].Text | Should -Match 'Downscaler=3'

            # Tab 2: Frame Gen
            & $selectTag $c['cmbOsFgEnabled'] 'true'
            & $selectTag $c['cmbOsFgInput'] 'nukems'
            & $selectTag $c['cmbOsFgOutput'] 'nukems'
            & $selectTag $c['cmbOsFgModel'] '1'
            $c['chkOsFgAllowAsync'].IsChecked = $true
            $c['chkOsFgDrawUi'].IsChecked = $true
            $c['chkOsOptiFgHudFix'].IsChecked = $true
            $c['chkOsOptiFgDisableHudFix'].IsChecked = $true
            $c['txtOsPreview'].Text | Should -Match 'FGInput=nukems'
            $c['txtOsPreview'].Text | Should -Match 'FGOutput=nukems'
            $c['txtOsPreview'].Text | Should -Match 'FGIndex=1'
            $c['txtOsPreview'].Text | Should -Match 'AllowAsync=true'
            $c['txtOsPreview'].Text | Should -Match 'DrawUIOverFG=true'
            $c['txtOsPreview'].Text | Should -Match 'HUDFix=true'
            $c['txtOsPreview'].Text | Should -Match 'DisableHUDFix=true'

            # Tab 3: Latency & Framerate (Anti-Lag 2 / Reflex / XeLL / LatencyFlex / V-Sync)
            & $selectTag $c['cmbOsFpsLimit'] '120'
            & $selectTag $c['cmbOsLowLatencyOut'] 'lfx1'
            & $selectTag $c['cmbOsForceReflex'] '2'
            & $selectTag $c['cmbOsVsyncOverride'] 'true'
            & $selectTag $c['cmbOsVsyncInterval'] '1'
            & $selectTag $c['cmbOsForceVsync'] 'true'
            $c['chkOsDisableFlipMetering'].IsChecked = $true
            $c['chkOsNoXellOnNvidia'].IsChecked = $true
            $c['txtOsPreview'].Text | Should -Match 'FramerateLimit=120'
            $c['txtOsPreview'].Text | Should -Match 'force_latencyflex=1'
            $c['txtOsPreview'].Text | Should -Match 'latencyflex_mode=1'
            $c['txtOsPreview'].Text | Should -Match 'force_reflex=2'
            $c['txtOsPreview'].Text | Should -Match 'OverrideVsync=true'
            $c['txtOsPreview'].Text | Should -Match 'SyncInterval=1'
            $c['txtOsPreview'].Text | Should -Match 'ForceVsync=true'
            $c['txtOsPreview'].Text | Should -Match 'DisableFlipMetering=true'
            $c['txtOsPreview'].Text | Should -Match 'DontUseFakenvapiForXeLLOnNvidia=true'

            # Native NVIDIA Reflex preview check when fakenvapi disabled and custom fields reset
            & $selectTag $c['cmbOsLowLatencyOut'] 'auto'
            & $selectTag $c['cmbOsForceReflex'] 'auto'
            $c['chkOsUseFakenvapi'].IsChecked = $false
            $c['txtOsPreview'].Text | Should -Match 'OverrideNvapiDll=false'
            $c['txtOsPreview'].Text | Should -Match 'Native NVIDIA Reflex'

            # Re-enable fakenvapi + custom LatencyFlex for save/load round-trip
            $c['chkOsUseFakenvapi'].IsChecked = $true
            & $selectTag $c['cmbOsLowLatencyOut'] 'lfx1'
            & $selectTag $c['cmbOsForceReflex'] '2'

            # Tab 4: Textures
            & $selectTag $c['cmbOsAniso'] '16'
            & $selectTag $c['cmbOsMipmapBias'] '-1.5'
            $c['chkOsMipmapFixed'].IsChecked = $true
            $c['chkOsMipmapAll'].IsChecked = $true
            $c['txtOsPreview'].Text | Should -Match 'AnisotropyOverride=16'
            $c['txtOsPreview'].Text | Should -Match 'MipmapBiasOverride=-1\.5'
            $c['txtOsPreview'].Text | Should -Match 'MipmapBiasFixedOverride=true'
            $c['txtOsPreview'].Text | Should -Match 'MipmapBiasOverrideAll=true'

            # Tab 5: Compatibility
            & $selectTag $c['cmbOsSpoofDxgi'] 'false'
            $c['chkOsSpoofStreamline'].IsChecked = $true
            $c['chkOsSpoofHags'].IsChecked = $true
            $c['chkOsSpoofVulkan'].IsChecked = $true
            $c['chkOsUeIntelAtomics'].IsChecked = $true
            $c['chkOsHotSwap'].IsChecked = $true
            $c['chkOsLoadAsi'].IsChecked = $true
            $c['chkOsLoadReshade'].IsChecked = $true
            $c['chkOsLoadSpecialK'].IsChecked = $true
            $c['txtOsPreview'].Text | Should -Match 'Dxgi=false'
            $c['txtOsPreview'].Text | Should -Match 'StreamlineSpoofing=true'
            $c['txtOsPreview'].Text | Should -Match 'SpoofHAGS=true'
            $c['txtOsPreview'].Text | Should -Match 'Vulkan=true'
            $c['txtOsPreview'].Text | Should -Match 'UEIntelAtomics=true'
            $c['txtOsPreview'].Text | Should -Match 'EnableHotSwapping=true'
            $c['txtOsPreview'].Text | Should -Match 'LoadAsiPlugins=true'
            $c['txtOsPreview'].Text | Should -Match 'LoadReshade=true'
            $c['txtOsPreview'].Text | Should -Match 'LoadSpecialK=true'

            # Tab 6: Menu & Keybinds
            & $selectTag $c['cmbOsShortcutKey'] '0x2D'
            & $selectTag $c['cmbOsFgShortcutKey'] '0x79'
            & $selectTag $c['cmbOsFpsShortcutKey'] '0x78'
            & $selectTag $c['cmbOsFpsOverlayType'] '6'
            & $selectTag $c['cmbOsMenuScale'] '1.25'
            $c['chkOsOverlayMenu'].IsChecked = $false
            $c['chkOsShowFps'].IsChecked = $true
            $c['chkOsDisableSplash'].IsChecked = $true
            $c['chkOsFpsHorizontal'].IsChecked = $true
            $c['chkOsExtendedLimits'].IsChecked = $true
            $c['chkOsLightTheme'].IsChecked = $true
            $c['txtOsPreview'].Text | Should -Match 'ShortcutKey=0x2D'
            $c['txtOsPreview'].Text | Should -Match 'FGShortcutKey=0x79'
            $c['txtOsPreview'].Text | Should -Match 'FpsShortcutKey=0x78'
            $c['txtOsPreview'].Text | Should -Match 'FpsOverlayType=6'
            $c['txtOsPreview'].Text | Should -Match 'Scale=1\.25'
            $c['txtOsPreview'].Text | Should -Match 'OverlayMenu=false'
            $c['txtOsPreview'].Text | Should -Match 'ShowFps=true'
            $c['txtOsPreview'].Text | Should -Match 'DisableSplash=true'
            $c['txtOsPreview'].Text | Should -Match 'FpsOverlayHorizontal=true'
            $c['txtOsPreview'].Text | Should -Match 'ExtendedLimits=true'
            $c['txtOsPreview'].Text | Should -Match 'LightTheme=true'

            # Save OptiScaler.ini + fakenvapi.ini, reset UI to NVIDIA preset, then Load Existing and verify restore
            $c['btnOsApply'].RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            Test-Path -LiteralPath (Join-Path $roundTripDir 'OptiScaler.ini') | Should -Be $true
            Test-Path -LiteralPath (Join-Path $roundTripDir 'fakenvapi.ini') | Should -Be $true

            $c['btnOsLoadNvidia'].RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            $c['chkOsUseFakenvapi'].IsChecked | Should -Be $false
            $c['cmbOsLowLatencyOut'].SelectedItem.Tag | Should -Be 'auto'

            $c['btnOsLoadExisting'].RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            $c['cmbOsSharpShader'].SelectedItem.Tag | Should -Be 'da'
            $c['cmbOsFgInput'].SelectedItem.Content | Should -Be 'nukems'
            $c['cmbOsFgOutput'].SelectedItem.Content | Should -Be 'nukems'
            $c['cmbOsFgModel'].SelectedItem.Tag | Should -Be '1'
            $c['cmbOsLowLatencyOut'].SelectedItem.Tag | Should -Be 'lfx1'
            $c['cmbOsForceReflex'].SelectedItem.Tag | Should -Be '2'
            $c['cmbOsForceVsync'].SelectedItem.Content | Should -Be 'true'
            $c['chkOsUseFakenvapi'].IsChecked | Should -Be $true
            $c['chkOsDisableFlipMetering'].IsChecked | Should -Be $true
            $c['chkOsNoXellOnNvidia'].IsChecked | Should -Be $true
            $c['chkOsExtendedLimits'].IsChecked | Should -Be $true
        }
        finally {
            if ($gui -and $gui.Window) {
                $gui.Window.Close()
            }
        }
    }

    It 'exibe descricoes e tooltips amigaveis nos 3 idiomas e layout sem cortes em 1220x740 e 1000x640' {
        if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne [System.Threading.ApartmentState]::STA) {
            Set-ItResult -Skipped -Because 'WPF requer thread STA'
            return
        }

        $tabInfos = @(
            @{ Btn = 'btnOsTabUpscaling'; Banner = 'descOsTabUpscaling'; Combos = @('cmbOsAmdTier', 'cmbOsDx12', 'cmbOsDx11', 'cmbOsVulkan', 'cmbOsSharpShader', 'cmbOsSharpStrength', 'cmbOsOutputMult', 'cmbOsDownscaler'); Descs = @('descOsAmdTier', 'descOsDx12', 'descOsDx11', 'descOsVulkan', 'descOsSharpShader', 'descOsSharpStrength', 'descOsOutputMult', 'descOsDownscaler', 'descOsOverrideSharpness', 'descOsCasEnabled', 'descOsOutputScaling') },
            @{ Btn = 'btnOsTabFrameGen';  Banner = 'descOsTabFrameGen';  Combos = @('cmbOsFgEnabled', 'cmbOsFgInput', 'cmbOsFgOutput', 'cmbOsFgModel'); Descs = @('descOsFgEnabled', 'descOsFgInput', 'descOsFgOutput', 'descOsFgModel', 'descOsFgAllowAsync', 'descOsFgDrawUi', 'descOsOptiFgHudFix', 'descOsOptiFgDisableHudFix') },
            @{ Btn = 'btnOsTabLatency';   Banner = 'descOsTabLatency';   Combos = @('cmbOsFpsLimit', 'cmbOsLowLatencyOut', 'cmbOsForceReflex', 'cmbOsVsyncOverride', 'cmbOsVsyncInterval', 'cmbOsForceVsync'); Descs = @('descOsFpsLimit', 'descOsLowLatencyOut', 'descOsForceReflex', 'descOsVsyncOverride', 'descOsVsyncInterval', 'descOsForceVsync', 'descOsUseFakenvapi', 'descOsDisableFlipMetering', 'descOsNoXellOnNvidia') },
            @{ Btn = 'btnOsTabTextures';  Banner = 'descOsTabTextures';  Combos = @('cmbOsAniso', 'cmbOsMipmapBias'); Descs = @('descOsAniso', 'descOsMipmapBias', 'descOsMipmapFixed', 'descOsMipmapAll') },
            @{ Btn = 'btnOsTabCompat';    Banner = 'descOsTabCompat';    Combos = @('cmbOsSpoofDxgi'); Descs = @('descOsSpoofDxgi', 'descOsSpoofStreamline', 'descOsSpoofHags', 'descOsSpoofVulkan', 'descOsUeIntelAtomics', 'descOsHotSwap', 'descOsLoadAsi', 'descOsLoadReshade', 'descOsLoadSpecialK') },
            @{ Btn = 'btnOsTabMenu';      Banner = 'descOsTabMenu';      Combos = @('cmbOsShortcutKey', 'cmbOsFgShortcutKey', 'cmbOsFpsShortcutKey', 'cmbOsFpsOverlayType', 'cmbOsMenuScale'); Descs = @('descOsShortcut', 'descOsFgShortcut', 'descOsFpsShortcut', 'descOsFpsOverlayType', 'descOsMenuScale', 'descOsOverlayMenu', 'descOsShowFps', 'descOsDisableSplash', 'descOsFpsHorizontal', 'descOsExtendedLimits', 'descOsLightTheme') }
        )

        $allCtrlPairs = @(
            @{ C = 'cmbOsAmdTier'; D = 'descOsAmdTier' }, @{ C = 'cmbOsDx12'; D = 'descOsDx12' },
            @{ C = 'cmbOsDx11'; D = 'descOsDx11' }, @{ C = 'cmbOsVulkan'; D = 'descOsVulkan' },
            @{ C = 'cmbOsSharpShader'; D = 'descOsSharpShader' }, @{ C = 'cmbOsSharpStrength'; D = 'descOsSharpStrength' },
            @{ C = 'cmbOsOutputMult'; D = 'descOsOutputMult' }, @{ C = 'cmbOsDownscaler'; D = 'descOsDownscaler' },
            @{ C = 'chkOsOverrideSharpness'; D = 'descOsOverrideSharpness' }, @{ C = 'chkOsCasEnabled'; D = 'descOsCasEnabled' },
            @{ C = 'chkOsOutputScaling'; D = 'descOsOutputScaling' },
            @{ C = 'cmbOsFgEnabled'; D = 'descOsFgEnabled' }, @{ C = 'cmbOsFgInput'; D = 'descOsFgInput' },
            @{ C = 'cmbOsFgOutput'; D = 'descOsFgOutput' }, @{ C = 'cmbOsFgModel'; D = 'descOsFgModel' },
            @{ C = 'chkOsFgAllowAsync'; D = 'descOsFgAllowAsync' }, @{ C = 'chkOsFgDrawUi'; D = 'descOsFgDrawUi' },
            @{ C = 'chkOsOptiFgHudFix'; D = 'descOsOptiFgHudFix' }, @{ C = 'chkOsOptiFgDisableHudFix'; D = 'descOsOptiFgDisableHudFix' },
            @{ C = 'cmbOsFpsLimit'; D = 'descOsFpsLimit' }, @{ C = 'cmbOsLowLatencyOut'; D = 'descOsLowLatencyOut' },
            @{ C = 'cmbOsForceReflex'; D = 'descOsForceReflex' }, @{ C = 'cmbOsVsyncOverride'; D = 'descOsVsyncOverride' },
            @{ C = 'cmbOsVsyncInterval'; D = 'descOsVsyncInterval' }, @{ C = 'cmbOsForceVsync'; D = 'descOsForceVsync' },
            @{ C = 'chkOsUseFakenvapi'; D = 'descOsUseFakenvapi' }, @{ C = 'chkOsDisableFlipMetering'; D = 'descOsDisableFlipMetering' },
            @{ C = 'chkOsNoXellOnNvidia'; D = 'descOsNoXellOnNvidia' },
            @{ C = 'cmbOsAniso'; D = 'descOsAniso' }, @{ C = 'cmbOsMipmapBias'; D = 'descOsMipmapBias' },
            @{ C = 'chkOsMipmapFixed'; D = 'descOsMipmapFixed' }, @{ C = 'chkOsMipmapAll'; D = 'descOsMipmapAll' },
            @{ C = 'cmbOsSpoofDxgi'; D = 'descOsSpoofDxgi' }, @{ C = 'chkOsSpoofStreamline'; D = 'descOsSpoofStreamline' },
            @{ C = 'chkOsSpoofHags'; D = 'descOsSpoofHags' }, @{ C = 'chkOsSpoofVulkan'; D = 'descOsSpoofVulkan' },
            @{ C = 'chkOsUeIntelAtomics'; D = 'descOsUeIntelAtomics' }, @{ C = 'chkOsHotSwap'; D = 'descOsHotSwap' },
            @{ C = 'chkOsLoadAsi'; D = 'descOsLoadAsi' }, @{ C = 'chkOsLoadReshade'; D = 'descOsLoadReshade' },
            @{ C = 'chkOsLoadSpecialK'; D = 'descOsLoadSpecialK' },
            @{ C = 'cmbOsShortcutKey'; D = 'descOsShortcut' }, @{ C = 'cmbOsFgShortcutKey'; D = 'descOsFgShortcut' },
            @{ C = 'cmbOsFpsShortcutKey'; D = 'descOsFpsShortcut' }, @{ C = 'cmbOsFpsOverlayType'; D = 'descOsFpsOverlayType' },
            @{ C = 'cmbOsMenuScale'; D = 'descOsMenuScale' }, @{ C = 'chkOsOverlayMenu'; D = 'descOsOverlayMenu' },
            @{ C = 'chkOsShowFps'; D = 'descOsShowFps' }, @{ C = 'chkOsDisableSplash'; D = 'descOsDisableSplash' },
            @{ C = 'chkOsFpsHorizontal'; D = 'descOsFpsHorizontal' }, @{ C = 'chkOsExtendedLimits'; D = 'descOsExtendedLimits' },
            @{ C = 'chkOsLightTheme'; D = 'descOsLightTheme' }
        )

        $gui = Show-CompatGui -Language 'en-us' -NoShow
        try {
            $c = $gui.Controls
            foreach ($langIdx in @(0, 1, 2)) {
                $c['cmbLanguage'].SelectedIndex = $langIdx
                foreach ($ti in $tabInfos) {
                    $bTxt = [string]$c[$ti.Banner].Text
                    $bTxt | Should -Not -BeNullOrEmpty
                    $bTxt | Should -Not -Match '^gui_os_'
                }
                foreach ($pair in $allCtrlPairs) {
                    $dTxt = [string]$c[$pair.D].Text
                    $tTxt = [string]$c[$pair.C].ToolTip
                    $dTxt | Should -Not -BeNullOrEmpty
                    $dTxt | Should -Not -Match '^gui_os_'
                    $tTxt | Should -Be $dTxt
                }
            }

            # Render off-screen para validar ActualWidth/ActualHeight sem cortes em 1220x740 e 1000x640
            $c['cmbLanguage'].SelectedIndex = 1
            $w = $gui.Window
            $w.WindowStartupLocation = [System.Windows.WindowStartupLocation]::Manual
            $w.Left = -20000
            $w.Top = -20000
            $w.ShowActivated = $false
            $w.Show()

            $clickEvt = New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)
            $c['btnNavOptiScaler'].RaiseEvent($clickEvt)
            $c['btnOsToggleAdvanced'].RaiseEvent($clickEvt)

            foreach ($sz in @(@{ W = 1220; H = 740 }, @{ W = 1000; H = 640 })) {
                $w.Width = $sz.W
                $w.Height = $sz.H
                $c['btnNavOptiScaler'].RaiseEvent($clickEvt)
                foreach ($ti in $tabInfos) {
                    $c[$ti.Btn].RaiseEvent($clickEvt)
                    $w.UpdateLayout()
                    $c[$ti.Banner].ActualWidth | Should -BeGreaterThan 100
                    $c[$ti.Banner].ActualHeight | Should -BeGreaterThan 14
                    foreach ($cmbName in $ti.Combos) {
                        $c[$cmbName].ActualWidth | Should -BeGreaterThan 200
                        $c[$cmbName].ActualHeight | Should -BeGreaterOrEqual 28
                    }
                    foreach ($dName in $ti.Descs) {
                        $c[$dName].ActualWidth | Should -BeGreaterThan 100
                        $c[$dName].ActualHeight | Should -BeGreaterThan 10
                    }
                }
                $c['btnNavOptimize'].RaiseEvent($clickEvt)
                $w.UpdateLayout()
                $c['cmbOptFpsCap'].ActualWidth | Should -BeGreaterThan 150
            }

            # Verificar traducao das labels da aba Avancado/Launcher e reset ao carregar INI minimo
            $c['cmbLanguage'].SelectedIndex = 1
            $c['lblDiscoveredExes'].Text | Should -Be 'Executaveis Descobertos'
            $c['lblBenchDuration'].Text | Should -Be 'Duracao (s):'
            $c['lblBenchMode'].Text | Should -Be 'Modo:'

            $minDir = Join-Path -Path $TestDrive -ChildPath 'MinimalIniReset'
            New-Item -ItemType Directory -Path $minDir -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $minDir 'OptiScaler.ini') -Value "[Upscalers]`r`nDx12Upscaler=fsr31`r`n" -Encoding UTF8
            $c['chkOsLoadReshade'].IsChecked = $true
            $c['chkOsSpoofHags'].IsChecked = $true
            $c['txtGamePath'].Text = $minDir
            $c['cmbTargetExe'].Items.Clear()
            $c['btnOsLoadExisting'].RaiseEvent($clickEvt)
            $c['chkOsLoadReshade'].IsChecked | Should -Be $false
            $c['chkOsSpoofHags'].IsChecked | Should -Be $false
        }
        finally {
            if ($gui -and $gui.Window) {
                $gui.Window.Close()
            }
        }
    }

    It 'executa probe assincrono ao abrir (SoftwareOnly, nao-modal), reabilita botoes e oculta pbBusy' {
        if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne [System.Threading.ApartmentState]::STA) {
            Set-ItResult -Skipped -Because 'WPF requer thread STA'
            return
        }

        $gui = Show-CompatGui -Language 'en-us' -NoShow
        $w = $gui.Window
        [System.Windows.Media.RenderOptions]::ProcessRenderMode.ToString() | Should -Be 'SoftwareOnly'
        $w.Add_Closed({
            [System.Windows.Threading.Dispatcher]::CurrentDispatcher.InvokeShutdown()
        })
        $timer = New-Object System.Windows.Threading.DispatcherTimer
        $timer.Interval = [TimeSpan]::FromSeconds(4)
        $timer.Tag = @{ Timer = $timer; Window = $w }
        $timer.Add_Tick({
            param($EventSender)
            $EventSender.Tag.Timer.Stop()
            $EventSender.Tag.Window.Close()
        })
        $timer.Start()
        $w.Show()
        [System.Windows.Threading.Dispatcher]::Run()

        $gui.Controls['lblVulkanBadge'].Text | Should -Not -Be 'Probing...'
        $gui.Controls['pbBusy'].IsIndeterminate | Should -Be $false
        $gui.Controls['pbBusy'].Visibility.ToString() | Should -Be 'Collapsed'
        $gui.Controls['btnScanGame'].IsEnabled | Should -Be $true
        $gui.Controls['txtLog'].Text | Should -Match 'Capability probe complete'
    }
}
