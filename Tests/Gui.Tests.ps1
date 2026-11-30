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
