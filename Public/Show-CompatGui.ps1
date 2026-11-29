function Show-CompatGui {
    <#
    .SYNOPSIS
        Launches the native WPF graphical user interface for DXVKManager.
    .DESCRIPTION
        Loads UI\MainWindow.xaml in dark theme with sidebar navigation, guided
        3-step Quick Setup, en-us (default) and pt-br display languages, and
        asynchronous background tasks without freezing the UI.
    .EXAMPLE
        Show-CompatGui
    .EXAMPLE
        Show-CompatGui -GamePath "C:\Games\MyGame" -Language en-us
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$GamePath,

        [Parameter()]
        [ValidateSet('en-us', 'pt-br')]
        [string]$Language = 'en-us',

        [Parameter()]
        [switch]$NoShow,

        [Parameter()]
        [switch]$Detached
    )

    if ($env:OS -ne 'Windows_NT') {
        throw [System.PlatformNotSupportedException]::new('Show-CompatGui requires Windows WPF.')
    }

    if ($Detached) {
        $manifestPath = Join-Path -Path $script:ModuleRoot -ChildPath 'DXVKManager.psd1'
        $escapedManifest = $manifestPath.Replace("'", "''")
        $cmdParts = @("Import-Module -Name '$escapedManifest' -Force", "Show-CompatGui -Language '$Language'")
        if (-not [string]::IsNullOrWhiteSpace($GamePath)) {
            $cmdParts[1] += (" -GamePath '{0}'" -f $GamePath.Replace("'", "''"))
        }
        $encodedCmd = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($cmdParts -join '; '))
        $psExe = (Get-Process -Id $PID).Path
        Start-Process -FilePath $psExe -ArgumentList @('-STA', '-WindowStyle', 'Hidden', '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encodedCmd) | Out-Null
        return
    }

    if (-not $NoShow -and [System.Threading.Thread]::CurrentThread.ApartmentState -ne [System.Threading.ApartmentState]::STA) {
        throw [System.InvalidOperationException]::new('WPF GUI requires STA apartment state. Launch powershell.exe -STA or use Start-DXVKManager-GUI.cmd.')
    }

    Add-Type -AssemblyName PresentationFramework -ErrorAction Stop
    Add-Type -AssemblyName PresentationCore -ErrorAction Stop
    Add-Type -AssemblyName WindowsBase -ErrorAction Stop
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop

    # Avoid D3D9 hardware surface / GPU overlay mouse capture hooks on WPF window
    [System.Windows.Media.RenderOptions]::ProcessRenderMode = [System.Windows.Interop.RenderMode]::SoftwareOnly

    if (-not ('DXVKManager.Native.Win32WindowOwner' -as [type])) {
        Add-Type -ReferencedAssemblies 'System.Windows.Forms' -TypeDefinition @'
using System;
using System.Windows.Forms;
namespace DXVKManager.Native {
    public sealed class Win32WindowOwner : IWin32Window {
        private readonly IntPtr _handle;
        public Win32WindowOwner(IntPtr handle) { _handle = handle; }
        public IntPtr Handle { get { return _handle; } }
    }
}
'@ -ErrorAction SilentlyContinue | Out-Null
    }

    [void](Set-CompatLanguage -Language $Language)

    $xamlPath = Join-Path -Path (Join-Path -Path $script:ModuleRoot -ChildPath 'UI') -ChildPath 'MainWindow.xaml'
    if (-not (Test-Path -LiteralPath $xamlPath -PathType Leaf)) {
        throw [System.IO.FileNotFoundException]::new(("XAML layout not found: '{0}'." -f $xamlPath))
    }

    $xamlRaw = Get-Content -LiteralPath $xamlPath -Raw -Encoding UTF8
    $window = [System.Windows.Markup.XamlReader]::Parse($xamlRaw)

    $controlNames = @(
        'lblAppTitle', 'lblAppSubtitle', 'lblVulkanBadge', 'cmbLanguage', 'btnCheckUpdates',
        'btnNavHome', 'btnNavAdvanced', 'btnNavLauncher', 'btnNavOptimize', 'btnNavSystem',
        'pnlHome', 'pnlAdvanced', 'pnlLauncher', 'pnlOptimize', 'pnlSystem',
        'lblOptTitle', 'lblOptSubtitle', 'btnOptAutoDetect',
        'lblOptIntelTitle', 'lblOptIntelDesc', 'btnOptLoadIntel',
        'lblOptAmdTitle', 'lblOptAmdDesc', 'btnOptLoadAmd',
        'lblOptNvidiaTitle', 'lblOptNvidiaDesc', 'btnOptLoadNvidia',
        'lblOptCustomTitle', 'lblOptFpsCap', 'cmbOptFpsCap', 'lblOptThreads', 'cmbOptThreads',
        'lblOptGpl', 'cmbOptGpl', 'chkOptLowLatency', 'chkOptMemoryDefrag',
        'chkOptTearFree', 'chkOptNvLowLatency2', 'btnOptApply', 'lblOptPreview', 'txtOptPreview',
        'lblStep1Title', 'lblStep1Desc', 'txtGamePath', 'btnBrowseGame', 'btnScanGame',
        'lblStep2Title', 'bdStatusPill', 'lblGameStatusPill', 'txtDiscoveryBanner', 'lblTargetExe', 'cmbTargetExe',
        'lblStep3Title', 'lblComponent', 'cmbComponent', 'txtComponentHelp',
        'btnInstallLayer', 'btnQuickLaunch', 'btnUninstallLayer',
        'lblPreset', 'cmbPreset', 'lblLocalPackage', 'txtLocalPackage', 'btnBrowsePackage',
        'chkDeepScan', 'chkReplaceSlots', 'chkAcceptBanRisk',
        'dgCandidates', 'lblInstalledStack', 'dgSlots',
        'txtDxvkHud', 'txtVkd3dConfig', 'txtCompatLayer', 'lblEnvVars', 'txtCustomEnv',
        'btnGenLauncher', 'btnPreviewEnv', 'btnLaunchGame',
        'txtBenchDuration', 'cmbBenchMode', 'btnRunBench', 'txtBenchResult',
        'btnRefreshCap', 'lblGpuList', 'dgGpus', 'lblWarnings', 'txtCapWarnings',
        'pbBusy', 'lblStatus', 'btnToggleLog', 'btnClearLog', 'txtLog'
    )

    $controls = @{}
    foreach ($n in $controlNames) {
        $controls[$n] = $window.FindName($n)
    }

    if (-not [string]::IsNullOrWhiteSpace($GamePath)) {
        $controls['txtGamePath'].Text = $GamePath
    }

    # Populate components & presets
    $components = Get-CompatComponent | Where-Object { -not $_.raw.detectionOnly }
    [void]$controls['cmbComponent'].Items.Add('(auto)')
    foreach ($comp in $components) {
        [void]$controls['cmbComponent'].Items.Add($comp.id)
    }
    $controls['cmbComponent'].SelectedIndex = 0

    $presetsData = Get-CompatDataFile -FileName 'presets.json'
    [void]$controls['cmbPreset'].Items.Add('(none)')
    foreach ($p in $presetsData.presets) {
        [void]$controls['cmbPreset'].Items.Add($p.id)
    }
    $controls['cmbPreset'].SelectedIndex = 0

    $brushConverter = New-Object System.Windows.Media.BrushConverter

    $getCompHelpText = {
        param([string]$CompId, [string]$Lang)
        $key = switch ($CompId) {
            '(auto)'      { 'gui_comp_help_auto' }
            'dxvk'        { 'gui_comp_help_dxvk' }
            'dxvk-legacy' { 'gui_comp_help_dxvk_legacy' }
            'd8vk'        { 'gui_comp_help_d8vk' }
            'vkd3d-proton'{ 'gui_comp_help_vkd3d' }
            'ddrawcompat' { 'gui_comp_help_ddraw' }
            'cnc-ddraw'   { 'gui_comp_help_cnc' }
            'wined3d-win' { 'gui_comp_help_novulkan' }
            'dgvoodoo2'   { 'gui_comp_help_novulkan' }
            'nglide'      { 'gui_comp_help_novulkan' }
            'dsoal'       { 'gui_comp_help_audio' }
            'openal-soft' { 'gui_comp_help_audio' }
            'faudio'      { 'gui_comp_help_audio' }
            'dinputto8'   { 'gui_comp_help_input' }
            'xinput-plus' { 'gui_comp_help_input' }
            default       { 'gui_comp_help_default' }
        }
        return (Get-CompatText -Key $key -Language $Lang)
    }

    $writeGuiLog = {
        param($CtxObj, [string]$Msg, [bool]$ExpandOnError = $false)
        $stamp = (Get-Date).ToString('HH:mm:ss')
        $CtxObj.Controls['txtLog'].AppendText(("[{0}] {1}`r`n" -f $stamp, $Msg))
        $CtxObj.Controls['txtLog'].ScrollToEnd()
        if ($ExpandOnError) {
            $CtxObj.Controls['txtLog'].Visibility = [System.Windows.Visibility]::Visible
            $CtxObj.Controls['btnToggleLog'].Content = Get-CompatText -Key 'gui_toggle_log_hide'
        }
    }

    $setBusy = {
        param($CtxObj, [bool]$IsBusy)
        [void][System.Windows.Input.Mouse]::Capture($null)
        $CtxObj.IsBusy = $IsBusy
        $pb = $CtxObj.Controls['pbBusy']
        if ($IsBusy) {
            $pb.Visibility = [System.Windows.Visibility]::Visible
            $pb.IsIndeterminate = $true
            $CtxObj.Controls['lblStatus'].Text = Get-CompatText -Key 'gui_status_busy'
        }
        else {
            $pb.IsIndeterminate = $false
            $pb.Value = 0
            $pb.Visibility = [System.Windows.Visibility]::Collapsed
            $CtxObj.Controls['lblStatus'].Text = Get-CompatText -Key 'gui_status_ready'
        }
        foreach ($btnName in @('btnScanGame', 'btnInstallLayer', 'btnQuickLaunch', 'btnUninstallLayer', 'btnRefreshCap', 'btnGenLauncher', 'btnPreviewEnv', 'btnLaunchGame', 'btnRunBench', 'btnCheckUpdates', 'btnOptApply')) {
            if ($CtxObj.Controls[$btnName]) {
                $CtxObj.Controls[$btnName].IsEnabled = (-not $IsBusy)
            }
        }
    }

    $switchPage = {
        param($CtxObj, [string]$PageName)
        $c = $CtxObj.Controls
        $pages = @{
            Home     = @{ Panel = $c['pnlHome'];     Btn = $c['btnNavHome'] }
            Advanced = @{ Panel = $c['pnlAdvanced']; Btn = $c['btnNavAdvanced'] }
            Launcher = @{ Panel = $c['pnlLauncher']; Btn = $c['btnNavLauncher'] }
            Optimize = @{ Panel = $c['pnlOptimize']; Btn = $c['btnNavOptimize'] }
            System   = @{ Panel = $c['pnlSystem'];   Btn = $c['btnNavSystem'] }
        }
        foreach ($k in $pages.Keys) {
            $isActive = ($k -eq $PageName)
            $pages[$k].Panel.Visibility = if ($isActive) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
            $pages[$k].Btn.Background = if ($isActive) { $CtxObj.Brushes.NavActiveBg } else { $CtxObj.Brushes.Transparent }
            $pages[$k].Btn.Foreground = if ($isActive) { $CtxObj.Brushes.White } else { $CtxObj.Brushes.Muted }
        }
    }

    $applyLanguage = {
        param($CtxObj, [string]$Lang)
        [void](Set-CompatLanguage -Language $Lang)
        $c = $CtxObj.Controls
        $c['lblAppSubtitle'].Text = Get-CompatText -Key 'gui_subtitle' -Language $Lang
        $c['btnNavHome'].Content = Get-CompatText -Key 'gui_nav_home' -Language $Lang
        $c['btnNavAdvanced'].Content = Get-CompatText -Key 'gui_nav_advanced' -Language $Lang
        $c['btnNavLauncher'].Content = Get-CompatText -Key 'gui_nav_launcher' -Language $Lang
        $c['btnNavOptimize'].Content = Get-CompatText -Key 'gui_nav_optimize' -Language $Lang
        $c['btnNavSystem'].Content = Get-CompatText -Key 'gui_nav_system' -Language $Lang
        $c['lblOptTitle'].Text = Get-CompatText -Key 'gui_opt_title' -Language $Lang
        $c['lblOptSubtitle'].Text = Get-CompatText -Key 'gui_opt_subtitle' -Language $Lang
        $c['btnOptAutoDetect'].Content = Get-CompatText -Key 'gui_opt_autodetect' -Language $Lang
        $c['lblOptIntelTitle'].Text = Get-CompatText -Key 'gui_opt_intel_title' -Language $Lang
        $c['lblOptIntelDesc'].Text = Get-CompatText -Key 'gui_opt_intel_desc' -Language $Lang
        $c['btnOptLoadIntel'].Content = Get-CompatText -Key 'gui_opt_intel_btn' -Language $Lang
        $c['lblOptAmdTitle'].Text = Get-CompatText -Key 'gui_opt_amd_title' -Language $Lang
        $c['lblOptAmdDesc'].Text = Get-CompatText -Key 'gui_opt_amd_desc' -Language $Lang
        $c['btnOptLoadAmd'].Content = Get-CompatText -Key 'gui_opt_amd_btn' -Language $Lang
        $c['lblOptNvidiaTitle'].Text = Get-CompatText -Key 'gui_opt_nvidia_title' -Language $Lang
        $c['lblOptNvidiaDesc'].Text = Get-CompatText -Key 'gui_opt_nvidia_desc' -Language $Lang
        $c['btnOptLoadNvidia'].Content = Get-CompatText -Key 'gui_opt_nvidia_btn' -Language $Lang
        $c['lblOptCustomTitle'].Text = Get-CompatText -Key 'gui_opt_custom_title' -Language $Lang
        $c['lblOptFpsCap'].Text = Get-CompatText -Key 'gui_opt_fps_cap' -Language $Lang
        $c['lblOptThreads'].Text = Get-CompatText -Key 'gui_opt_threads' -Language $Lang
        $c['lblOptGpl'].Text = Get-CompatText -Key 'gui_opt_gpl' -Language $Lang
        $c['chkOptLowLatency'].Content = Get-CompatText -Key 'gui_opt_low_latency' -Language $Lang
        $c['chkOptMemoryDefrag'].Content = Get-CompatText -Key 'gui_opt_mem_defrag' -Language $Lang
        $c['chkOptTearFree'].Content = Get-CompatText -Key 'gui_opt_tear_free' -Language $Lang
        $c['chkOptNvLowLatency2'].Content = Get-CompatText -Key 'gui_opt_nv_ll2' -Language $Lang
        $c['lblOptPreview'].Text = Get-CompatText -Key 'gui_opt_preview' -Language $Lang
        $c['btnOptApply'].Content = Get-CompatText -Key 'gui_opt_apply_btn' -Language $Lang
        $c['lblStep1Title'].Text = Get-CompatText -Key 'gui_step1_title' -Language $Lang
        $c['lblStep1Desc'].Text = Get-CompatText -Key 'gui_step1_desc' -Language $Lang
        $c['lblStep2Title'].Text = Get-CompatText -Key 'gui_step2_title' -Language $Lang
        $c['lblStep3Title'].Text = Get-CompatText -Key 'gui_step3_title' -Language $Lang
        $c['lblTargetExe'].Text = Get-CompatText -Key 'gui_target_exe' -Language $Lang
        $c['btnBrowseGame'].Content = Get-CompatText -Key 'gui_browse' -Language $Lang
        $c['btnScanGame'].Content = Get-CompatText -Key 'gui_scan' -Language $Lang
        $c['chkDeepScan'].Content = Get-CompatText -Key 'gui_deep_scan' -Language $Lang
        $c['btnInstallLayer'].Content = Get-CompatText -Key 'gui_install' -Language $Lang
        $c['btnQuickLaunch'].Content = Get-CompatText -Key 'gui_launch_game' -Language $Lang
        $c['btnUninstallLayer'].Content = Get-CompatText -Key 'gui_uninstall' -Language $Lang
        $c['btnRefreshCap'].Content = Get-CompatText -Key 'gui_refresh' -Language $Lang
        $c['lblComponent'].Text = Get-CompatText -Key 'gui_component' -Language $Lang
        $c['lblPreset'].Text = Get-CompatText -Key 'gui_preset' -Language $Lang
        $c['lblLocalPackage'].Text = Get-CompatText -Key 'gui_local_pkg' -Language $Lang
        $c['chkReplaceSlots'].Content = Get-CompatText -Key 'gui_replace_slots' -Language $Lang
        $c['chkAcceptBanRisk'].Content = Get-CompatText -Key 'gui_accept_anticheat' -Language $Lang
        $c['btnGenLauncher'].Content = Get-CompatText -Key 'gui_gen_launcher' -Language $Lang
        $c['btnPreviewEnv'].Content = Get-CompatText -Key 'gui_preview_env' -Language $Lang
        $c['btnLaunchGame'].Content = Get-CompatText -Key 'gui_launch_game' -Language $Lang
        $c['btnRunBench'].Content = Get-CompatText -Key 'gui_run_bench' -Language $Lang
        $c['btnCheckUpdates'].Content = Get-CompatText -Key 'gui_check_updates' -Language $Lang
        $c['btnClearLog'].Content = Get-CompatText -Key 'gui_clear_log' -Language $Lang
        $c['lblInstalledStack'].Text = Get-CompatText -Key 'gui_lbl_installed_stack' -Language $Lang
        $c['lblGpuList'].Text = Get-CompatText -Key 'gui_lbl_gpu_list' -Language $Lang
        $c['lblWarnings'].Text = Get-CompatText -Key 'gui_lbl_warnings' -Language $Lang
        $c['lblEnvVars'].Text = Get-CompatText -Key 'gui_lbl_env_vars' -Language $Lang

        if (-not $CtxObj.HasScannedGame) {
            $c['txtDiscoveryBanner'].Text = Get-CompatText -Key 'gui_no_game_loaded' -Language $Lang
            $c['lblGameStatusPill'].Text = Get-CompatText -Key 'gui_status_not_installed' -Language $Lang
        }

        $logVisible = ($c['txtLog'].Visibility -eq [System.Windows.Visibility]::Visible)
        $c['btnToggleLog'].Content = Get-CompatText -Key $(if ($logVisible) { 'gui_toggle_log_hide' } else { 'gui_toggle_log_show' }) -Language $Lang

        $selComp = [string]$c['cmbComponent'].SelectedItem
        if ($selComp) {
            $c['txtComponentHelp'].Text = & $CtxObj.GetCompHelp $selComp $Lang
        }

        $statusKey = if ($CtxObj.IsBusy) { 'gui_status_busy' } else { 'gui_status_ready' }
        $c['lblStatus'].Text = Get-CompatText -Key $statusKey -Language $Lang
    }

    $runCapabilityProbe = {
        param($CtxObj)
        & $CtxObj.SetBusy $CtxObj $true
        Invoke-CompatAsyncTask -ScriptBlock {
            Get-CompatCapability -Detailed
        } -State $CtxObj -OnCompleted {
            param($res, $st)
            try {
                $cap = $res | Select-Object -First 1
                if ($cap) {
                    $st.LastCapability = $cap
                    $ver = if ($cap.VulkanApiVersionMax) { $cap.VulkanApiVersionMax } else { 'none' }
                    $st.Controls['lblVulkanBadge'].Text = ("Vulkan {0} ({1})" -f $ver, $cap.RecommendedTrack)
                    $st.Controls['dgGpus'].ItemsSource = @($cap.Gpus)
                    $st.Controls['txtCapWarnings'].Text = ($cap.Warnings -join "`r`n")
                    & $st.WriteLog $st ("Capability probe complete: Track={0}, Vulkan={1}" -f $cap.RecommendedTrack, $ver) $false
                }
            }
            finally {
                & $st.SetBusy $st $false
            }
        } -OnError {
            param($err, $st)
            try {
                & $st.WriteLog $st ("[ERROR] Capability probe failed: {0}" -f $err) $true
            }
            finally {
                & $st.SetBusy $st $false
            }
        }
    }

    $runGameScan = {
        param($CtxObj)
        $gp = $CtxObj.Controls['txtGamePath'].Text
        if ([string]::IsNullOrWhiteSpace($gp)) {
            & $CtxObj.WriteLog $CtxObj '[!] Please select a game folder first.' $true
            return
        }
        $isDeep = [bool]$CtxObj.Controls['chkDeepScan'].IsChecked
        & $CtxObj.WriteLog $CtxObj ("[*] Scanning '{0}' (Deep={1})..." -f $gp, $isDeep) $false
        & $CtxObj.SetBusy $CtxObj $true
        Invoke-CompatAsyncTask -ScriptBlock {
            param($GamePath, $Deep)
            $disc = Find-CompatGameTarget -GamePath $GamePath -Deep:$Deep -ListOnly
            $stack = Get-CompatStack -GamePath $GamePath
            $slotDir = if ($stack.TargetDir) { $stack.TargetDir } elseif ($disc.Candidates.Count -gt 0) { $disc.Candidates[0].TargetDir } else { $GamePath }
            $slots = Get-CompatSlot -GamePath $GamePath -TargetDir $slotDir
            [PSCustomObject]@{ Discovery = $disc; Stack = $stack; Slots = $slots }
        } -Parameters @{ GamePath = $gp; Deep = $isDeep } -State $CtxObj -OnCompleted {
            param($res, $st)
            try {
                $data = $res | Select-Object -First 1
                if ($data -and $data.Discovery) {
                    $st.HasScannedGame = $true
                    $disc = $data.Discovery
                    $rows = @(foreach ($cand in $disc.Candidates) {
                        [PSCustomObject]@{
                            Score          = $cand.Score
                            Architecture   = $cand.Architecture
                            ApiText        = if ($cand.DetectedGraphicApi.Count -gt 0) { $cand.DetectedGraphicApi -join ',' } else { 'none' }
                            Classification = $cand.Classification
                            SizeMB         = $cand.SizeMB
                            RelativePath   = $cand.RelativePath
                            ExePath        = $cand.ExePath
                            TargetDir      = $cand.TargetDir
                            DisplayLabel   = ("{0} ({1} | API: {2} | Score {3})" -f $cand.RelativePath, $cand.Architecture, $(if ($cand.DetectedGraphicApi.Count -gt 0) { $cand.DetectedGraphicApi -join ',' } else { 'none' }), $cand.Score)
                        }
                    })
                    $st.CandidateRows = $rows
                    $st.Controls['dgCandidates'].ItemsSource = $rows
                    $st.Controls['cmbTargetExe'].Items.Clear()
                    foreach ($r in $rows) {
                        [void]$st.Controls['cmbTargetExe'].Items.Add($r.DisplayLabel)
                    }
                    if ($rows.Count -gt 0) {
                        $st.Controls['dgCandidates'].SelectedIndex = 0
                        $st.Controls['cmbTargetExe'].SelectedIndex = 0
                    }

                    $st.Controls['txtDiscoveryBanner'].Text = ("Mode: {0} | Confidence: {1}% ({2}) | Candidates: {3}" -f $disc.Mode, $disc.Confidence, $disc.ConfidenceLabel, $rows.Count)

                    $stackObj = $data.Stack
                    if ($stackObj.Installed -and $stackObj.Layers.Count -gt 0) {
                        $layerList = ($stackObj.Layers.componentId -join ', ')
                        $st.Controls['lblGameStatusPill'].Text = Get-CompatText -Key 'gui_status_installed' -FormatArgs @($layerList)
                        $st.Controls['bdStatusPill'].Background = $st.Brushes.PillSuccessBg
                        $st.Controls['lblGameStatusPill'].Foreground = $st.Brushes.White
                    }
                    else {
                        $st.Controls['lblGameStatusPill'].Text = Get-CompatText -Key 'gui_status_not_installed'
                        $st.Controls['bdStatusPill'].Background = $st.Brushes.PillIdleBg
                        $st.Controls['lblGameStatusPill'].Foreground = $st.Brushes.LightText
                    }

                    $st.Controls['dgSlots'].ItemsSource = @($data.Slots)
                    & $st.WriteLog $st ("Scan finished: {0} candidate(s), Mode={1}" -f $rows.Count, $disc.Mode) $false
                }
            }
            finally {
                & $st.SetBusy $st $false
            }
        } -OnError {
            param($err, $st)
            try {
                & $st.WriteLog $st ("[ERROR] Scan failed: {0}" -f $err) $true
            }
            finally {
                & $st.SetBusy $st $false
            }
        }
    }

    $ctx = [PSCustomObject]@{
        Window         = $window
        Controls       = $controls
        IsBusy         = $false
        HasScannedGame = $false
        CandidateRows  = @()
        LastCapability = $null
        SetBusy        = $setBusy
        WriteLog       = $writeGuiLog
        ApplyLanguage  = $applyLanguage
        SwitchPage     = $switchPage
        GetCompHelp    = $getCompHelpText
        RunCapability  = $runCapabilityProbe
        RunScan        = $runGameScan
        Brushes        = [PSCustomObject]@{
            NavActiveBg   = $brushConverter.ConvertFromString('#2563EB')
            Transparent   = [System.Windows.Media.Brushes]::Transparent
            White         = [System.Windows.Media.Brushes]::White
            Muted         = $brushConverter.ConvertFromString('#94A3B8')
            LightText     = $brushConverter.ConvertFromString('#CBD5E1')
            PillSuccessBg = $brushConverter.ConvertFromString('#059669')
            PillIdleBg    = $brushConverter.ConvertFromString('#232938')
        }
    }

    & $switchPage $ctx 'Home'
    & $applyLanguage $ctx $Language
    if ($Language -eq 'pt-br') {
        $controls['cmbLanguage'].SelectedIndex = 1
    }

    # Sidebar navigation
    $controls['btnNavHome'].Tag = $ctx
    $controls['btnNavHome'].Add_Click({ param($EventSender); & $EventSender.Tag.SwitchPage $EventSender.Tag 'Home' })
    $controls['btnNavAdvanced'].Tag = $ctx
    $controls['btnNavAdvanced'].Add_Click({ param($EventSender); & $EventSender.Tag.SwitchPage $EventSender.Tag 'Advanced' })
    $controls['btnNavLauncher'].Tag = $ctx
    $controls['btnNavLauncher'].Add_Click({ param($EventSender); & $EventSender.Tag.SwitchPage $EventSender.Tag 'Launcher' })
    $controls['btnNavOptimize'].Tag = $ctx
    $controls['btnNavOptimize'].Add_Click({ param($EventSender); & $EventSender.Tag.SwitchPage $EventSender.Tag 'Optimize' })
    $controls['btnNavSystem'].Tag = $ctx
    $controls['btnNavSystem'].Add_Click({ param($EventSender); & $EventSender.Tag.SwitchPage $EventSender.Tag 'System' })

    # DXVK Optimizations (Intel / AMD / NVIDIA) helpers & handlers
    $buildOptSettings = {
        param($CtxObj)
        $ctrl = $CtxObj.Controls
        $s = [ordered]@{}
        $gpl = if ($ctrl['cmbOptGpl'].SelectedItem) { [string]$ctrl['cmbOptGpl'].SelectedItem.Content } else { 'Auto' }
        $threads = if ($ctrl['cmbOptThreads'].SelectedItem) { [string]$ctrl['cmbOptThreads'].SelectedItem.Content } else { '0' }
        $fps = if ($ctrl['cmbOptFpsCap'].SelectedItem) { [string]$ctrl['cmbOptFpsCap'].SelectedItem.Content } else { '0' }
        $s['dxvk.enableGraphicsPipelineLibrary'] = $gpl
        $s['dxvk.numCompilerThreads'] = $threads
        if ($fps -and $fps -ne '0') { $s['dxvk.maxFrameRate'] = $fps }
        if ($ctrl['chkOptLowLatency'].IsChecked) {
            $s['dxgi.maxFrameLatency'] = '1'
            $s['d3d9.maxFrameLatency'] = '1'
        }
        if ($ctrl['chkOptMemoryDefrag'].IsChecked) { $s['dxvk.enableMemoryDefrag'] = 'Auto' }
        if ($ctrl['chkOptTearFree'].IsChecked) { $s['dxvk.tearFree'] = 'Auto' }
        if ($ctrl['chkOptNvLowLatency2'].IsChecked) { $s['dxvk.enableNvLowLatency2'] = 'Auto' }
        return $s
    }

    $refreshOptPreview = {
        param($CtxObj)
        $settings = & $buildOptSettings $CtxObj
        $lines = @('# Preview - dxvk.conf (DXVKManager v0.0.2)')
        foreach ($k in $settings.Keys) {
            $lines += ("{0} = {1}" -f $k, $settings[$k])
        }
        $CtxObj.Controls['txtOptPreview'].Text = ($lines -join "`r`n")
    }

    $loadVendorProfile = {
        param($CtxObj, [string]$Vendor)
        $ctrl = $CtxObj.Controls
        $ctrl['cmbOptGpl'].SelectedIndex = 0       # Auto
        $ctrl['cmbOptFpsCap'].SelectedIndex = 0    # 0
        $ctrl['chkOptLowLatency'].IsChecked = $false
        $ctrl['chkOptMemoryDefrag'].IsChecked = $false
        $ctrl['chkOptTearFree'].IsChecked = $false
        $ctrl['chkOptNvLowLatency2'].IsChecked = $false

        switch ($Vendor) {
            'Intel' {
                $ctrl['cmbOptThreads'].SelectedIndex = 1 # 2 threads
                $ctrl['chkOptMemoryDefrag'].IsChecked = $true
            }
            'AMD' {
                $ctrl['cmbOptThreads'].SelectedIndex = 0 # Auto
                $ctrl['chkOptTearFree'].IsChecked = $true
                $ctrl['chkOptLowLatency'].IsChecked = $true
            }
            'NVIDIA' {
                $ctrl['cmbOptThreads'].SelectedIndex = 0 # Auto
                $ctrl['chkOptNvLowLatency2'].IsChecked = $true
                $ctrl['chkOptLowLatency'].IsChecked = $true
            }
        }
        & $refreshOptPreview $CtxObj
        & $CtxObj.WriteLog $CtxObj ("[OPT] Loaded {0} DXVK optimization profile." -f $Vendor) $false
    }

    & $refreshOptPreview $ctx

    $controls['btnOptLoadIntel'].Tag = @{ Ctx = $ctx; Load = $loadVendorProfile }
    $controls['btnOptLoadIntel'].Add_Click({ param($EventSender); & $EventSender.Tag.Load $EventSender.Tag.Ctx 'Intel' })
    $controls['btnOptLoadAmd'].Tag = @{ Ctx = $ctx; Load = $loadVendorProfile }
    $controls['btnOptLoadAmd'].Add_Click({ param($EventSender); & $EventSender.Tag.Load $EventSender.Tag.Ctx 'AMD' })
    $controls['btnOptLoadNvidia'].Tag = @{ Ctx = $ctx; Load = $loadVendorProfile }
    $controls['btnOptLoadNvidia'].Add_Click({ param($EventSender); & $EventSender.Tag.Load $EventSender.Tag.Ctx 'NVIDIA' })

    $controls['btnOptAutoDetect'].Tag = @{ Ctx = $ctx; Load = $loadVendorProfile }
    $controls['btnOptAutoDetect'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag.Ctx
        $cap = if ($c.LastCapability) { $c.LastCapability } else { Get-CompatCapability }
        $vendor = if ($cap -and $cap.ActiveAdapter -and $cap.ActiveAdapter.Vendor -in @('Intel', 'AMD', 'NVIDIA')) {
            $cap.ActiveAdapter.Vendor
        }
        else {
            'AMD'
        }
        & $EventSender.Tag.Load $c $vendor
    })

    foreach ($optCtrlName in @('cmbOptFpsCap', 'cmbOptThreads', 'cmbOptGpl')) {
        $controls[$optCtrlName].Tag = @{ Ctx = $ctx; Refresh = $refreshOptPreview }
        $controls[$optCtrlName].Add_SelectionChanged({ param($EventSender); & $EventSender.Tag.Refresh $EventSender.Tag.Ctx })
    }
    foreach ($optChkName in @('chkOptLowLatency', 'chkOptMemoryDefrag', 'chkOptTearFree', 'chkOptNvLowLatency2')) {
        $controls[$optChkName].Tag = @{ Ctx = $ctx; Refresh = $refreshOptPreview }
        $controls[$optChkName].Add_Checked({ param($EventSender); & $EventSender.Tag.Refresh $EventSender.Tag.Ctx })
        $controls[$optChkName].Add_Unchecked({ param($EventSender); & $EventSender.Tag.Refresh $EventSender.Tag.Ctx })
    }

    $controls['btnOptApply'].Tag = @{ Ctx = $ctx; Build = $buildOptSettings }
    $controls['btnOptApply'].Add_Click({
        param($EventSender)
        $t = $EventSender.Tag
        $c = $t.Ctx
        $gp = $c.Controls['txtGamePath'].Text
        if ([string]::IsNullOrWhiteSpace($gp)) { & $c.WriteLog $c '[!] Select a game folder first.' $true; return }
        try {
            $settings = & $t.Build $c
            $selIdx = $c.Controls['cmbTargetExe'].SelectedIndex
            $targetDir = if ($selIdx -ge 0 -and $selIdx -lt $c.CandidateRows.Count) { $c.CandidateRows[$selIdx].TargetDir } else { $null }
            $cfgRes = if ($targetDir) {
                New-CompatConfig -GamePath $gp -Component dxvk -Settings $settings -TargetDir $targetDir -Confirm:$false
            }
            else {
                New-CompatConfig -GamePath $gp -Component dxvk -Settings $settings -Confirm:$false
            }
            & $c.WriteLog $c ("[OK] Applied dxvk.conf at '{0}'." -f $cfgRes.ConfigPath) $false
        }
        catch {
            & $c.WriteLog $c ("[ERROR] Failed to apply dxvk.conf: {0}" -f $_.Exception.Message) $true
        }
    })

    # Keep Target Exe dropdown synced with Advanced DataGrid
    $controls['cmbTargetExe'].Tag = $ctx
    $controls['cmbTargetExe'].Add_SelectionChanged({
        param($EventSender)
        $c = $EventSender.Tag
        if ($EventSender.SelectedIndex -ge 0 -and $EventSender.SelectedIndex -lt $c.Controls['dgCandidates'].Items.Count) {
            $c.Controls['dgCandidates'].SelectedIndex = $EventSender.SelectedIndex
        }
    })

    # Live component description helper
    $controls['cmbComponent'].Tag = $ctx
    $controls['cmbComponent'].Add_SelectionChanged({
        param($EventSender)
        [void][System.Windows.Input.Mouse]::Capture($null)
        $c = $EventSender.Tag
        if (-not $c -or -not $EventSender.SelectedItem) { return }
        $c.Controls['txtComponentHelp'].Text = & $c.GetCompHelp ([string]$EventSender.SelectedItem) (Get-CompatLanguage)
    })

    # Language switch
    $controls['cmbLanguage'].Tag = $ctx
    $controls['cmbLanguage'].Add_SelectionChanged({
        param($EventSender)
        [void][System.Windows.Input.Mouse]::Capture($null)
        $c = $EventSender.Tag
        if (-not $c -or -not $EventSender.SelectedItem) { return }
        $langVal = [string]$EventSender.SelectedItem.Content
        & $c.ApplyLanguage $c $langVal
        & $c.WriteLog $c ("Language set to: {0}" -f $langVal) $false
    })

    # Collapsible log toggle & clear
    $controls['btnToggleLog'].Tag = $ctx
    $controls['btnToggleLog'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        $logBox = $c.Controls['txtLog']
        if ($logBox.Visibility -eq [System.Windows.Visibility]::Visible) {
            $logBox.Visibility = [System.Windows.Visibility]::Collapsed
            $EventSender.Content = Get-CompatText -Key 'gui_toggle_log_show'
        }
        else {
            $logBox.Visibility = [System.Windows.Visibility]::Visible
            $EventSender.Content = Get-CompatText -Key 'gui_toggle_log_hide'
        }
    })

    $controls['btnClearLog'].Tag = $ctx
    $controls['btnClearLog'].Add_Click({
        param($EventSender)
        $EventSender.Tag.Controls['txtLog'].Clear()
    })

    # Browse game folder (owned by WPF window)
    $controls['btnBrowseGame'].Tag = $ctx
    $controls['btnBrowseGame'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        [void][System.Windows.Input.Mouse]::Capture($null)
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Select game folder'
        try {
            $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($c.Window)).Handle
            $dialogRes = if ($hwnd -ne [IntPtr]::Zero -and ('DXVKManager.Native.Win32WindowOwner' -as [type])) {
                $owner = New-Object DXVKManager.Native.Win32WindowOwner($hwnd)
                $dlg.ShowDialog($owner)
            }
            else {
                $dlg.ShowDialog()
            }
            if ($dialogRes -eq [System.Windows.Forms.DialogResult]::OK) {
                $c.Controls['txtGamePath'].Text = $dlg.SelectedPath
                if (-not $c.IsBusy) {
                    & $c.RunScan $c
                }
            }
        }
        finally {
            $dlg.Dispose()
            [void][System.Windows.Input.Mouse]::Capture($null)
        }
    })

    # Browse local package (native WPF OpenFileDialog)
    $controls['btnBrowsePackage'].Tag = $ctx
    $controls['btnBrowsePackage'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        [void][System.Windows.Input.Mouse]::Capture($null)
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Filter = 'Archives (*.zip;*.tar.gz;*.tar.zst;*.7z)|*.zip;*.tar.gz;*.tar.zst;*.7z|All files (*.*)|*.*'
        if ($dlg.ShowDialog($c.Window) -eq $true) {
            $c.Controls['txtLocalPackage'].Text = $dlg.FileName
        }
        [void][System.Windows.Input.Mouse]::Capture($null)
    })

    $controls['btnRefreshCap'].Tag = $ctx
    $controls['btnRefreshCap'].Add_Click({ param($EventSender); & $EventSender.Tag.RunCapability $EventSender.Tag })

    $controls['btnScanGame'].Tag = $ctx
    $controls['btnScanGame'].Add_Click({ param($EventSender); & $EventSender.Tag.RunScan $EventSender.Tag })

    # Install Layer
    $controls['btnInstallLayer'].Tag = $ctx
    $controls['btnInstallLayer'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        $ctrl = $c.Controls
        $gp = $ctrl['txtGamePath'].Text
        if ([string]::IsNullOrWhiteSpace($gp)) { & $c.WriteLog $c '[!] Select a game folder first.' $true; return }

        $selIdx = $ctrl['cmbTargetExe'].SelectedIndex
        $exeArg = if ($selIdx -ge 0 -and $selIdx -lt $c.CandidateRows.Count) { $c.CandidateRows[$selIdx].ExePath } else { $null }
        $compSel = [string]$ctrl['cmbComponent'].SelectedItem
        $presetSel = [string]$ctrl['cmbPreset'].SelectedItem
        $localPkg = $ctrl['txtLocalPackage'].Text
        $conflictMode = if ($ctrl['chkReplaceSlots'].IsChecked) { 'replace' } else { 'abort' }
        $banRisk = [bool]$ctrl['chkAcceptBanRisk'].IsChecked

        $installParams = @{
            GamePath       = $gp
            SlotConflict   = $conflictMode
            NonInteractive = $true
            IAcceptBanRisk = $banRisk
        }
        if ($exeArg) { $installParams['ExePath'] = $exeArg }
        if ($compSel -and $compSel -ne '(auto)') { $installParams['Component'] = @($compSel) }
        if ($presetSel -and $presetSel -ne '(none)') { $installParams['Preset'] = $presetSel }
        if (-not [string]::IsNullOrWhiteSpace($localPkg)) { $installParams['LocalPackage'] = $localPkg }

        & $c.WriteLog $c ("[*] Installing {0}..." -f $compSel) $false
        & $c.SetBusy $c $true
        Invoke-CompatAsyncTask -ScriptBlock {
            param($Params)
            Install-CompatLayer @Params -Confirm:$false
        } -Parameters @{ Params = $installParams } -State $c -OnCompleted {
            param($res, $st)
            try {
                $r = $res | Select-Object -First 1
                & $st.WriteLog $st ("[OK] Installed {0} in '{1}'." -f ($r.Components -join ', '), $r.TargetDir) $false
            }
            finally {
                & $st.SetBusy $st $false
            }
            & $st.RunScan $st
        } -OnError {
            param($err, $st)
            try {
                & $st.WriteLog $st ("[ERROR] Install failed: {0}" -f $err) $true
            }
            finally {
                & $st.SetBusy $st $false
            }
        }
    })

    # Uninstall Layers (with friendly confirmation dialog)
    $controls['btnUninstallLayer'].Tag = $ctx
    $controls['btnUninstallLayer'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        $gp = $c.Controls['txtGamePath'].Text
        if ([string]::IsNullOrWhiteSpace($gp)) { & $c.WriteLog $c '[!] Select a game folder first.' $true; return }

        $title = Get-CompatText -Key 'gui_confirm_uninstall_title'
        $body = Get-CompatText -Key 'gui_confirm_uninstall_body'
        $confirm = [System.Windows.MessageBox]::Show($c.Window, $body, $title, [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Question)
        if ($confirm -ne [System.Windows.MessageBoxResult]::Yes) { return }

        & $c.SetBusy $c $true
        Invoke-CompatAsyncTask -ScriptBlock {
            param($GamePath)
            Uninstall-CompatLayer -GamePath $GamePath -Force -Confirm:$false
        } -Parameters @{ GamePath = $gp } -State $c -OnCompleted {
            param($res, $st)
            try {
                $r = $res | Select-Object -First 1
                & $st.WriteLog $st ("[OK] Uninstall status: {0}" -f $r.Status) $false
            }
            finally {
                & $st.SetBusy $st $false
            }
            & $st.RunScan $st
        } -OnError {
            param($err, $st)
            try {
                & $st.WriteLog $st ("[ERROR] Uninstall failed: {0}" -f $err) $true
            }
            finally {
                & $st.SetBusy $st $false
            }
        }
    })

    $buildEnvFromUi = {
        param($CtxObj)
        $ctrl = $CtxObj.Controls
        $envMap = @{}
        if (-not [string]::IsNullOrWhiteSpace($ctrl['txtDxvkHud'].Text)) { $envMap['DXVK_HUD'] = $ctrl['txtDxvkHud'].Text.Trim() }
        if (-not [string]::IsNullOrWhiteSpace($ctrl['txtVkd3dConfig'].Text)) { $envMap['VKD3D_CONFIG'] = $ctrl['txtVkd3dConfig'].Text.Trim() }
        foreach ($line in ($ctrl['txtCustomEnv'].Text -split "`r?`n")) {
            if ($line -match '^\s*([^=]+?)\s*=\s*(.+?)\s*$') {
                $envMap[$Matches[1]] = $Matches[2]
            }
        }
        $shims = @()
        if (-not [string]::IsNullOrWhiteSpace($ctrl['txtCompatLayer'].Text)) {
            $shims = @($ctrl['txtCompatLayer'].Text -split '\s+' | Where-Object { $_ })
        }
        return [PSCustomObject]@{ Env = $envMap; Shims = $shims }
    }

    $controls['btnGenLauncher'].Tag = @{ Ctx = $ctx; BuildEnv = $buildEnvFromUi }
    $controls['btnGenLauncher'].Add_Click({
        param($EventSender)
        $t = $EventSender.Tag
        $c = $t.Ctx
        $gp = $c.Controls['txtGamePath'].Text
        if ([string]::IsNullOrWhiteSpace($gp)) { & $c.WriteLog $c '[!] Select a game folder first.' $true; return }
        try {
            $parsed = & $t.BuildEnv $c
            $selIdx = $c.Controls['cmbTargetExe'].SelectedIndex
            $exeArg = if ($selIdx -ge 0 -and $selIdx -lt $c.CandidateRows.Count) { $c.CandidateRows[$selIdx].ExePath } else { $null }
            $res = if ($exeArg) {
                New-CompatLauncher -GamePath $gp -ExePath $exeArg -Env $parsed.Env -CompatLayer $parsed.Shims -NoLaunch -Confirm:$false
            }
            else {
                New-CompatLauncher -GamePath $gp -Env $parsed.Env -CompatLayer $parsed.Shims -NoLaunch -Confirm:$false
            }
            & $c.WriteLog $c ("[OK] Launcher generated: {0}" -f $res.CmdPath) $false
        }
        catch {
            & $c.WriteLog $c ("[ERROR] Launcher failed: {0}" -f $_.Exception.Message) $true
        }
    })

    $controls['btnPreviewEnv'].Tag = $ctx
    $controls['btnPreviewEnv'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        $gp = $c.Controls['txtGamePath'].Text
        if ([string]::IsNullOrWhiteSpace($gp)) { & $c.WriteLog $c '[!] Select a game folder first.' $true; return }
        try {
            $dry = Start-CompatGame -GamePath $gp -ShowEnv
            $pairs = ($dry.Env.Keys | ForEach-Object { "{0}={1}" -f $_, $dry.Env[$_] }) -join '; '
            & $c.WriteLog $c ("[ENV] CWD={0} | {1}" -f $dry.WorkingDirectory, $pairs) $true
        }
        catch {
            & $c.WriteLog $c ("[ERROR] Preview failed: {0}" -f $_.Exception.Message) $true
        }
    })

    $launchHandler = {
        param($EventSender)
        $c = $EventSender.Tag
        $gp = $c.Controls['txtGamePath'].Text
        if ([string]::IsNullOrWhiteSpace($gp)) { & $c.WriteLog $c '[!] Select a game folder first.' $true; return }
        try {
            $started = Start-CompatGame -GamePath $gp -Confirm:$false
            & $c.WriteLog $c ("[OK] Game launched (PID: {0})" -f $started.ProcessId) $false
        }
        catch {
            & $c.WriteLog $c ("[ERROR] Launch failed: {0}" -f $_.Exception.Message) $true
        }
    }

    $controls['btnLaunchGame'].Tag = $ctx
    $controls['btnLaunchGame'].Add_Click($launchHandler)
    $controls['btnQuickLaunch'].Tag = $ctx
    $controls['btnQuickLaunch'].Add_Click($launchHandler)

    # Benchmark A/B
    $controls['btnRunBench'].Tag = $ctx
    $controls['btnRunBench'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        $gp = $c.Controls['txtGamePath'].Text
        if ([string]::IsNullOrWhiteSpace($gp)) { & $c.WriteLog $c '[!] Select a game folder first.' $true; return }
        $dur = 60
        [void][int]::TryParse($c.Controls['txtBenchDuration'].Text, [ref]$dur)
        $mode = [string]$c.Controls['cmbBenchMode'].SelectedItem.Content

        & $c.SetBusy $c $true
        Invoke-CompatAsyncTask -ScriptBlock {
            param($GamePath, $Duration, $Mode)
            Measure-CompatPerformance -GamePath $GamePath -Duration $Duration -Mode $Mode
        } -Parameters @{ GamePath = $gp; Duration = $dur; Mode = $mode } -State $c -OnCompleted {
            param($res, $st)
            try {
                $b = $res | Select-Object -First 1
                if ($b) {
                    $summary = @(
                        ("RunId:          {0}" -f $b.RunId),
                        ("Mode:           {0}" -f $b.Mode),
                        ("Degraded Mode:  {0}" -f $b.DegradedMode),
                        ("Verdict:        {0}" -f $b.Verdict),
                        ("Delta (%):      {0}" -f $b.DeltaPercent),
                        ("Recommendation: {0}" -f $b.Recommendation)
                    ) -join "`r`n"
                    $st.Controls['txtBenchResult'].Text = $summary
                    & $st.WriteLog $st ("[BENCH] RunId={0} | Verdict={1}" -f $b.RunId, $b.Verdict) $false
                }
            }
            finally {
                & $st.SetBusy $st $false
            }
        } -OnError {
            param($err, $st)
            try {
                & $st.WriteLog $st ("[ERROR] Benchmark failed: {0}" -f $err) $true
            }
            finally {
                & $st.SetBusy $st $false
            }
        }
    })

    # Check updates
    $controls['btnCheckUpdates'].Tag = $ctx
    $controls['btnCheckUpdates'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        & $c.SetBusy $c $true
        Invoke-CompatAsyncTask -ScriptBlock {
            Update-DXVKManager -Check
        } -State $c -OnCompleted {
            param($res, $st)
            try {
                $u = $res | Select-Object -First 1
                if ($u) {
                    & $st.WriteLog $st ("[UPDATE] Current={0} | Remote={1} | Available={2}" -f $u.CurrentVersion, $u.RemoteVersion, $u.UpdateAvailable) $true
                }
            }
            finally {
                & $st.SetBusy $st $false
            }
        } -OnError {
            param($err, $st)
            try {
                & $st.WriteLog $st ("[ERROR] Update check failed: {0}" -f $err) $true
            }
            finally {
                & $st.SetBusy $st $false
            }
        }
    })

    $window.Tag = $ctx
    $window.Add_Loaded({
        [void][System.Windows.Input.Mouse]::Capture($null)
    })
    $window.Add_ContentRendered({
        param($EventSender)
        [void][System.Windows.Input.Mouse]::Capture($null)
        $c = $EventSender.Tag
        & $c.RunCapability $c
        if (-not [string]::IsNullOrWhiteSpace($c.Controls['txtGamePath'].Text)) {
            & $c.RunScan $c
        }
    })

    if ($NoShow) {
        return [PSCustomObject]@{
            PSTypeName = 'DXVKManager.GuiWindow'
            Window     = $window
            Controls   = $controls
        }
    }

    $window.Add_Closed({
        [System.Windows.Threading.Dispatcher]::CurrentDispatcher.InvokeShutdown()
    })
    $window.Show()
    [System.Windows.Threading.Dispatcher]::Run()
}
