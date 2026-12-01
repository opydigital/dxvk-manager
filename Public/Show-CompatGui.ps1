function Show-CompatGui {
    <#
    .SYNOPSIS
        Launches the native WPF graphical user interface for DXVKManager.
    .DESCRIPTION
        Loads UI\MainWindow.xaml in dark theme with sidebar navigation, guided
        3-step Quick Setup, en-us (default), pt-br, and es-es display languages, and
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
        [ValidateSet('en-us', 'pt-br', 'es-es')]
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
        'btnNavHome', 'btnNavAdvanced', 'btnNavLauncher', 'btnNavOptimize', 'btnNavOptiScaler', 'btnNavSystem',
        'pnlHome', 'pnlAdvanced', 'pnlLauncher', 'pnlOptimize', 'pnlOptiScaler', 'pnlSystem',
        'lblOptTitle', 'lblOptSubtitle', 'btnOptAutoDetect',
        'lblOptIntelTitle', 'lblOptIntelDesc', 'btnOptLoadIntel',
        'lblOptAmdTitle', 'lblOptAmdDesc', 'btnOptLoadAmd',
        'lblOptNvidiaTitle', 'lblOptNvidiaDesc', 'btnOptLoadNvidia',
        'lblOptCustomTitle', 'lblOptFpsCap', 'cmbOptFpsCap', 'lblOptThreads', 'cmbOptThreads',
        'lblOptGpl', 'cmbOptGpl', 'chkOptLowLatency', 'chkOptMemoryDefrag',
        'chkOptTearFree', 'chkOptNvLowLatency2', 'btnOptApply', 'lblOptPreview', 'txtOptPreview',
        'lblOsTitle', 'lblOsSubtitle', 'btnOsAutoDetect',
        'lblOsGameFolderLabel', 'txtOsGameFolderDisplay', 'btnOsBrowseGame',
        'lblOsStep1Preset', 'cmbOsRecommendedPreset', 'txtOsPresetHint',
        'lblOsStep2Monitor', 'btnOsHz0', 'btnOsHz60', 'btnOsHz75', 'btnOsHz90', 'btnOsHz100', 'btnOsHz120', 'btnOsHz144', 'btnOsHz165', 'cmbOsMonitorHz',
        'lblOsStep3Key', 'btnOsKeyHome', 'btnOsKeyEnd', 'btnOsKeyInsert',
        'chkOsDxvkCombo', 'lblOsProxyLabel', 'cmbOsProxyDll', 'txtOsComboNotice',
        'txtOsQuickSummary', 'btnOsQuickApply', 'btnOsQuickLoad', 'btnOsToggleAdvanced', 'pnlOsAdvancedWrap',
        'lblOsIntelTitle', 'lblOsIntelDesc', 'btnOsLoadIntel',
        'lblOsAmdTitle', 'lblOsAmdDesc', 'btnOsLoadAmd',
        'lblOsNvidiaTitle', 'lblOsNvidiaDesc', 'btnOsLoadNvidia',
        'lblOsCustomTitle',
        'btnOsTabUpscaling', 'btnOsTabFrameGen', 'btnOsTabLatency', 'btnOsTabTextures', 'btnOsTabCompat', 'btnOsTabMenu',
        'pnlOsTabUpscaling', 'pnlOsTabFrameGen', 'pnlOsTabLatency', 'pnlOsTabTextures', 'pnlOsTabCompat', 'pnlOsTabMenu',
        'descOsTabUpscaling', 'descOsTabFrameGen', 'descOsTabLatency', 'descOsTabTextures', 'descOsTabCompat', 'descOsTabMenu',
        'lblOsAmdTier', 'cmbOsAmdTier', 'descOsAmdTier',
        'lblOsDx12', 'cmbOsDx12', 'descOsDx12',
        'lblOsDx11', 'cmbOsDx11', 'descOsDx11',
        'lblOsVulkan', 'cmbOsVulkan', 'descOsVulkan',
        'lblOsSharpShader', 'cmbOsSharpShader', 'descOsSharpShader',
        'lblOsSharpStrength', 'cmbOsSharpStrength', 'descOsSharpStrength',
        'lblOsOutputMult', 'cmbOsOutputMult', 'descOsOutputMult',
        'lblOsDownscaler', 'cmbOsDownscaler', 'descOsDownscaler',
        'chkOsOverrideSharpness', 'descOsOverrideSharpness',
        'chkOsCasEnabled', 'descOsCasEnabled',
        'chkOsOutputScaling', 'descOsOutputScaling',
        'lblOsFgEnabled', 'cmbOsFgEnabled', 'descOsFgEnabled',
        'lblOsFgInput', 'cmbOsFgInput', 'descOsFgInput',
        'lblOsFgOutput', 'cmbOsFgOutput', 'descOsFgOutput',
        'lblOsFgModel', 'cmbOsFgModel', 'descOsFgModel',
        'chkOsFgAllowAsync', 'descOsFgAllowAsync',
        'chkOsFgDrawUi', 'descOsFgDrawUi',
        'chkOsOptiFgHudFix', 'descOsOptiFgHudFix',
        'chkOsOptiFgDisableHudFix', 'descOsOptiFgDisableHudFix',
        'lblOsFpsLimit', 'cmbOsFpsLimit', 'descOsFpsLimit',
        'lblOsLowLatencyOut', 'cmbOsLowLatencyOut', 'descOsLowLatencyOut',
        'lblOsForceReflex', 'cmbOsForceReflex', 'descOsForceReflex',
        'lblOsVsyncOverride', 'cmbOsVsyncOverride', 'descOsVsyncOverride',
        'lblOsVsyncInterval', 'cmbOsVsyncInterval', 'descOsVsyncInterval',
        'lblOsForceVsync', 'cmbOsForceVsync', 'descOsForceVsync',
        'chkOsUseFakenvapi', 'descOsUseFakenvapi',
        'chkOsDisableFlipMetering', 'descOsDisableFlipMetering',
        'chkOsNoXellOnNvidia', 'descOsNoXellOnNvidia',
        'lblOsAniso', 'cmbOsAniso', 'descOsAniso',
        'lblOsMipmapBias', 'cmbOsMipmapBias', 'descOsMipmapBias',
        'chkOsMipmapFixed', 'descOsMipmapFixed',
        'chkOsMipmapAll', 'descOsMipmapAll',
        'lblOsSpoofDxgi', 'cmbOsSpoofDxgi', 'descOsSpoofDxgi',
        'chkOsSpoofStreamline', 'descOsSpoofStreamline',
        'chkOsSpoofHags', 'descOsSpoofHags',
        'chkOsSpoofVulkan', 'descOsSpoofVulkan',
        'chkOsUeIntelAtomics', 'descOsUeIntelAtomics',
        'chkOsHotSwap', 'descOsHotSwap',
        'chkOsLoadAsi', 'descOsLoadAsi',
        'chkOsLoadReshade', 'descOsLoadReshade',
        'chkOsLoadSpecialK', 'descOsLoadSpecialK',
        'lblOsShortcut', 'cmbOsShortcutKey', 'descOsShortcut',
        'lblOsFgShortcut', 'cmbOsFgShortcutKey', 'descOsFgShortcut',
        'lblOsFpsShortcut', 'cmbOsFpsShortcutKey', 'descOsFpsShortcut',
        'lblOsFpsOverlayType', 'cmbOsFpsOverlayType', 'descOsFpsOverlayType',
        'lblOsMenuScale', 'cmbOsMenuScale', 'descOsMenuScale',
        'chkOsOverlayMenu', 'descOsOverlayMenu',
        'chkOsShowFps', 'descOsShowFps',
        'chkOsDisableSplash', 'descOsDisableSplash',
        'chkOsFpsHorizontal', 'descOsFpsHorizontal',
        'chkOsExtendedLimits', 'descOsExtendedLimits',
        'chkOsLightTheme', 'descOsLightTheme',
        'btnOsApply', 'btnOsLoadExisting', 'lblOsPreview', 'txtOsPreview',
        'lblStep1Title', 'lblStep1Desc', 'txtGamePath', 'btnBrowseGame', 'btnScanGame',
        'lblStep2Title', 'bdStatusPill', 'lblGameStatusPill', 'txtDiscoveryBanner', 'lblTargetExe', 'cmbTargetExe',
        'lblStep3Title', 'lblComponent', 'cmbComponent', 'txtComponentHelp',
        'btnInstallLayer', 'btnQuickLaunch', 'btnUninstallLayer', 'btnPurgeAll',
        'lblPreset', 'cmbPreset', 'lblLocalPackage', 'txtLocalPackage', 'btnBrowsePackage',
        'chkDeepScan', 'chkReplaceSlots', 'chkAcceptBanRisk',
        'dgCandidates', 'lblDiscoveredExes', 'lblInstalledStack', 'dgSlots',
        'txtDxvkHud', 'txtCompatLayer', 'lblEnvVars', 'txtCustomEnv',
        'btnGenLauncher', 'btnPreviewEnv', 'btnLaunchGame',
        'lblBenchDuration', 'txtBenchDuration', 'lblBenchMode', 'cmbBenchMode', 'btnRunBench', 'txtBenchResult',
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
        if ($comp.id -eq 'dxvk') {
            [void]$controls['cmbComponent'].Items.Add('dxvk+optiscaler')
        }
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
            '(auto)'          { 'gui_comp_help_auto' }
            'dxvk'            { 'gui_comp_help_dxvk' }
            'dxvk+optiscaler' { 'gui_comp_help_dxvk_optiscaler' }
            'dxvk-legacy'     { 'gui_comp_help_dxvk_legacy' }
            'd8vk'            { 'gui_comp_help_d8vk' }
            'dxwrapper'       { 'gui_comp_help_dxwrapper' }
            'ddrawcompat'     { 'gui_comp_help_ddraw' }
            'cnc-ddraw'       { 'gui_comp_help_cnc' }
            'dgvoodoo2'       { 'gui_comp_help_dgvoodoo2' }
            'wined3d-win'     { 'gui_comp_help_wined3d' }
            'nglide'          { 'gui_comp_help_nglide' }
            'dxvk-nvapi'      { 'gui_comp_help_dxvk_nvapi' }
            'dxvk-gplasync'   { 'gui_comp_help_dxvk_gplasync' }
            'mesa-dist-win'   { 'gui_comp_help_mesa' }
            'lavapipe'        { 'gui_comp_help_lavapipe' }
            'dsoal'           { 'gui_comp_help_dsoal' }
            'openal-soft'     { 'gui_comp_help_openal' }
            'indirectsound'   { 'gui_comp_help_indirectsound' }
            'faudio'          { 'gui_comp_help_faudio' }
            'winmm-cdaudio'   { 'gui_comp_help_cdaudio' }
            'dinputto8'       { 'gui_comp_help_dinputto8' }
            'xinput-plus'     { 'gui_comp_help_xinput' }
            'reshade'         { 'gui_comp_help_reshade' }
            'special-k'       { 'gui_comp_help_specialk' }
            'magpie'          { 'gui_comp_help_magpie' }
            'dxwnd'           { 'gui_comp_help_dxwnd' }
            'optiscaler'      { 'gui_comp_help_optiscaler' }
            'presentmon'      { 'gui_comp_help_presentmon' }
            default           { 'gui_comp_help_default' }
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
        foreach ($btnName in @('btnScanGame', 'btnInstallLayer', 'btnQuickLaunch', 'btnUninstallLayer', 'btnPurgeAll', 'btnRefreshCap', 'btnGenLauncher', 'btnPreviewEnv', 'btnLaunchGame', 'btnRunBench', 'btnCheckUpdates', 'btnOptApply', 'btnOsApply', 'btnOsLoadExisting', 'btnOsQuickApply', 'btnOsQuickLoad')) {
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
            Optimize   = @{ Panel = $c['pnlOptimize'];   Btn = $c['btnNavOptimize'] }
            OptiScaler = @{ Panel = $c['pnlOptiScaler']; Btn = $c['btnNavOptiScaler'] }
            System     = @{ Panel = $c['pnlSystem'];     Btn = $c['btnNavSystem'] }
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
        $c['btnNavOptiScaler'].Content = Get-CompatText -Key 'gui_nav_optiscaler' -Language $Lang
        $c['btnNavSystem'].Content = Get-CompatText -Key 'gui_nav_system' -Language $Lang
        $c['lblOsTitle'].Text = Get-CompatText -Key 'gui_os_title' -Language $Lang
        $c['lblOsSubtitle'].Text = Get-CompatText -Key 'gui_os_subtitle' -Language $Lang
        $c['btnOsAutoDetect'].Content = Get-CompatText -Key 'gui_os_autodetect' -Language $Lang
        $c['lblOsGameFolderLabel'].Text = Get-CompatText -Key 'gui_os_game_folder_label' -Language $Lang
        if ([string]::IsNullOrWhiteSpace($c['txtGamePath'].Text)) {
            $c['txtOsGameFolderDisplay'].Text = Get-CompatText -Key 'gui_os_game_none' -Language $Lang
        }
        $c['btnOsBrowseGame'].Content = Get-CompatText -Key 'gui_browse' -Language $Lang
        $c['lblOsStep1Preset'].Text = Get-CompatText -Key 'gui_os_step1_preset' -Language $Lang
        $c['lblOsStep2Monitor'].Text = Get-CompatText -Key 'gui_os_step2_monitor' -Language $Lang
        $c['lblOsStep3Key'].Text = Get-CompatText -Key 'gui_os_step3_key' -Language $Lang
        $c['btnOsHz0'].Content = Get-CompatText -Key 'gui_os_hz_unlocked' -Language $Lang
        $c['btnOsKeyHome'].Content = Get-CompatText -Key 'gui_os_key_home' -Language $Lang
        $c['btnOsKeyEnd'].Content = Get-CompatText -Key 'gui_os_key_end' -Language $Lang
        $c['btnOsKeyInsert'].Content = Get-CompatText -Key 'gui_os_key_insert' -Language $Lang
        $c['chkOsDxvkCombo'].Content = Get-CompatText -Key 'gui_os_dxvk_combo' -Language $Lang
        $c['lblOsProxyLabel'].Text = Get-CompatText -Key 'gui_os_proxy_label' -Language $Lang
        $c['btnOsQuickApply'].Content = Get-CompatText -Key 'gui_os_save_quick_btn' -Language $Lang
        $c['btnOsQuickLoad'].Content = Get-CompatText -Key 'gui_os_load_existing_btn' -Language $Lang
        $advVisible = ($c['pnlOsAdvancedWrap'].Visibility -eq [System.Windows.Visibility]::Visible)
        $c['btnOsToggleAdvanced'].Content = Get-CompatText -Key $(if ($advVisible) { 'gui_os_adv_hide' } else { 'gui_os_adv_show' }) -Language $Lang
        if ($CtxObj.OsHelpers -and $CtxObj.OsHelpers.Refresh) {
            & $CtxObj.OsHelpers.Refresh $CtxObj
        }
        $c['lblOsIntelTitle'].Text = Get-CompatText -Key 'gui_os_intel_title' -Language $Lang
        $c['lblOsIntelDesc'].Text = Get-CompatText -Key 'gui_os_intel_desc' -Language $Lang
        $c['btnOsLoadIntel'].Content = Get-CompatText -Key 'gui_os_intel_btn' -Language $Lang
        $c['lblOsAmdTitle'].Text = Get-CompatText -Key 'gui_os_amd_title' -Language $Lang
        $c['lblOsAmdDesc'].Text = Get-CompatText -Key 'gui_os_amd_desc' -Language $Lang
        $c['btnOsLoadAmd'].Content = Get-CompatText -Key 'gui_os_amd_btn' -Language $Lang
        $c['lblOsNvidiaTitle'].Text = Get-CompatText -Key 'gui_os_nvidia_title' -Language $Lang
        $c['lblOsNvidiaDesc'].Text = Get-CompatText -Key 'gui_os_nvidia_desc' -Language $Lang
        $c['btnOsLoadNvidia'].Content = Get-CompatText -Key 'gui_os_nvidia_btn' -Language $Lang
        $c['lblOsCustomTitle'].Text = Get-CompatText -Key 'gui_os_custom_title' -Language $Lang
        $c['btnOsTabUpscaling'].Content = Get-CompatText -Key 'gui_os_tab_upscaling' -Language $Lang
        $c['btnOsTabFrameGen'].Content = Get-CompatText -Key 'gui_os_tab_framegen' -Language $Lang
        $c['btnOsTabLatency'].Content = Get-CompatText -Key 'gui_os_tab_latency' -Language $Lang
        $c['btnOsTabTextures'].Content = Get-CompatText -Key 'gui_os_tab_textures' -Language $Lang
        $c['btnOsTabCompat'].Content = Get-CompatText -Key 'gui_os_tab_compat' -Language $Lang
        $c['btnOsTabMenu'].Content = Get-CompatText -Key 'gui_os_tab_menu' -Language $Lang
        $c['lblOsAmdTier'].Text = Get-CompatText -Key 'gui_os_amd_tier' -Language $Lang
        $c['lblOsDx12'].Text = Get-CompatText -Key 'gui_os_dx12' -Language $Lang
        $c['lblOsDx11'].Text = Get-CompatText -Key 'gui_os_dx11' -Language $Lang
        $c['lblOsVulkan'].Text = Get-CompatText -Key 'gui_os_vulkan' -Language $Lang
        $c['lblOsSharpShader'].Text = Get-CompatText -Key 'gui_os_sharp_shader' -Language $Lang
        $c['lblOsSharpStrength'].Text = Get-CompatText -Key 'gui_os_sharp_strength' -Language $Lang
        $c['chkOsOverrideSharpness'].Content = Get-CompatText -Key 'gui_os_override_sharp' -Language $Lang
        $c['chkOsCasEnabled'].Content = Get-CompatText -Key 'gui_os_cas_enabled' -Language $Lang
        $c['chkOsOutputScaling'].Content = Get-CompatText -Key 'gui_os_output_scaling' -Language $Lang
        $c['lblOsOutputMult'].Text = Get-CompatText -Key 'gui_os_output_mult' -Language $Lang
        $c['lblOsDownscaler'].Text = Get-CompatText -Key 'gui_os_downscaler' -Language $Lang
        $c['lblOsFgEnabled'].Text = Get-CompatText -Key 'gui_os_fg_enabled' -Language $Lang
        $c['lblOsFgInput'].Text = Get-CompatText -Key 'gui_os_fg_input' -Language $Lang
        $c['lblOsFgOutput'].Text = Get-CompatText -Key 'gui_os_fg_output' -Language $Lang
        $c['lblOsFgModel'].Text = Get-CompatText -Key 'gui_os_fg_model' -Language $Lang
        $c['chkOsFgAllowAsync'].Content = Get-CompatText -Key 'gui_os_fg_async' -Language $Lang
        $c['chkOsFgDrawUi'].Content = Get-CompatText -Key 'gui_os_fg_draw_ui' -Language $Lang
        $c['chkOsOptiFgHudFix'].Content = Get-CompatText -Key 'gui_os_optifg_hudfix' -Language $Lang
        $c['chkOsOptiFgDisableHudFix'].Content = Get-CompatText -Key 'gui_os_optifg_disable_hudfix' -Language $Lang
        $c['lblOsFpsLimit'].Text = Get-CompatText -Key 'gui_os_fps_limit' -Language $Lang
        $c['lblOsLowLatencyOut'].Text = Get-CompatText -Key 'gui_os_low_latency_out' -Language $Lang
        $c['lblOsForceReflex'].Text = Get-CompatText -Key 'gui_os_force_reflex' -Language $Lang
        $c['lblOsVsyncOverride'].Text = Get-CompatText -Key 'gui_os_vsync_override' -Language $Lang
        $c['lblOsVsyncInterval'].Text = Get-CompatText -Key 'gui_os_vsync_interval' -Language $Lang
        $c['lblOsForceVsync'].Text = Get-CompatText -Key 'gui_os_force_vsync' -Language $Lang
        $c['chkOsUseFakenvapi'].Content = Get-CompatText -Key 'gui_os_use_fakenvapi' -Language $Lang
        $c['chkOsDisableFlipMetering'].Content = Get-CompatText -Key 'gui_os_disable_flip_metering' -Language $Lang
        $c['chkOsNoXellOnNvidia'].Content = Get-CompatText -Key 'gui_os_no_xell_nvidia' -Language $Lang
        $c['lblOsAniso'].Text = Get-CompatText -Key 'gui_os_aniso' -Language $Lang
        $c['lblOsMipmapBias'].Text = Get-CompatText -Key 'gui_os_mipmap_bias' -Language $Lang
        $c['chkOsMipmapFixed'].Content = Get-CompatText -Key 'gui_os_mipmap_fixed' -Language $Lang
        $c['chkOsMipmapAll'].Content = Get-CompatText -Key 'gui_os_mipmap_all' -Language $Lang
        $c['lblOsSpoofDxgi'].Text = Get-CompatText -Key 'gui_os_spoof_dxgi' -Language $Lang
        $c['chkOsSpoofStreamline'].Content = Get-CompatText -Key 'gui_os_spoof_streamline' -Language $Lang
        $c['chkOsSpoofHags'].Content = Get-CompatText -Key 'gui_os_spoof_hags' -Language $Lang
        $c['chkOsSpoofVulkan'].Content = Get-CompatText -Key 'gui_os_spoof_vulkan' -Language $Lang
        $c['chkOsUeIntelAtomics'].Content = Get-CompatText -Key 'gui_os_ue_intel_atomics' -Language $Lang
        $c['chkOsHotSwap'].Content = Get-CompatText -Key 'gui_os_hot_swap' -Language $Lang
        $c['chkOsLoadAsi'].Content = Get-CompatText -Key 'gui_os_load_asi' -Language $Lang
        $c['chkOsLoadReshade'].Content = Get-CompatText -Key 'gui_os_load_reshade' -Language $Lang
        $c['chkOsLoadSpecialK'].Content = Get-CompatText -Key 'gui_os_load_specialk' -Language $Lang
        $c['lblOsShortcut'].Text = Get-CompatText -Key 'gui_os_shortcut' -Language $Lang
        $c['lblOsFgShortcut'].Text = Get-CompatText -Key 'gui_os_fg_shortcut' -Language $Lang
        $c['lblOsFpsShortcut'].Text = Get-CompatText -Key 'gui_os_fps_shortcut' -Language $Lang
        $c['lblOsFpsOverlayType'].Text = Get-CompatText -Key 'gui_os_fps_type' -Language $Lang
        $c['lblOsMenuScale'].Text = Get-CompatText -Key 'gui_os_menu_scale' -Language $Lang
        $c['chkOsOverlayMenu'].Content = Get-CompatText -Key 'gui_os_overlay_menu' -Language $Lang
        $c['chkOsShowFps'].Content = Get-CompatText -Key 'gui_os_show_fps' -Language $Lang
        $c['chkOsDisableSplash'].Content = Get-CompatText -Key 'gui_os_disable_splash' -Language $Lang
        $c['chkOsFpsHorizontal'].Content = Get-CompatText -Key 'gui_os_fps_horiz' -Language $Lang
        $c['chkOsExtendedLimits'].Content = Get-CompatText -Key 'gui_os_extended_limits' -Language $Lang
        $c['chkOsLightTheme'].Content = Get-CompatText -Key 'gui_os_light_theme' -Language $Lang

        $tabDescs = [ordered]@{
            'descOsTabUpscaling' = 'gui_os_tab_upscaling_desc'
            'descOsTabFrameGen'  = 'gui_os_tab_framegen_desc'
            'descOsTabLatency'   = 'gui_os_tab_latency_desc'
            'descOsTabTextures'  = 'gui_os_tab_textures_desc'
            'descOsTabCompat'    = 'gui_os_tab_compat_desc'
            'descOsTabMenu'      = 'gui_os_tab_menu_desc'
        }
        foreach ($tdKey in $tabDescs.Keys) {
            if ($c[$tdKey]) {
                $c[$tdKey].Text = Get-CompatText -Key $tabDescs[$tdKey] -Language $Lang
            }
        }

        $osFieldDescs = @(
            @{ Desc = 'descOsAmdTier'; Ctrl = 'cmbOsAmdTier'; Key = 'gui_os_desc_amd_tier' },
            @{ Desc = 'descOsDx12'; Ctrl = 'cmbOsDx12'; Key = 'gui_os_desc_dx12' },
            @{ Desc = 'descOsDx11'; Ctrl = 'cmbOsDx11'; Key = 'gui_os_desc_dx11' },
            @{ Desc = 'descOsVulkan'; Ctrl = 'cmbOsVulkan'; Key = 'gui_os_desc_vulkan' },
            @{ Desc = 'descOsSharpShader'; Ctrl = 'cmbOsSharpShader'; Key = 'gui_os_desc_sharp_shader' },
            @{ Desc = 'descOsSharpStrength'; Ctrl = 'cmbOsSharpStrength'; Key = 'gui_os_desc_sharp_strength' },
            @{ Desc = 'descOsOutputMult'; Ctrl = 'cmbOsOutputMult'; Key = 'gui_os_desc_output_mult' },
            @{ Desc = 'descOsDownscaler'; Ctrl = 'cmbOsDownscaler'; Key = 'gui_os_desc_downscaler' },
            @{ Desc = 'descOsOverrideSharpness'; Ctrl = 'chkOsOverrideSharpness'; Key = 'gui_os_desc_override_sharpness' },
            @{ Desc = 'descOsCasEnabled'; Ctrl = 'chkOsCasEnabled'; Key = 'gui_os_desc_cas_enabled' },
            @{ Desc = 'descOsOutputScaling'; Ctrl = 'chkOsOutputScaling'; Key = 'gui_os_desc_output_scaling' },
            @{ Desc = 'descOsFgEnabled'; Ctrl = 'cmbOsFgEnabled'; Key = 'gui_os_desc_fg_enabled' },
            @{ Desc = 'descOsFgInput'; Ctrl = 'cmbOsFgInput'; Key = 'gui_os_desc_fg_input' },
            @{ Desc = 'descOsFgOutput'; Ctrl = 'cmbOsFgOutput'; Key = 'gui_os_desc_fg_output' },
            @{ Desc = 'descOsFgModel'; Ctrl = 'cmbOsFgModel'; Key = 'gui_os_desc_fg_model' },
            @{ Desc = 'descOsFgAllowAsync'; Ctrl = 'chkOsFgAllowAsync'; Key = 'gui_os_desc_fg_async' },
            @{ Desc = 'descOsFgDrawUi'; Ctrl = 'chkOsFgDrawUi'; Key = 'gui_os_desc_fg_draw_ui' },
            @{ Desc = 'descOsOptiFgHudFix'; Ctrl = 'chkOsOptiFgHudFix'; Key = 'gui_os_desc_optifg_hudfix' },
            @{ Desc = 'descOsOptiFgDisableHudFix'; Ctrl = 'chkOsOptiFgDisableHudFix'; Key = 'gui_os_desc_optifg_disable_hudfix' },
            @{ Desc = 'descOsFpsLimit'; Ctrl = 'cmbOsFpsLimit'; Key = 'gui_os_desc_fps_limit' },
            @{ Desc = 'descOsLowLatencyOut'; Ctrl = 'cmbOsLowLatencyOut'; Key = 'gui_os_desc_low_latency_out' },
            @{ Desc = 'descOsForceReflex'; Ctrl = 'cmbOsForceReflex'; Key = 'gui_os_desc_force_reflex' },
            @{ Desc = 'descOsVsyncOverride'; Ctrl = 'cmbOsVsyncOverride'; Key = 'gui_os_desc_vsync_override' },
            @{ Desc = 'descOsVsyncInterval'; Ctrl = 'cmbOsVsyncInterval'; Key = 'gui_os_desc_vsync_interval' },
            @{ Desc = 'descOsForceVsync'; Ctrl = 'cmbOsForceVsync'; Key = 'gui_os_desc_force_vsync' },
            @{ Desc = 'descOsUseFakenvapi'; Ctrl = 'chkOsUseFakenvapi'; Key = 'gui_os_desc_use_fakenvapi' },
            @{ Desc = 'descOsDisableFlipMetering'; Ctrl = 'chkOsDisableFlipMetering'; Key = 'gui_os_desc_disable_flip_metering' },
            @{ Desc = 'descOsNoXellOnNvidia'; Ctrl = 'chkOsNoXellOnNvidia'; Key = 'gui_os_desc_no_xell_nvidia' },
            @{ Desc = 'descOsAniso'; Ctrl = 'cmbOsAniso'; Key = 'gui_os_desc_aniso' },
            @{ Desc = 'descOsMipmapBias'; Ctrl = 'cmbOsMipmapBias'; Key = 'gui_os_desc_mipmap_bias' },
            @{ Desc = 'descOsMipmapFixed'; Ctrl = 'chkOsMipmapFixed'; Key = 'gui_os_desc_mipmap_fixed' },
            @{ Desc = 'descOsMipmapAll'; Ctrl = 'chkOsMipmapAll'; Key = 'gui_os_desc_mipmap_all' },
            @{ Desc = 'descOsSpoofDxgi'; Ctrl = 'cmbOsSpoofDxgi'; Key = 'gui_os_desc_spoof_dxgi' },
            @{ Desc = 'descOsSpoofStreamline'; Ctrl = 'chkOsSpoofStreamline'; Key = 'gui_os_desc_spoof_streamline' },
            @{ Desc = 'descOsSpoofHags'; Ctrl = 'chkOsSpoofHags'; Key = 'gui_os_desc_spoof_hags' },
            @{ Desc = 'descOsSpoofVulkan'; Ctrl = 'chkOsSpoofVulkan'; Key = 'gui_os_desc_spoof_vulkan' },
            @{ Desc = 'descOsUeIntelAtomics'; Ctrl = 'chkOsUeIntelAtomics'; Key = 'gui_os_desc_ue_intel_atomics' },
            @{ Desc = 'descOsHotSwap'; Ctrl = 'chkOsHotSwap'; Key = 'gui_os_desc_hot_swap' },
            @{ Desc = 'descOsLoadAsi'; Ctrl = 'chkOsLoadAsi'; Key = 'gui_os_desc_load_asi' },
            @{ Desc = 'descOsLoadReshade'; Ctrl = 'chkOsLoadReshade'; Key = 'gui_os_desc_load_reshade' },
            @{ Desc = 'descOsLoadSpecialK'; Ctrl = 'chkOsLoadSpecialK'; Key = 'gui_os_desc_load_specialk' },
            @{ Desc = 'descOsShortcut'; Ctrl = 'cmbOsShortcutKey'; Key = 'gui_os_desc_shortcut' },
            @{ Desc = 'descOsFgShortcut'; Ctrl = 'cmbOsFgShortcutKey'; Key = 'gui_os_desc_fg_shortcut' },
            @{ Desc = 'descOsFpsShortcut'; Ctrl = 'cmbOsFpsShortcutKey'; Key = 'gui_os_desc_fps_shortcut' },
            @{ Desc = 'descOsFpsOverlayType'; Ctrl = 'cmbOsFpsOverlayType'; Key = 'gui_os_desc_fps_overlay_type' },
            @{ Desc = 'descOsMenuScale'; Ctrl = 'cmbOsMenuScale'; Key = 'gui_os_desc_menu_scale' },
            @{ Desc = 'descOsOverlayMenu'; Ctrl = 'chkOsOverlayMenu'; Key = 'gui_os_desc_overlay_menu' },
            @{ Desc = 'descOsShowFps'; Ctrl = 'chkOsShowFps'; Key = 'gui_os_desc_show_fps' },
            @{ Desc = 'descOsDisableSplash'; Ctrl = 'chkOsDisableSplash'; Key = 'gui_os_desc_disable_splash' },
            @{ Desc = 'descOsFpsHorizontal'; Ctrl = 'chkOsFpsHorizontal'; Key = 'gui_os_desc_fps_horizontal' },
            @{ Desc = 'descOsExtendedLimits'; Ctrl = 'chkOsExtendedLimits'; Key = 'gui_os_desc_extended_limits' },
            @{ Desc = 'descOsLightTheme'; Ctrl = 'chkOsLightTheme'; Key = 'gui_os_desc_light_theme' }
        )
        foreach ($fd in $osFieldDescs) {
            $descTxt = Get-CompatText -Key $fd.Key -Language $Lang
            if ($c[$fd.Desc]) { $c[$fd.Desc].Text = $descTxt }
            if ($c[$fd.Ctrl]) { $c[$fd.Ctrl].ToolTip = $descTxt }
        }
        $c['lblOsPreview'].Text = Get-CompatText -Key 'gui_os_preview' -Language $Lang
        $c['btnOsApply'].Content = Get-CompatText -Key 'gui_os_apply_btn' -Language $Lang
        $c['btnOsLoadExisting'].Content = Get-CompatText -Key 'gui_os_load_existing_btn' -Language $Lang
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
        $c['btnPurgeAll'].Content = Get-CompatText -Key 'gui_btn_purge_all' -Language $Lang
        $c['btnPurgeAll'].ToolTip = Get-CompatText -Key 'gui_btn_purge_tooltip' -Language $Lang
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
        $c['lblDiscoveredExes'].Text = Get-CompatText -Key 'gui_lbl_discovered_exes' -Language $Lang
        $c['lblBenchDuration'].Text = Get-CompatText -Key 'gui_lbl_bench_duration' -Language $Lang
        $c['lblBenchMode'].Text = Get-CompatText -Key 'gui_lbl_bench_mode' -Language $Lang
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

                    # Combined DXVK + OptiScaler detection notice
                    $topArch = if ($rows.Count -gt 0) { $rows[0].Architecture } else { '' }
                    $hasDxvk = ($stackObj.Installed -and ($stackObj.Layers | Where-Object { $_.componentId -in @('dxvk', 'dxvk-legacy') }).Count -gt 0)
                    if ($topArch -eq 'x32') {
                        $st.Controls['txtOsComboNotice'].Text = Get-CompatText -Key 'gui_os_notice_x32'
                        $st.Controls['txtOsComboNotice'].Visibility = [System.Windows.Visibility]::Visible
                    }
                    elseif ($topArch -eq 'x64' -and $hasDxvk) {
                        $st.IsUpdatingOsUi = $true
                        try {
                            $st.Controls['chkOsDxvkCombo'].IsChecked = $true
                            & $st.OsHelpers.SelectItem $st.Controls['cmbOsProxyDll'] 'winmm.dll'
                        }
                        finally {
                            $st.IsUpdatingOsUi = $false
                        }
                        $st.Controls['txtOsComboNotice'].Text = Get-CompatText -Key 'gui_os_notice_dxvk_x64'
                        $st.Controls['txtOsComboNotice'].Visibility = [System.Windows.Visibility]::Visible
                        & $st.OsHelpers.Refresh $st
                    }
                    else {
                        $st.Controls['txtOsComboNotice'].Visibility = [System.Windows.Visibility]::Collapsed
                    }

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
        ActiveOsVendor   = 'AMD'
        ActiveOsPresetId = ''
        IsUpdatingOsUi   = $false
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
            SubTabIdleBg  = $brushConverter.ConvertFromString('#1E2433')
        }
    }

    & $switchPage $ctx 'Home'
    & $applyLanguage $ctx $Language
    if ($Language -eq 'pt-br') {
        $controls['cmbLanguage'].SelectedIndex = 1
    }
    elseif ($Language -eq 'es-es') {
        $controls['cmbLanguage'].SelectedIndex = 2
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
    $controls['btnNavOptiScaler'].Tag = $ctx
    $controls['btnNavOptiScaler'].Add_Click({ param($EventSender); & $EventSender.Tag.SwitchPage $EventSender.Tag 'OptiScaler' })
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
        $lines = @('# Preview - dxvk.conf (DXVKManager v0.0.3)')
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

    # OptiScaler (Intel XeSS / AMD FSR / NVIDIA DLSS) helpers & handlers
    $switchOsTab = {
        param($CtxObj, [string]$TabName)
        $c = $CtxObj.Controls
        $tabs = @{
            Upscaling = @{ Panel = $c['pnlOsTabUpscaling']; Btn = $c['btnOsTabUpscaling'] }
            FrameGen  = @{ Panel = $c['pnlOsTabFrameGen'];  Btn = $c['btnOsTabFrameGen'] }
            Latency   = @{ Panel = $c['pnlOsTabLatency'];   Btn = $c['btnOsTabLatency'] }
            Textures  = @{ Panel = $c['pnlOsTabTextures'];  Btn = $c['btnOsTabTextures'] }
            Compat    = @{ Panel = $c['pnlOsTabCompat'];    Btn = $c['btnOsTabCompat'] }
            Menu      = @{ Panel = $c['pnlOsTabMenu'];      Btn = $c['btnOsTabMenu'] }
        }
        foreach ($k in $tabs.Keys) {
            $active = ($k -eq $TabName)
            $tabs[$k].Panel.Visibility = if ($active) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
            $tabs[$k].Btn.Background = if ($active) { $CtxObj.Brushes.NavActiveBg } else { $CtxObj.Brushes.SubTabIdleBg }
            $tabs[$k].Btn.Foreground = if ($active) { $CtxObj.Brushes.White } else { $CtxObj.Brushes.Muted }
        }
    }

    & $switchOsTab $ctx 'Upscaling'
    foreach ($tabPair in @(
        @{ Btn = 'btnOsTabUpscaling'; Tab = 'Upscaling' },
        @{ Btn = 'btnOsTabFrameGen';  Tab = 'FrameGen' },
        @{ Btn = 'btnOsTabLatency';   Tab = 'Latency' },
        @{ Btn = 'btnOsTabTextures';  Tab = 'Textures' },
        @{ Btn = 'btnOsTabCompat';    Tab = 'Compat' },
        @{ Btn = 'btnOsTabMenu';      Tab = 'Menu' }
    )) {
        $controls[$tabPair.Btn].Tag = @{ Ctx = $ctx; Switch = $switchOsTab; Tab = $tabPair.Tab }
        $controls[$tabPair.Btn].Add_Click({ param($EventSender); & $EventSender.Tag.Switch $EventSender.Tag.Ctx $EventSender.Tag.Tab })
    }

    $selectComboByTagOrContent = {
        param($Combo, [string]$Value)
        if (-not $Combo -or [string]::IsNullOrWhiteSpace($Value)) { return }
        for ($i = 0; $i -lt $Combo.Items.Count; $i++) {
            $item = $Combo.Items[$i]
            $tagVal = if ($item.Tag) { [string]$item.Tag } else { '' }
            $cntVal = if ($item.Content) { [string]$item.Content } else { [string]$item }
            if ($tagVal -ieq $Value -or $cntVal -ieq $Value) {
                $Combo.SelectedIndex = $i
                return
            }
        }
    }

    $getComboVal = {
        param($Combo, [string]$DefaultVal = 'auto')
        if (-not $Combo -or -not $Combo.SelectedItem) { return $DefaultVal }
        if ($Combo.SelectedItem.Tag) { return [string]$Combo.SelectedItem.Tag }
        if ($Combo.SelectedItem.Content) { return [string]$Combo.SelectedItem.Content }
        return [string]$Combo.SelectedItem
    }

    $setOsOption = {
        param($Sections, $Flat, [string]$Sec, [string]$Key, [string]$Val)
        if (-not $Sections.Contains($Sec)) {
            $Sections[$Sec] = [ordered]@{}
        }
        $Sections[$Sec][$Key] = $Val
        $Flat[("{0}.{1}" -f $Sec, $Key)] = $Val
    }

    $buildOsSettings = {
        param($CtxObj)
        $h = $CtxObj.OsHelpers
        $ctrl = $CtxObj.Controls
        $shortcut = & $h.GetVal $ctrl['cmbOsShortcutKey'] '0x24'
        $amdTier = & $h.GetVal $ctrl['cmbOsAmdTier'] 'Auto'

        $tierArg = if ($CtxObj.ActiveOsVendor -eq 'AMD') { $amdTier } else { '' }
        $prof = Get-OptiScalerVendorProfile `
            -Vendor $CtxObj.ActiveOsVendor `
            -TierOverride $tierArg `
            -ShortcutKey $shortcut `
            -OverlayMenu ([bool]$ctrl['chkOsOverlayMenu'].IsChecked) `
            -ShowFps ([bool]$ctrl['chkOsShowFps'].IsChecked) `
            -DisableSplash ([bool]$ctrl['chkOsDisableSplash'].IsChecked)

        $secs = $prof.Sections
        $flat = $prof.FlatSettings

        & $h.SetOpt $secs $flat 'Upscalers' 'Dx12Upscaler' (& $h.GetVal $ctrl['cmbOsDx12'] 'auto')
        & $h.SetOpt $secs $flat 'Upscalers' 'Dx11Upscaler' (& $h.GetVal $ctrl['cmbOsDx11'] 'auto')
        & $h.SetOpt $secs $flat 'Upscalers' 'VulkanUpscaler' (& $h.GetVal $ctrl['cmbOsVulkan'] 'auto')

        # Upscaling extras (CAS / Sharpness / OutputScaling)
        $casMode = & $h.GetVal $ctrl['cmbOsSharpShader'] 'auto'
        switch ($casMode) {
            'rcas'     { & $h.SetOpt $secs $flat 'CAS' 'Enabled' 'true' }
            'da'       { & $h.SetOpt $secs $flat 'CAS' 'Enabled' 'true'; & $h.SetOpt $secs $flat 'CAS' 'UseDepthAwareSharpen' 'true' }
            'das'      { & $h.SetOpt $secs $flat 'CAS' 'Enabled' 'true'; & $h.SetOpt $secs $flat 'CAS' 'UseDASDepthAwareSharpen' 'true' }
            'motion'   { & $h.SetOpt $secs $flat 'CAS' 'Enabled' 'true'; & $h.SetOpt $secs $flat 'CAS' 'MotionSharpnessEnabled' 'true' }
            'contrast' { & $h.SetOpt $secs $flat 'CAS' 'Enabled' 'true'; & $h.SetOpt $secs $flat 'CAS' 'ContrastEnabled' 'true' }
        }
        $sharpVal = & $h.GetVal $ctrl['cmbOsSharpStrength'] 'auto'
        if ($sharpVal -ne 'auto') { & $h.SetOpt $secs $flat 'Sharpness' 'Sharpness' $sharpVal }
        if ($ctrl['chkOsOverrideSharpness'].IsChecked) { & $h.SetOpt $secs $flat 'Sharpness' 'OverrideSharpness' 'true' }
        if ($ctrl['chkOsCasEnabled'].IsChecked) { & $h.SetOpt $secs $flat 'CAS' 'Enabled' 'true' }
        if ($ctrl['chkOsOutputScaling'].IsChecked) { & $h.SetOpt $secs $flat 'OutputScaling' 'Enabled' 'true' }
        $outMult = & $h.GetVal $ctrl['cmbOsOutputMult'] 'auto'
        $outDown = & $h.GetVal $ctrl['cmbOsDownscaler'] 'auto'
        if ($outMult -ne 'auto') { & $h.SetOpt $secs $flat 'OutputScaling' 'Multiplier' $outMult }
        if ($outDown -ne 'auto') { & $h.SetOpt $secs $flat 'OutputScaling' 'Downscaler' $outDown }

        # Frame Gen
        $fgEn = & $h.GetVal $ctrl['cmbOsFgEnabled'] 'auto'
        $fgIn = & $h.GetVal $ctrl['cmbOsFgInput'] 'auto'
        $fgOut = & $h.GetVal $ctrl['cmbOsFgOutput'] 'auto'
        $fgModel = & $h.GetVal $ctrl['cmbOsFgModel'] 'auto'
        if ($fgEn -ne 'auto') { & $h.SetOpt $secs $flat 'FrameGen' 'Enabled' $fgEn }
        if ($fgIn -ne 'auto') { & $h.SetOpt $secs $flat 'FrameGen' 'FGInput' $fgIn }
        if ($fgOut -ne 'auto') { & $h.SetOpt $secs $flat 'FrameGen' 'FGOutput' $fgOut }
        if ($fgModel -ne 'auto') { & $h.SetOpt $secs $flat 'FSR' 'FGIndex' $fgModel }
        if ($ctrl['chkOsFgAllowAsync'].IsChecked) { & $h.SetOpt $secs $flat 'FSRFG' 'AllowAsync' 'true' }
        if ($ctrl['chkOsFgDrawUi'].IsChecked) { & $h.SetOpt $secs $flat 'FrameGen' 'DrawUIOverFG' 'true' }
        if ($ctrl['chkOsOptiFgHudFix'].IsChecked) { & $h.SetOpt $secs $flat 'OptiFG' 'HUDFix' 'true' }
        if ($ctrl['chkOsOptiFgDisableHudFix'].IsChecked) { & $h.SetOpt $secs $flat 'OptiFG' 'DisableHUDFix' 'true' }

        # Latency, NvApi & V-Sync (OptiScaler.ini + fakenvapi.ini)
        $fpsLim = & $h.GetVal $ctrl['cmbOsFpsLimit'] 'auto'
        $vsOv = & $h.GetVal $ctrl['cmbOsVsyncOverride'] 'auto'
        $vsInt = & $h.GetVal $ctrl['cmbOsVsyncInterval'] 'auto'
        $vsForce = & $h.GetVal $ctrl['cmbOsForceVsync'] 'auto'
        if ($fpsLim -ne 'auto') { & $h.SetOpt $secs $flat 'Framerate' 'FramerateLimit' $fpsLim }
        & $h.SetOpt $secs $flat 'NvApi' 'OverrideNvapiDll' $(if ($ctrl['chkOsUseFakenvapi'].IsChecked) { 'true' } else { 'false' })
        if ($ctrl['chkOsDisableFlipMetering'].IsChecked) { & $h.SetOpt $secs $flat 'NvApi' 'DisableFlipMetering' 'true' }
        if ($ctrl['chkOsNoXellOnNvidia'].IsChecked) { & $h.SetOpt $secs $flat 'NvApi' 'DontUseFakenvapiForXeLLOnNvidia' 'true' }
        if ($vsOv -ne 'auto') { & $h.SetOpt $secs $flat 'V-Sync' 'OverrideVsync' $vsOv }
        if ($vsInt -ne 'auto') { & $h.SetOpt $secs $flat 'V-Sync' 'SyncInterval' $vsInt }
        if ($vsForce -ne 'auto') { & $h.SetOpt $secs $flat 'V-Sync' 'ForceVsync' $vsForce }

        $llMode = & $h.GetVal $ctrl['cmbOsLowLatencyOut'] 'auto'
        $forceRef = & $h.GetVal $ctrl['cmbOsForceReflex'] 'auto'
        $fakeLfxForce = '0'
        $fakeLfxMode = '0'
        switch ($llMode) {
            'lfx0' { $fakeLfxForce = '1'; $fakeLfxMode = '0' }
            'lfx1' { $fakeLfxForce = '1'; $fakeLfxMode = '1' }
            'lfx2' { $fakeLfxForce = '1'; $fakeLfxMode = '2' }
        }
        $fakeForceReflex = if ($forceRef -in @('0', '1', '2')) { $forceRef } else { '0' }
        $fakeNvapi = [ordered]@{
            force_latencyflex = $fakeLfxForce
            latencyflex_mode  = $fakeLfxMode
            force_reflex      = $fakeForceReflex
        }
        $fakeNvapiCustom = ($llMode -ne 'auto' -or $forceRef -ne 'auto')
        $fakeNvapiActive = ([bool]$ctrl['chkOsUseFakenvapi'].IsChecked -or $fakeNvapiCustom)

        # Textures
        $aniso = & $h.GetVal $ctrl['cmbOsAniso'] 'auto'
        $mip = & $h.GetVal $ctrl['cmbOsMipmapBias'] 'auto'
        if ($aniso -ne 'auto') { & $h.SetOpt $secs $flat 'Anisotropy' 'AnisotropyOverride' $aniso }
        if ($mip -ne 'auto') { & $h.SetOpt $secs $flat 'Mipmap' 'MipmapBiasOverride' $mip }
        if ($ctrl['chkOsMipmapFixed'].IsChecked) { & $h.SetOpt $secs $flat 'Mipmap' 'MipmapBiasFixedOverride' 'true' }
        if ($ctrl['chkOsMipmapAll'].IsChecked) { & $h.SetOpt $secs $flat 'Mipmap' 'MipmapBiasOverrideAll' 'true' }

        # Compatibility (Spoofing / Inputs / Plugins)
        $spDxgi = & $h.GetVal $ctrl['cmbOsSpoofDxgi'] 'auto'
        if ($spDxgi -ne 'auto') { & $h.SetOpt $secs $flat 'Spoofing' 'Dxgi' $spDxgi }
        if ($ctrl['chkOsSpoofStreamline'].IsChecked) { & $h.SetOpt $secs $flat 'Spoofing' 'StreamlineSpoofing' 'true' }
        if ($ctrl['chkOsSpoofHags'].IsChecked) { & $h.SetOpt $secs $flat 'Spoofing' 'SpoofHAGS' 'true' }
        if ($ctrl['chkOsSpoofVulkan'].IsChecked) { & $h.SetOpt $secs $flat 'Spoofing' 'Vulkan' 'true' }
        if ($ctrl['chkOsUeIntelAtomics'].IsChecked) { & $h.SetOpt $secs $flat 'Spoofing' 'UEIntelAtomics' 'true' }
        if ($ctrl['chkOsHotSwap'].IsChecked) { & $h.SetOpt $secs $flat 'Inputs' 'EnableHotSwapping' 'true' }
        if ($ctrl['chkOsLoadAsi'].IsChecked) { & $h.SetOpt $secs $flat 'Plugins' 'LoadAsiPlugins' 'true' }
        if ($ctrl['chkOsLoadReshade'].IsChecked) { & $h.SetOpt $secs $flat 'Plugins' 'LoadReshade' 'true' }
        if ($ctrl['chkOsLoadSpecialK'].IsChecked) { & $h.SetOpt $secs $flat 'Plugins' 'LoadSpecialK' 'true' }

        # Menu & Keybinds
        $fgKey = & $h.GetVal $ctrl['cmbOsFgShortcutKey'] 'auto'
        $fpsKey = & $h.GetVal $ctrl['cmbOsFpsShortcutKey'] 'auto'
        $fpsType = & $h.GetVal $ctrl['cmbOsFpsOverlayType'] 'auto'
        $mScale = & $h.GetVal $ctrl['cmbOsMenuScale'] 'auto'
        if ($fgKey -ne 'auto') { & $h.SetOpt $secs $flat 'Menu' 'FGShortcutKey' $fgKey }
        if ($fpsKey -ne 'auto') { & $h.SetOpt $secs $flat 'Menu' 'FpsShortcutKey' $fpsKey }
        if ($fpsType -ne 'auto') { & $h.SetOpt $secs $flat 'Menu' 'FpsOverlayType' $fpsType }
        if ($mScale -ne 'auto') { & $h.SetOpt $secs $flat 'Menu' 'Scale' $mScale }
        if ($ctrl['chkOsFpsHorizontal'].IsChecked) { & $h.SetOpt $secs $flat 'Menu' 'FpsOverlayHorizontal' 'true' }
        if ($ctrl['chkOsExtendedLimits'].IsChecked) { & $h.SetOpt $secs $flat 'Menu' 'ExtendedLimits' 'true' }
        if ($ctrl['chkOsLightTheme'].IsChecked) { & $h.SetOpt $secs $flat 'Menu' 'LightTheme' 'true' }

        if ($ctrl['chkOsDxvkCombo'].IsChecked) {
            $hasDxvkCap = $false
            $gpText = $ctrl['txtGamePath'].Text
            if (-not [string]::IsNullOrWhiteSpace($gpText)) {
                $selIdx = $ctrl['cmbTargetExe'].SelectedIndex
                $tDir = if ($selIdx -ge 0 -and $selIdx -lt $CtxObj.CandidateRows.Count) { $CtxObj.CandidateRows[$selIdx].TargetDir } else { $gpText }
                $dxvkConf = Join-Path -Path $tDir -ChildPath 'dxvk.conf'
                if (Test-Path -LiteralPath $dxvkConf -PathType Leaf) {
                    $dxvkRaw = [System.IO.File]::ReadAllText($dxvkConf)
                    if ($dxvkRaw -match 'dxvk\.maxFrameRate\s*=\s*([1-9]\d*)') {
                        $hasDxvkCap = $true
                    }
                }
            }
            $sanitized = ConvertTo-OptiScalerDxvkConfig -Sections $secs -Vendor $CtxObj.ActiveOsVendor -Tier $tierArg -HasDxvkFpsCap $hasDxvkCap
            $secs = $sanitized.Sections
            $flat = $sanitized.FlatSettings
        }
        else {
            & $h.SetOpt $secs $flat 'Inputs' 'UseFsr2Dx11Inputs' 'auto'
        }

        return [PSCustomObject]@{
            Sections        = $secs
            FlatSettings    = $flat
            FakeNvapi       = $fakeNvapi
            FakeNvapiActive = $fakeNvapiActive
            FakeNvapiCustom = $fakeNvapiCustom
        }
    }

    $syncHzPills = {
        param($CtxObj)
        $h = $CtxObj.OsHelpers
        $c = $CtxObj.Controls
        $hz = & $h.GetVal $c['cmbOsMonitorHz'] '0'
        foreach ($hzVal in @('0', '60', '75', '90', '100', '120', '144', '165')) {
            $btn = $c[('btnOsHz' + $hzVal)]
            if ($btn) {
                $active = ($hzVal -eq $hz)
                $btn.Background = if ($active) { $CtxObj.Brushes.NavActiveBg } else { $CtxObj.Brushes.SubTabIdleBg }
                $btn.Foreground = if ($active) { $CtxObj.Brushes.White } else { $CtxObj.Brushes.LightText }
            }
        }
    }

    $syncKeyPills = {
        param($CtxObj)
        $h = $CtxObj.OsHelpers
        $c = $CtxObj.Controls
        $keyVal = & $h.GetVal $c['cmbOsShortcutKey'] '0x24'
        $map = @{
            'btnOsKeyHome'   = '0x24'
            'btnOsKeyEnd'    = '0x23'
            'btnOsKeyInsert' = '0x2D'
        }
        foreach ($bn in $map.Keys) {
            $btn = $c[$bn]
            if ($btn) {
                $active = ($map[$bn] -ieq $keyVal)
                $btn.Background = if ($active) { $CtxObj.Brushes.NavActiveBg } else { $CtxObj.Brushes.SubTabIdleBg }
                $btn.Foreground = if ($active) { $CtxObj.Brushes.White } else { $CtxObj.Brushes.LightText }
            }
        }
    }

    $refreshOsPreview = {
        param($CtxObj)
        $h = $CtxObj.OsHelpers
        $c = $CtxObj.Controls
        $res = & $h.Build $CtxObj
        $preview = Merge-OptiScalerIniContent -ExistingContent '' -Sections $res.Sections
        if ($res.FakeNvapiActive) {
            $preview += ("`r`n`r`n; === fakenvapi.ini (AMD Anti-Lag 2 / Intel XeLL / LatencyFlex) ===`r`n[fakenvapi]`r`nforce_latencyflex={0}`r`nlatencyflex_mode={1}`r`nforce_reflex={2}" -f `
                $res.FakeNvapi['force_latencyflex'], $res.FakeNvapi['latencyflex_mode'], $res.FakeNvapi['force_reflex'])
        }
        else {
            $preview += "`r`n`r`n; === Low Latency: Native NVIDIA Reflex (OverrideNvapiDll=false, fakenvapi bypassed) ==="
        }
        $c['txtOsPreview'].Text = $preview
        & $h.SyncHzPills $CtxObj
        & $h.SyncKeyPills $CtxObj

        $presetId = & $h.GetVal $c['cmbOsRecommendedPreset'] ''
        $lang = Get-CompatLanguage
        if ($presetId) {
            try {
                $pObj = Get-OptiScalerRecommendedPreset -PresetId $presetId
                $c['txtOsPresetHint'].Text = switch ($lang) {
                    'pt-br' { $pObj.DescriptionPt }
                    'es-es' { $pObj.DescriptionEs }
                    default { $pObj.DescriptionEn }
                }
            }
            catch {
                $c['txtOsPresetHint'].Text = ''
            }
        }

        $hzVal = & $h.GetVal $c['cmbOsMonitorHz'] '0'
        $fpsV = & $h.GetVal $c['cmbOsFpsLimit'] 'auto'
        $hzLabel = if ($hzVal -eq '0') {
            Get-CompatText -Key 'gui_os_hz_unlocked' -Language $lang
        }
        elseif ($fpsV -ne 'auto') {
            "{0} Hz (FPS Cap: {1})" -f $hzVal, $fpsV
        }
        else {
            "{0} Hz" -f $hzVal
        }

        $keyRaw = & $h.GetVal $c['cmbOsShortcutKey'] '0x24'
        $keyLabel = switch -Regex ($keyRaw) {
            '^0x24$' { 'Home (0x24)' }
            '^0x23$' { 'End (0x23)' }
            '^0x2D$' { 'Insert (0x2D)' }
            default  { $keyRaw }
        }

        $fgEnV = if ($res.Sections.Contains('FrameGen') -and $res.Sections['FrameGen'].Contains('Enabled')) { [string]$res.Sections['FrameGen']['Enabled'] } else { & $h.GetVal $c['cmbOsFgEnabled'] 'auto' }
        $fgOutV = if ($res.Sections.Contains('FrameGen') -and $res.Sections['FrameGen'].Contains('FGOutput')) { [string]$res.Sections['FrameGen']['FGOutput'] } else { & $h.GetVal $c['cmbOsFgOutput'] 'auto' }
        $dx12v = if ($res.Sections.Contains('Upscalers') -and $res.Sections['Upscalers'].Contains('Dx12Upscaler')) { [string]$res.Sections['Upscalers']['Dx12Upscaler'] } else { & $h.GetVal $c['cmbOsDx12'] 'auto' }
        $dx11v = if ($res.Sections.Contains('Upscalers') -and $res.Sections['Upscalers'].Contains('Dx11Upscaler')) { [string]$res.Sections['Upscalers']['Dx11Upscaler'] } else { & $h.GetVal $c['cmbOsDx11'] 'auto' }
        $modeLabel = if ($c['chkOsDxvkCombo'].IsChecked) {
            $proxyDll = & $h.GetVal $c['cmbOsProxyDll'] 'winmm.dll'
            "{0} + DX11={1} [DXVK+OptiScaler via {2}]" -f $CtxObj.ActiveOsVendor, $dx11v, $proxyDll
        }
        elseif ($fgEnV -eq 'true') {
            "{0} + DX12={1} + FG={2}" -f $CtxObj.ActiveOsVendor, $dx12v, $fgOutV
        }
        else {
            "{0} + DX12={1} (No FG)" -f $CtxObj.ActiveOsVendor, $dx12v
        }
        $c['txtOsQuickSummary'].Text = Get-CompatText -Key 'gui_os_summary_fmt' -FormatArgs @($modeLabel, $hzLabel, $keyLabel) -Language $lang
    }

    # Populate Recommended GPU Presets
    foreach ($recPreset in (Get-OptiScalerRecommendedPreset)) {
        $pItem = New-Object System.Windows.Controls.ComboBoxItem
        $pItem.Content = $recPreset.Name
        $pItem.Tag = $recPreset.Id
        [void]$controls['cmbOsRecommendedPreset'].Items.Add($pItem)
    }
    if ($controls['cmbOsRecommendedPreset'].Items.Count -gt 0) {
        $controls['cmbOsRecommendedPreset'].SelectedIndex = 0
    }

    $applyOsPreset = {
        param($CtxObj, [switch]$LogChange)
        $h = $CtxObj.OsHelpers
        $ctrl = $CtxObj.Controls
        $presetId = & $h.GetVal $ctrl['cmbOsRecommendedPreset'] ''
        if ([string]::IsNullOrWhiteSpace($presetId)) { return }
        $hz = 0
        [void][int]::TryParse((& $h.GetVal $ctrl['cmbOsMonitorHz'] '0'), [ref]$hz)
        $shortcut = & $h.GetVal $ctrl['cmbOsShortcutKey'] '0x24'

        $preset = Get-OptiScalerRecommendedPreset -PresetId $presetId -MonitorHz $hz -ShortcutKey $shortcut
        $CtxObj.IsUpdatingOsUi = $true
        try {
            $CtxObj.ActiveOsVendor = $preset.Vendor
            $CtxObj.ActiveOsPresetId = $presetId
            if ($preset.Vendor -eq 'AMD') {
                $uiTier = if ($preset.Tier -eq 'RDNA1') { 'GCN' } else { $preset.Tier }
                & $h.SelectItem $ctrl['cmbOsAmdTier'] $uiTier
            }
            $secs = $preset.Sections
            & $h.SelectItem $ctrl['cmbOsDx12'] $secs['Upscalers']['Dx12Upscaler']
            & $h.SelectItem $ctrl['cmbOsDx11'] $secs['Upscalers']['Dx11Upscaler']
            & $h.SelectItem $ctrl['cmbOsVulkan'] $secs['Upscalers']['VulkanUpscaler']

            if ($secs.Contains('FrameGen')) {
                & $h.SelectItem $ctrl['cmbOsFgEnabled'] $(if ($secs['FrameGen'].Contains('Enabled')) { $secs['FrameGen']['Enabled'] } else { 'auto' })
                & $h.SelectItem $ctrl['cmbOsFgInput'] $(if ($secs['FrameGen'].Contains('FGInput')) { $secs['FrameGen']['FGInput'] } else { 'auto' })
                & $h.SelectItem $ctrl['cmbOsFgOutput'] $(if ($secs['FrameGen'].Contains('FGOutput')) { $secs['FrameGen']['FGOutput'] } else { 'auto' })
                $ctrl['chkOsFgDrawUi'].IsChecked = ($secs['FrameGen']['DrawUIOverFG'] -eq 'true')
            }
            else {
                & $h.SelectItem $ctrl['cmbOsFgEnabled'] 'auto'
                & $h.SelectItem $ctrl['cmbOsFgInput'] 'auto'
                & $h.SelectItem $ctrl['cmbOsFgOutput'] 'auto'
                $ctrl['chkOsFgDrawUi'].IsChecked = $false
            }
            $ctrl['chkOsFgAllowAsync'].IsChecked = ($secs.Contains('FSRFG') -and $secs['FSRFG']['AllowAsync'] -eq 'true')
            $ctrl['chkOsOptiFgHudFix'].IsChecked = ($secs.Contains('OptiFG') -and $secs['OptiFG']['HUDFix'] -eq 'true')
            $ctrl['chkOsOptiFgDisableHudFix'].IsChecked = ($secs.Contains('OptiFG') -and $secs['OptiFG']['DisableHUDFix'] -eq 'true')
            & $h.SelectItem $ctrl['cmbOsFgModel'] $(if ($secs.Contains('FSR') -and $secs['FSR'].Contains('FGIndex')) { $secs['FSR']['FGIndex'] } else { 'auto' })

            if ($secs.Contains('Framerate') -and $secs['Framerate'].Contains('FramerateLimit')) {
                & $h.SelectItem $ctrl['cmbOsFpsLimit'] $secs['Framerate']['FramerateLimit']
            }
            else {
                & $h.SelectItem $ctrl['cmbOsFpsLimit'] 'auto'
            }

            if ($secs.Contains('NvApi') -and $secs['NvApi'].Contains('OverrideNvapiDll')) {
                $ctrl['chkOsUseFakenvapi'].IsChecked = ($secs['NvApi']['OverrideNvapiDll'] -eq 'true')
            }
            else {
                $ctrl['chkOsUseFakenvapi'].IsChecked = ($preset.Vendor -in @('AMD', 'Intel'))
            }
            $ctrl['chkOsDisableFlipMetering'].IsChecked = $false
            $ctrl['chkOsNoXellOnNvidia'].IsChecked = $false
            & $h.SelectItem $ctrl['cmbOsLowLatencyOut'] 'auto'
            & $h.SelectItem $ctrl['cmbOsForceReflex'] 'auto'
            & $h.SelectItem $ctrl['cmbOsForceVsync'] 'auto'
            $ctrl['chkOsUeIntelAtomics'].IsChecked = ($secs.Contains('Spoofing') -and $secs['Spoofing']['UEIntelAtomics'] -eq 'true')
            & $h.SelectItem $ctrl['cmbOsSpoofDxgi'] $(if ($secs.Contains('Spoofing') -and $secs['Spoofing'].Contains('Dxgi')) { $secs['Spoofing']['Dxgi'] } else { 'auto' })
            if ($presetId -eq 'dxvk-optiscaler-combo') {
                $ctrl['chkOsDxvkCombo'].IsChecked = $true
                & $h.SelectItem $ctrl['cmbOsProxyDll'] 'winmm.dll'
            }
            else {
                $ctrl['chkOsDxvkCombo'].IsChecked = $false
                & $h.SelectItem $ctrl['cmbOsProxyDll'] 'auto'
            }
        }
        finally {
            $CtxObj.IsUpdatingOsUi = $false
        }
        & $h.Refresh $CtxObj
        if ($LogChange) {
            & $CtxObj.WriteLog $CtxObj ("[OPTISCALER] Applied preset '{0}' ({1})." -f $preset.Name, $preset.MonitorTarget.Summary) $false
        }
    }

    $selectOsGameFolder = {
        param($CtxObj)
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Select Game Root Folder (where OptiScaler.ini will be saved)'
        if (-not [string]::IsNullOrWhiteSpace($CtxObj.Controls['txtGamePath'].Text) -and (Test-Path -LiteralPath $CtxObj.Controls['txtGamePath'].Text)) {
            $dlg.SelectedPath = $CtxObj.Controls['txtGamePath'].Text
        }
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($CtxObj.Window)).Handle
        $owner = New-Object DXVKManager.Native.Win32WindowOwner($hwnd)
        if ($dlg.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) {
            $CtxObj.Controls['txtGamePath'].Text = $dlg.SelectedPath
            return $true
        }
        return $false
    }

    $controls['txtGamePath'].Tag = $ctx
    $controls['txtGamePath'].Add_TextChanged({
        param($EventSender)
        $c = $EventSender.Tag
        if (-not $c) { return }
        if ([string]::IsNullOrWhiteSpace($EventSender.Text)) {
            $c.Controls['txtOsGameFolderDisplay'].Text = Get-CompatText -Key 'gui_os_game_none'
        }
        else {
            $c.Controls['txtOsGameFolderDisplay'].Text = $EventSender.Text
        }
    })
    if (-not [string]::IsNullOrWhiteSpace($controls['txtGamePath'].Text)) {
        $controls['txtOsGameFolderDisplay'].Text = $controls['txtGamePath'].Text
    }

    $controls['btnOsBrowseGame'].Tag = $ctx
    $controls['btnOsBrowseGame'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        if (& $c.OsHelpers.SelectFolder $c) {
            & $c.RunScan $c
        }
    })

    $controls['btnOsToggleAdvanced'].Tag = $ctx
    $controls['btnOsToggleAdvanced'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        $wrap = $c.Controls['pnlOsAdvancedWrap']
        if ($wrap.Visibility -eq [System.Windows.Visibility]::Visible) {
            $wrap.Visibility = [System.Windows.Visibility]::Collapsed
            $EventSender.Content = Get-CompatText -Key 'gui_os_adv_show'
        }
        else {
            $wrap.Visibility = [System.Windows.Visibility]::Visible
            $EventSender.Content = Get-CompatText -Key 'gui_os_adv_hide'
        }
    })

    foreach ($hzVal in @('0', '60', '75', '90', '100', '120', '144', '165')) {
        $controls[('btnOsHz' + $hzVal)].Tag = @{ Ctx = $ctx; Hz = $hzVal }
        $controls[('btnOsHz' + $hzVal)].Add_Click({
            param($EventSender)
            $c = $EventSender.Tag.Ctx
            & $c.OsHelpers.SelectItem $c.Controls['cmbOsMonitorHz'] $EventSender.Tag.Hz
        })
    }

    foreach ($kp in @(
        @{ Btn = 'btnOsKeyHome';   Val = '0x24' },
        @{ Btn = 'btnOsKeyEnd';    Val = '0x23' },
        @{ Btn = 'btnOsKeyInsert'; Val = '0x2D' }
    )) {
        $controls[$kp.Btn].Tag = @{ Ctx = $ctx; Key = $kp.Val }
        $controls[$kp.Btn].Add_Click({
            param($EventSender)
            $c = $EventSender.Tag.Ctx
            & $c.OsHelpers.SelectItem $c.Controls['cmbOsShortcutKey'] $EventSender.Tag.Key
        })
    }

    $controls['cmbOsRecommendedPreset'].Tag = @{ Ctx = $ctx; Apply = $applyOsPreset }
    $controls['cmbOsRecommendedPreset'].Add_SelectionChanged({
        param($EventSender)
        if (-not $EventSender.Tag.Ctx.IsUpdatingOsUi) {
            & $EventSender.Tag.Apply $EventSender.Tag.Ctx
        }
    })

    $controls['chkOsDxvkCombo'].Tag = $ctx
    $controls['chkOsDxvkCombo'].Add_Checked({
        param($EventSender)
        $c = $EventSender.Tag
        if ($c.IsUpdatingOsUi) { return }
        $c.IsUpdatingOsUi = $true
        try { & $c.OsHelpers.SelectItem $c.Controls['cmbOsProxyDll'] 'winmm.dll' } finally { $c.IsUpdatingOsUi = $false }
        & $c.OsHelpers.Refresh $c
    })
    $controls['chkOsDxvkCombo'].Add_Unchecked({
        param($EventSender)
        $c = $EventSender.Tag
        if ($c.IsUpdatingOsUi) { return }
        $c.IsUpdatingOsUi = $true
        try { & $c.OsHelpers.SelectItem $c.Controls['cmbOsProxyDll'] 'auto' } finally { $c.IsUpdatingOsUi = $false }
        & $c.OsHelpers.Refresh $c
    })
    $controls['cmbOsProxyDll'].Tag = $ctx
    $controls['cmbOsProxyDll'].Add_SelectionChanged({
        param($EventSender)
        $c = $EventSender.Tag
        if (-not $c.IsUpdatingOsUi) { & $c.OsHelpers.Refresh $c }
    })

    $controls['cmbOsMonitorHz'].Tag = @{ Ctx = $ctx; GetVal = $getComboVal; SelectItem = $selectComboByTagOrContent; Refresh = $refreshOsPreview }
    $controls['cmbOsMonitorHz'].Add_SelectionChanged({
        param($EventSender)
        $t = $EventSender.Tag
        $c = $t.Ctx
        if ($c.IsUpdatingOsUi) { return }
        $hz = 0
        [void][int]::TryParse((& $t.GetVal $c.Controls['cmbOsMonitorHz'] '0'), [ref]$hz)
        $fgOn = ((& $t.GetVal $c.Controls['cmbOsFgEnabled'] 'auto') -eq 'true')
        $monTarget = Resolve-OptiScalerMonitorTarget -MonitorHz $hz -FrameGenEnabled $fgOn
        $c.IsUpdatingOsUi = $true
        try {
            & $t.SelectItem $c.Controls['cmbOsFpsLimit'] $monTarget.FramerateLimit
        }
        finally {
            $c.IsUpdatingOsUi = $false
        }
        & $t.Refresh $c
    })

    $loadOsVendorProfile = {
        param($CtxObj, [string]$Vendor, [string]$GpuName = '', [string]$Generation = '', [string]$AmdTierOverride = '')
        $h = $CtxObj.OsHelpers
        $ctrl = $CtxObj.Controls
        $CtxObj.IsUpdatingOsUi = $true
        try {
            $CtxObj.ActiveOsVendor = $Vendor
            $CtxObj.ActiveOsPresetId = ''
            $shortcut = & $h.GetVal $ctrl['cmbOsShortcutKey'] '0x24'

            $prof = Get-OptiScalerVendorProfile `
                -Vendor $Vendor `
                -GpuName $GpuName `
                -Generation $Generation `
                -TierOverride $AmdTierOverride `
                -ShortcutKey $shortcut `
                -OverlayMenu ([bool]$ctrl['chkOsOverlayMenu'].IsChecked) `
                -ShowFps ([bool]$ctrl['chkOsShowFps'].IsChecked) `
                -DisableSplash ([bool]$ctrl['chkOsDisableSplash'].IsChecked)

            if ($Vendor -eq 'AMD') {
                $uiTier = if ($prof.Tier -eq 'RDNA1') { 'GCN' } else { $prof.Tier }
                & $h.SelectItem $ctrl['cmbOsAmdTier'] $uiTier
            }
            & $h.SelectItem $ctrl['cmbOsDx12'] $prof.Sections['Upscalers']['Dx12Upscaler']
            & $h.SelectItem $ctrl['cmbOsDx11'] $prof.Sections['Upscalers']['Dx11Upscaler']
            & $h.SelectItem $ctrl['cmbOsVulkan'] $prof.Sections['Upscalers']['VulkanUpscaler']
            & $h.SelectItem $ctrl['cmbOsFgModel'] $(if ($prof.Sections.Contains('FSR') -and $prof.Sections['FSR'].Contains('FGIndex')) { $prof.Sections['FSR']['FGIndex'] } else { 'auto' })

            $ctrl['chkOsUseFakenvapi'].IsChecked = ($Vendor -in @('AMD', 'Intel'))
            $ctrl['chkOsDisableFlipMetering'].IsChecked = $false
            $ctrl['chkOsNoXellOnNvidia'].IsChecked = $false
            & $h.SelectItem $ctrl['cmbOsLowLatencyOut'] 'auto'
            & $h.SelectItem $ctrl['cmbOsForceReflex'] 'auto'
            & $h.SelectItem $ctrl['cmbOsForceVsync'] 'auto'
            $ctrl['chkOsUeIntelAtomics'].IsChecked = ($Vendor -eq 'Intel')
            & $h.SelectItem $ctrl['cmbOsSpoofDxgi'] $(if ($Vendor -eq 'NVIDIA') { 'false' } else { 'auto' })
            $ctrl['chkOsDxvkCombo'].IsChecked = $false
            & $h.SelectItem $ctrl['cmbOsProxyDll'] 'auto'
        }
        finally {
            $CtxObj.IsUpdatingOsUi = $false
        }
        & $h.Refresh $CtxObj
        & $CtxObj.WriteLog $CtxObj ("[OPTISCALER] Loaded {0} profile ({1})." -f $Vendor, $prof.Label) $false
    }

    $ctx | Add-Member -NotePropertyName 'OsHelpers' -NotePropertyValue @{
        GetVal       = $getComboVal
        SelectItem   = $selectComboByTagOrContent
        SetOpt       = $setOsOption
        Build        = $buildOsSettings
        Refresh      = $refreshOsPreview
        SyncHzPills  = $syncHzPills
        SyncKeyPills = $syncKeyPills
        SelectFolder = $selectOsGameFolder
        ApplyPreset  = $applyOsPreset
    } -Force

    & $refreshOsPreview $ctx

    $osBtnTag = @{ Ctx = $ctx; Load = $loadOsVendorProfile }
    $controls['btnOsLoadIntel'].Tag = $osBtnTag
    $controls['btnOsLoadIntel'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag.Ctx
        $a = if ($c.LastCapability -and $c.LastCapability.ActiveAdapter -and $c.LastCapability.ActiveAdapter.Vendor -eq 'Intel') { $c.LastCapability.ActiveAdapter } else { $null }
        & $EventSender.Tag.Load $c 'Intel' $(if ($a) { $a.Name } else { '' }) $(if ($a) { $a.Generation } else { '' }) ''
    })
    $controls['btnOsLoadAmd'].Tag = $osBtnTag
    $controls['btnOsLoadAmd'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag.Ctx
        $a = if ($c.LastCapability -and $c.LastCapability.ActiveAdapter -and $c.LastCapability.ActiveAdapter.Vendor -eq 'AMD') { $c.LastCapability.ActiveAdapter } else { $null }
        & $EventSender.Tag.Load $c 'AMD' $(if ($a) { $a.Name } else { '' }) $(if ($a) { $a.Generation } else { '' }) ''
    })
    $controls['btnOsLoadNvidia'].Tag = $osBtnTag
    $controls['btnOsLoadNvidia'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag.Ctx
        $a = if ($c.LastCapability -and $c.LastCapability.ActiveAdapter -and $c.LastCapability.ActiveAdapter.Vendor -eq 'NVIDIA') { $c.LastCapability.ActiveAdapter } else { $null }
        & $EventSender.Tag.Load $c 'NVIDIA' $(if ($a) { $a.Name } else { '' }) $(if ($a) { $a.Generation } else { '' }) ''
    })

    $controls['btnOsAutoDetect'].Tag = $ctx
    $controls['btnOsAutoDetect'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        $cap = if ($c.LastCapability) { $c.LastCapability } else { Get-CompatCapability }
        $adapter = if ($cap -and $cap.ActiveAdapter) { $cap.ActiveAdapter } else { $null }
        $vendor = if ($adapter -and $adapter.Vendor -in @('Intel', 'AMD', 'NVIDIA')) { $adapter.Vendor } else { 'AMD' }
        $gpuName = if ($adapter) { [string]$adapter.Name } else { '' }
        $gen = if ($adapter) { [string]$adapter.Generation } else { '' }
        $recId = Resolve-OptiScalerRecommendedPresetForGpu -Vendor $vendor -GpuName $gpuName -Generation $gen
        & $c.OsHelpers.SelectItem $c.Controls['cmbOsRecommendedPreset'] $recId
        & $c.WriteLog $c ("[OPTISCALER] Auto-detected {0} ({1}) -> selected preset '{2}'." -f $vendor, $gpuName, $recId) $false
    })

    $controls['cmbOsAmdTier'].Tag = $osBtnTag
    $controls['cmbOsAmdTier'].Add_SelectionChanged({
        param($EventSender)
        $c = $EventSender.Tag.Ctx
        if ($c.IsUpdatingOsUi -or $c.ActiveOsVendor -ne 'AMD') { return }
        $tierTag = if ($EventSender.SelectedItem -and $EventSender.SelectedItem.Tag) { [string]$EventSender.SelectedItem.Tag } else { 'Auto' }
        & $EventSender.Tag.Load $c 'AMD' '' '' $tierTag
    })

    foreach ($osCtrlName in @(
        'cmbOsDx12', 'cmbOsDx11', 'cmbOsVulkan',
        'cmbOsSharpShader', 'cmbOsSharpStrength', 'cmbOsOutputMult', 'cmbOsDownscaler',
        'cmbOsFgEnabled', 'cmbOsFgInput', 'cmbOsFgOutput', 'cmbOsFgModel',
        'cmbOsFpsLimit', 'cmbOsLowLatencyOut', 'cmbOsForceReflex',
        'cmbOsVsyncOverride', 'cmbOsVsyncInterval', 'cmbOsForceVsync',
        'cmbOsAniso', 'cmbOsMipmapBias', 'cmbOsSpoofDxgi',
        'cmbOsShortcutKey', 'cmbOsFgShortcutKey', 'cmbOsFpsShortcutKey', 'cmbOsFpsOverlayType', 'cmbOsMenuScale'
    )) {
        $controls[$osCtrlName].Tag = @{ Ctx = $ctx; Refresh = $refreshOsPreview }
        $controls[$osCtrlName].Add_SelectionChanged({
            param($EventSender)
            if (-not $EventSender.Tag.Ctx.IsUpdatingOsUi) {
                & $EventSender.Tag.Refresh $EventSender.Tag.Ctx
            }
        })
    }
    foreach ($osChkName in @(
        'chkOsOverrideSharpness', 'chkOsCasEnabled', 'chkOsOutputScaling',
        'chkOsFgAllowAsync', 'chkOsFgDrawUi', 'chkOsOptiFgHudFix', 'chkOsOptiFgDisableHudFix',
        'chkOsUseFakenvapi', 'chkOsDisableFlipMetering', 'chkOsNoXellOnNvidia',
        'chkOsMipmapFixed', 'chkOsMipmapAll',
        'chkOsSpoofStreamline', 'chkOsSpoofHags', 'chkOsSpoofVulkan', 'chkOsUeIntelAtomics',
        'chkOsHotSwap', 'chkOsLoadAsi', 'chkOsLoadReshade', 'chkOsLoadSpecialK',
        'chkOsOverlayMenu', 'chkOsShowFps', 'chkOsDisableSplash',
        'chkOsFpsHorizontal', 'chkOsExtendedLimits', 'chkOsLightTheme'
    )) {
        $controls[$osChkName].Tag = @{ Ctx = $ctx; Refresh = $refreshOsPreview }
        $controls[$osChkName].Add_Checked({
            param($EventSender)
            if (-not $EventSender.Tag.Ctx.IsUpdatingOsUi) { & $EventSender.Tag.Refresh $EventSender.Tag.Ctx }
        })
        $controls[$osChkName].Add_Unchecked({
            param($EventSender)
            if (-not $EventSender.Tag.Ctx.IsUpdatingOsUi) { & $EventSender.Tag.Refresh $EventSender.Tag.Ctx }
        })
    }

    $loadOsConfigHandler = {
        param($EventSender)
        $t = $EventSender.Tag
        $c = $t.Ctx
        $gp = $c.Controls['txtGamePath'].Text
        if ([string]::IsNullOrWhiteSpace($gp)) {
            if (-not (& $c.OsHelpers.SelectFolder $c)) { return }
            $gp = $c.Controls['txtGamePath'].Text
        }
        $selIdx = $c.Controls['cmbTargetExe'].SelectedIndex
        $dir = if ($selIdx -ge 0 -and $selIdx -lt $c.CandidateRows.Count) { $c.CandidateRows[$selIdx].TargetDir } else { $gp }
        $iniPath = Join-Path -Path $dir -ChildPath 'OptiScaler.ini'
        if (-not (Test-Path -LiteralPath $iniPath -PathType Leaf)) {
            & $c.WriteLog $c ("[!] OptiScaler.ini not found at '{0}'." -f $iniPath) $true
            return
        }
        try {
            $parsed = ConvertFrom-OptiScalerIni -Path $iniPath
            $ctrl = $c.Controls
            $c.IsUpdatingOsUi = $true
            try {
                & $t.SelectItem $ctrl['cmbOsAmdTier'] 'Auto'
                foreach ($rstCmb in @(
                    'cmbOsDx12', 'cmbOsDx11', 'cmbOsVulkan',
                    'cmbOsSharpShader', 'cmbOsSharpStrength', 'cmbOsOutputMult', 'cmbOsDownscaler',
                    'cmbOsFgEnabled', 'cmbOsFgInput', 'cmbOsFgOutput', 'cmbOsFgModel',
                    'cmbOsFpsLimit', 'cmbOsLowLatencyOut', 'cmbOsForceReflex',
                    'cmbOsVsyncOverride', 'cmbOsVsyncInterval', 'cmbOsForceVsync',
                    'cmbOsAniso', 'cmbOsMipmapBias', 'cmbOsSpoofDxgi',
                    'cmbOsFgShortcutKey', 'cmbOsFpsShortcutKey', 'cmbOsFpsOverlayType', 'cmbOsMenuScale'
                )) {
                    & $t.SelectItem $ctrl[$rstCmb] 'auto'
                }
                & $t.SelectItem $ctrl['cmbOsShortcutKey'] '0x24'
                foreach ($rstChk in @(
                    'chkOsOverrideSharpness', 'chkOsCasEnabled', 'chkOsOutputScaling',
                    'chkOsFgAllowAsync', 'chkOsFgDrawUi', 'chkOsOptiFgHudFix', 'chkOsOptiFgDisableHudFix',
                    'chkOsDisableFlipMetering', 'chkOsNoXellOnNvidia',
                    'chkOsMipmapFixed', 'chkOsMipmapAll',
                    'chkOsSpoofStreamline', 'chkOsSpoofHags', 'chkOsSpoofVulkan', 'chkOsUeIntelAtomics',
                    'chkOsHotSwap', 'chkOsLoadAsi', 'chkOsLoadReshade', 'chkOsLoadSpecialK',
                    'chkOsShowFps', 'chkOsDisableSplash', 'chkOsFpsHorizontal', 'chkOsExtendedLimits', 'chkOsLightTheme'
                )) {
                    $ctrl[$rstChk].IsChecked = $false
                }
                $ctrl['chkOsOverlayMenu'].IsChecked = $true
                $ctrl['chkOsUseFakenvapi'].IsChecked = $true

                if ($parsed.Contains('Upscalers')) {
                    if ($parsed['Upscalers'].Contains('Dx12Upscaler')) { & $t.SelectItem $ctrl['cmbOsDx12'] $parsed['Upscalers']['Dx12Upscaler'] }
                    if ($parsed['Upscalers'].Contains('Dx11Upscaler')) { & $t.SelectItem $ctrl['cmbOsDx11'] $parsed['Upscalers']['Dx11Upscaler'] }
                    if ($parsed['Upscalers'].Contains('VulkanUpscaler')) { & $t.SelectItem $ctrl['cmbOsVulkan'] $parsed['Upscalers']['VulkanUpscaler'] }
                }
                if ($parsed.Contains('Sharpness')) {
                    if ($parsed['Sharpness'].Contains('Sharpness')) { & $t.SelectItem $ctrl['cmbOsSharpStrength'] $parsed['Sharpness']['Sharpness'] }
                    if ($parsed['Sharpness'].Contains('OverrideSharpness')) { $ctrl['chkOsOverrideSharpness'].IsChecked = ($parsed['Sharpness']['OverrideSharpness'] -eq 'true') }
                }
                if ($parsed.Contains('CAS')) {
                    $cas = $parsed['CAS']
                    $ctrl['chkOsCasEnabled'].IsChecked = ($cas.Contains('Enabled') -and $cas['Enabled'] -eq 'true')
                    $casModeTag = if ($cas.Contains('UseDASDepthAwareSharpen') -and $cas['UseDASDepthAwareSharpen'] -eq 'true') { 'das' }
                    elseif ($cas.Contains('UseDepthAwareSharpen') -and $cas['UseDepthAwareSharpen'] -eq 'true') { 'da' }
                    elseif ($cas.Contains('MotionSharpnessEnabled') -and $cas['MotionSharpnessEnabled'] -eq 'true') { 'motion' }
                    elseif ($cas.Contains('ContrastEnabled') -and $cas['ContrastEnabled'] -eq 'true') { 'contrast' }
                    elseif ($cas.Contains('Enabled') -and $cas['Enabled'] -eq 'true') { 'rcas' }
                    else { 'auto' }
                    & $t.SelectItem $ctrl['cmbOsSharpShader'] $casModeTag
                }
                else {
                    $ctrl['chkOsCasEnabled'].IsChecked = $false
                    & $t.SelectItem $ctrl['cmbOsSharpShader'] 'auto'
                }
                if ($parsed.Contains('OutputScaling')) {
                    if ($parsed['OutputScaling'].Contains('Enabled')) { $ctrl['chkOsOutputScaling'].IsChecked = ($parsed['OutputScaling']['Enabled'] -eq 'true') }
                    if ($parsed['OutputScaling'].Contains('Multiplier')) { & $t.SelectItem $ctrl['cmbOsOutputMult'] $parsed['OutputScaling']['Multiplier'] }
                    if ($parsed['OutputScaling'].Contains('Downscaler')) { & $t.SelectItem $ctrl['cmbOsDownscaler'] $parsed['OutputScaling']['Downscaler'] }
                }
                if ($parsed.Contains('FSR') -and $parsed['FSR'].Contains('FGIndex')) {
                    & $t.SelectItem $ctrl['cmbOsFgModel'] $parsed['FSR']['FGIndex']
                }
                else {
                    & $t.SelectItem $ctrl['cmbOsFgModel'] 'auto'
                }
                if ($parsed.Contains('FrameGen')) {
                    if ($parsed['FrameGen'].Contains('Enabled')) { & $t.SelectItem $ctrl['cmbOsFgEnabled'] $parsed['FrameGen']['Enabled'] }
                    if ($parsed['FrameGen'].Contains('FGInput')) { & $t.SelectItem $ctrl['cmbOsFgInput'] $parsed['FrameGen']['FGInput'] }
                    if ($parsed['FrameGen'].Contains('FGOutput')) { & $t.SelectItem $ctrl['cmbOsFgOutput'] $parsed['FrameGen']['FGOutput'] }
                    if ($parsed['FrameGen'].Contains('DrawUIOverFG')) { $ctrl['chkOsFgDrawUi'].IsChecked = ($parsed['FrameGen']['DrawUIOverFG'] -eq 'true') }
                }
                if ($parsed.Contains('FSRFG') -and $parsed['FSRFG'].Contains('AllowAsync')) {
                    $ctrl['chkOsFgAllowAsync'].IsChecked = ($parsed['FSRFG']['AllowAsync'] -eq 'true')
                }
                if ($parsed.Contains('OptiFG')) {
                    if ($parsed['OptiFG'].Contains('HUDFix')) { $ctrl['chkOsOptiFgHudFix'].IsChecked = ($parsed['OptiFG']['HUDFix'] -eq 'true') }
                    if ($parsed['OptiFG'].Contains('DisableHUDFix')) { $ctrl['chkOsOptiFgDisableHudFix'].IsChecked = ($parsed['OptiFG']['DisableHUDFix'] -eq 'true') }
                }
                if ($parsed.Contains('Framerate') -and $parsed['Framerate'].Contains('FramerateLimit')) {
                    & $t.SelectItem $ctrl['cmbOsFpsLimit'] $parsed['Framerate']['FramerateLimit']
                }
                if ($parsed.Contains('NvApi')) {
                    if ($parsed['NvApi'].Contains('OverrideNvapiDll')) { $ctrl['chkOsUseFakenvapi'].IsChecked = ($parsed['NvApi']['OverrideNvapiDll'] -ne 'false') }
                    $ctrl['chkOsDisableFlipMetering'].IsChecked = ($parsed['NvApi'].Contains('DisableFlipMetering') -and $parsed['NvApi']['DisableFlipMetering'] -eq 'true')
                    $ctrl['chkOsNoXellOnNvidia'].IsChecked = ($parsed['NvApi'].Contains('DontUseFakenvapiForXeLLOnNvidia') -and $parsed['NvApi']['DontUseFakenvapiForXeLLOnNvidia'] -eq 'true')
                }
                else {
                    $ctrl['chkOsDisableFlipMetering'].IsChecked = $false
                    $ctrl['chkOsNoXellOnNvidia'].IsChecked = $false
                }
                & $t.SelectItem $ctrl['cmbOsLowLatencyOut'] 'auto'
                & $t.SelectItem $ctrl['cmbOsForceReflex'] 'auto'
                $fakeIniPath = Join-Path -Path $dir -ChildPath 'fakenvapi.ini'
                if (Test-Path -LiteralPath $fakeIniPath -PathType Leaf) {
                    $fakeParsed = ConvertFrom-OptiScalerIni -Path $fakeIniPath
                    if ($fakeParsed.Contains('fakenvapi')) {
                        $fn = $fakeParsed['fakenvapi']
                        $lfxForce = if ($fn.Contains('force_latencyflex')) { [string]$fn['force_latencyflex'] } else { '0' }
                        $lfxMode = if ($fn.Contains('latencyflex_mode')) { [string]$fn['latencyflex_mode'] } else { '0' }
                        $llTag = if ($lfxForce -eq '1') {
                            switch ($lfxMode) {
                                '1' { 'lfx1' }
                                '2' { 'lfx2' }
                                default { 'lfx0' }
                            }
                        }
                        else { 'auto' }
                        & $t.SelectItem $ctrl['cmbOsLowLatencyOut'] $llTag
                        if ($fn.Contains('force_reflex') -and $fn['force_reflex'] -in @('0', '1', '2')) {
                            & $t.SelectItem $ctrl['cmbOsForceReflex'] ([string]$fn['force_reflex'])
                        }
                    }
                }
                if ($parsed.Contains('V-Sync')) {
                    if ($parsed['V-Sync'].Contains('OverrideVsync')) { & $t.SelectItem $ctrl['cmbOsVsyncOverride'] $parsed['V-Sync']['OverrideVsync'] }
                    if ($parsed['V-Sync'].Contains('SyncInterval')) { & $t.SelectItem $ctrl['cmbOsVsyncInterval'] $parsed['V-Sync']['SyncInterval'] }
                    if ($parsed['V-Sync'].Contains('ForceVsync')) { & $t.SelectItem $ctrl['cmbOsForceVsync'] $parsed['V-Sync']['ForceVsync'] }
                }
                else {
                    & $t.SelectItem $ctrl['cmbOsForceVsync'] 'auto'
                }
                if ($parsed.Contains('Anisotropy') -and $parsed['Anisotropy'].Contains('AnisotropyOverride')) {
                    & $t.SelectItem $ctrl['cmbOsAniso'] $parsed['Anisotropy']['AnisotropyOverride']
                }
                if ($parsed.Contains('Mipmap')) {
                    if ($parsed['Mipmap'].Contains('MipmapBiasOverride')) { & $t.SelectItem $ctrl['cmbOsMipmapBias'] $parsed['Mipmap']['MipmapBiasOverride'] }
                    if ($parsed['Mipmap'].Contains('MipmapBiasFixedOverride')) { $ctrl['chkOsMipmapFixed'].IsChecked = ($parsed['Mipmap']['MipmapBiasFixedOverride'] -eq 'true') }
                    if ($parsed['Mipmap'].Contains('MipmapBiasOverrideAll')) { $ctrl['chkOsMipmapAll'].IsChecked = ($parsed['Mipmap']['MipmapBiasOverrideAll'] -eq 'true') }
                }
                if ($parsed.Contains('Spoofing')) {
                    if ($parsed['Spoofing'].Contains('Dxgi')) { & $t.SelectItem $ctrl['cmbOsSpoofDxgi'] $parsed['Spoofing']['Dxgi'] }
                    if ($parsed['Spoofing'].Contains('StreamlineSpoofing')) { $ctrl['chkOsSpoofStreamline'].IsChecked = ($parsed['Spoofing']['StreamlineSpoofing'] -eq 'true') }
                    if ($parsed['Spoofing'].Contains('SpoofHAGS')) { $ctrl['chkOsSpoofHags'].IsChecked = ($parsed['Spoofing']['SpoofHAGS'] -eq 'true') }
                    if ($parsed['Spoofing'].Contains('Vulkan')) { $ctrl['chkOsSpoofVulkan'].IsChecked = ($parsed['Spoofing']['Vulkan'] -eq 'true') }
                    if ($parsed['Spoofing'].Contains('UEIntelAtomics')) { $ctrl['chkOsUeIntelAtomics'].IsChecked = ($parsed['Spoofing']['UEIntelAtomics'] -eq 'true') }
                }
                if ($parsed.Contains('Inputs') -and $parsed['Inputs'].Contains('EnableHotSwapping')) {
                    $ctrl['chkOsHotSwap'].IsChecked = ($parsed['Inputs']['EnableHotSwapping'] -eq 'true')
                }
                if ($parsed.Contains('Plugins')) {
                    if ($parsed['Plugins'].Contains('LoadAsiPlugins')) { $ctrl['chkOsLoadAsi'].IsChecked = ($parsed['Plugins']['LoadAsiPlugins'] -eq 'true') }
                    if ($parsed['Plugins'].Contains('LoadReshade')) { $ctrl['chkOsLoadReshade'].IsChecked = ($parsed['Plugins']['LoadReshade'] -eq 'true') }
                    if ($parsed['Plugins'].Contains('LoadSpecialK')) { $ctrl['chkOsLoadSpecialK'].IsChecked = ($parsed['Plugins']['LoadSpecialK'] -eq 'true') }
                }
                if ($parsed.Contains('Menu')) {
                    if ($parsed['Menu'].Contains('ShortcutKey')) { & $t.SelectItem $ctrl['cmbOsShortcutKey'] $parsed['Menu']['ShortcutKey'] }
                    if ($parsed['Menu'].Contains('FGShortcutKey')) { & $t.SelectItem $ctrl['cmbOsFgShortcutKey'] $parsed['Menu']['FGShortcutKey'] }
                    if ($parsed['Menu'].Contains('FpsShortcutKey')) { & $t.SelectItem $ctrl['cmbOsFpsShortcutKey'] $parsed['Menu']['FpsShortcutKey'] }
                    if ($parsed['Menu'].Contains('FpsOverlayType')) { & $t.SelectItem $ctrl['cmbOsFpsOverlayType'] $parsed['Menu']['FpsOverlayType'] }
                    if ($parsed['Menu'].Contains('Scale')) { & $t.SelectItem $ctrl['cmbOsMenuScale'] $parsed['Menu']['Scale'] }
                    if ($parsed['Menu'].Contains('OverlayMenu')) { $ctrl['chkOsOverlayMenu'].IsChecked = ($parsed['Menu']['OverlayMenu'] -ne 'false') }
                    if ($parsed['Menu'].Contains('ShowFps')) { $ctrl['chkOsShowFps'].IsChecked = ($parsed['Menu']['ShowFps'] -eq 'true') }
                    if ($parsed['Menu'].Contains('DisableSplash')) { $ctrl['chkOsDisableSplash'].IsChecked = ($parsed['Menu']['DisableSplash'] -eq 'true') }
                    if ($parsed['Menu'].Contains('FpsOverlayHorizontal')) { $ctrl['chkOsFpsHorizontal'].IsChecked = ($parsed['Menu']['FpsOverlayHorizontal'] -eq 'true') }
                    $ctrl['chkOsExtendedLimits'].IsChecked = ($parsed['Menu'].Contains('ExtendedLimits') -and $parsed['Menu']['ExtendedLimits'] -eq 'true')
                    if ($parsed['Menu'].Contains('LightTheme')) { $ctrl['chkOsLightTheme'].IsChecked = ($parsed['Menu']['LightTheme'] -eq 'true') }
                }
            }
            finally {
                $c.IsUpdatingOsUi = $false
            }
            & $t.Refresh $c
            & $c.WriteLog $c ("[OK] Loaded existing OptiScaler.ini from '{0}'." -f $iniPath) $false
        }
        catch {
            & $c.WriteLog $c ("[ERROR] Failed to parse OptiScaler.ini: {0}" -f $_.Exception.Message) $true
        }
    }
    $controls['btnOsLoadExisting'].Tag = @{ Ctx = $ctx; SelectItem = $selectComboByTagOrContent; Refresh = $refreshOsPreview }
    $controls['btnOsLoadExisting'].Add_Click($loadOsConfigHandler)
    $controls['btnOsQuickLoad'].Tag = @{ Ctx = $ctx; SelectItem = $selectComboByTagOrContent; Refresh = $refreshOsPreview }
    $controls['btnOsQuickLoad'].Add_Click($loadOsConfigHandler)

    $saveOsConfigHandler = {
        param($EventSender)
        $t = $EventSender.Tag
        $c = $t.Ctx
        $gp = $c.Controls['txtGamePath'].Text
        if ([string]::IsNullOrWhiteSpace($gp)) {
            if (-not (& $c.OsHelpers.SelectFolder $c)) { return }
            $gp = $c.Controls['txtGamePath'].Text
        }
        try {
            $res = & $t.Build $c
            $selIdx = $c.Controls['cmbTargetExe'].SelectedIndex
            $targetDir = if ($selIdx -ge 0 -and $selIdx -lt $c.CandidateRows.Count) { $c.CandidateRows[$selIdx].TargetDir } else { $null }
            $cfgRes = if ($targetDir) {
                New-CompatConfig -GamePath $gp -Component optiscaler -Settings $res.FlatSettings -TargetDir $targetDir -Confirm:$false
            }
            else {
                New-CompatConfig -GamePath $gp -Component optiscaler -Settings $res.FlatSettings -Confirm:$false
            }
            $destDir = Split-Path -Path $cfgRes.ConfigPath -Parent
            $fakeIniPath = Join-Path -Path $destDir -ChildPath 'fakenvapi.ini'
            $fakeIniExists = Test-Path -LiteralPath $fakeIniPath -PathType Leaf
            if ($res.FakeNvapiActive -or $fakeIniExists) {
                $fnRes = Set-FakeNvapiConfig -GamePath $gp -TargetDir $destDir -Settings $res.FakeNvapi -Confirm:$false
                $c.Controls['lblStatus'].Text = ("Saved OptiScaler.ini + fakenvapi.ini -> {0}" -f $destDir)
                & $c.WriteLog $c ("[OK] Applied OptiScaler.ini at '{0}' and fakenvapi.ini at '{1}'." -f $cfgRes.ConfigPath, $fnRes.ConfigPath) $false
            }
            else {
                $c.Controls['lblStatus'].Text = ("Saved OptiScaler.ini -> {0}" -f $cfgRes.ConfigPath)
                & $c.WriteLog $c ("[OK] Applied OptiScaler.ini at '{0}'." -f $cfgRes.ConfigPath) $false
            }
        }
        catch {
            & $c.WriteLog $c ("[ERROR] Failed to apply OptiScaler.ini: {0}" -f $_.Exception.Message) $true
        }
    }
    $controls['btnOsApply'].Tag = @{ Ctx = $ctx; Build = $buildOsSettings }
    $controls['btnOsApply'].Add_Click($saveOsConfigHandler)
    $controls['btnOsQuickApply'].Tag = @{ Ctx = $ctx; Build = $buildOsSettings }
    $controls['btnOsQuickApply'].Add_Click($saveOsConfigHandler)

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
        if ($compSel -eq 'dxvk+optiscaler') {
            $installParams['Component'] = @('dxvk+optiscaler')
            $osProxy = if ($ctrl['cmbOsProxyDll'].SelectedItem) { [string]$ctrl['cmbOsProxyDll'].SelectedItem.Content } else { '' }
            $installParams['OptiScalerProxyDll'] = if ($osProxy -and $osProxy -ne 'dxgi.dll') { $osProxy } else { 'auto' }
        }
        elseif ($compSel -and $compSel -ne '(auto)') {
            $installParams['Component'] = @($compSel)
            if ($compSel -eq 'optiscaler') {
                $osProxy = if ($ctrl['cmbOsProxyDll'].SelectedItem) { [string]$ctrl['cmbOsProxyDll'].SelectedItem.Content } else { '' }
                if ($osProxy) {
                    $installParams['OptiScalerProxyDll'] = $osProxy
                }
            }
        }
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

    # Full Cleanup (remove layers, restore backups, purge configs, logs, caches, and .compat)
    $controls['btnPurgeAll'].Tag = $ctx
    $controls['btnPurgeAll'].Add_Click({
        param($EventSender)
        $c = $EventSender.Tag
        $gp = $c.Controls['txtGamePath'].Text
        if ([string]::IsNullOrWhiteSpace($gp)) { & $c.WriteLog $c '[!] Select a game folder first.' $true; return }

        $selIdx = $c.Controls['cmbTargetExe'].SelectedIndex
        $targetDirArg = if ($selIdx -ge 0 -and $selIdx -lt $c.CandidateRows.Count) { [string]$c.CandidateRows[$selIdx].TargetDir } else { '' }

        $title = Get-CompatText -Key 'gui_confirm_purge_title'
        $body = Get-CompatText -Key 'gui_confirm_purge_body'
        $confirm = [System.Windows.MessageBox]::Show($c.Window, $body, $title, [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Warning)
        if ($confirm -ne [System.Windows.MessageBoxResult]::Yes) { return }

        $purgeParams = @{
            GamePath = $gp
            Purge    = $true
            Force    = $true
            Confirm  = $false
        }
        if (-not [string]::IsNullOrWhiteSpace($targetDirArg)) {
            $purgeParams['TargetDir'] = $targetDirArg
        }

        & $c.SetBusy $c $true
        Invoke-CompatAsyncTask -ScriptBlock {
            param($Params)
            Uninstall-CompatLayer @Params
        } -Parameters @{ Params = $purgeParams } -State $c -OnCompleted {
            param($res, $st)
            try {
                $r = $res | Select-Object -First 1
                $remCount = if ($r.RemovedFiles) { @($r.RemovedFiles).Count } else { 0 }
                $restCount = if ($r.RestoredFiles) { @($r.RestoredFiles).Count } else { 0 }
                & $st.WriteLog $st ("[OK] Full cleanup status: {0} (removed {1} file(s), restored {2} backup(s))." -f $r.Status, $remCount, $restCount) $false
            }
            finally {
                & $st.SetBusy $st $false
            }
            & $st.RunScan $st
        } -OnError {
            param($err, $st)
            try {
                & $st.WriteLog $st ("[ERROR] Full cleanup failed: {0}" -f $err) $true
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
