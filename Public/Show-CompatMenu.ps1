function Show-CompatMenu {
    <#
    .SYNOPSIS
        Displays the interactive ASCII menu for DXVKManager (maximized PowerShell).
    .DESCRIPTION
        Interactive console layer for game discovery, GPU/Vulkan diagnostics,
        layer installation/removal, isolated launcher, A/B benchmarks, and
        self-updates. Prompts for display language at startup (en-us default,
        pt-br and es-es supported).
    .EXAMPLE
        Show-CompatMenu
    .EXAMPLE
        Show-CompatMenu -GamePath "C:\Games\MyGame" -Language en-us
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$GamePath,

        [Parameter()]
        [ValidateSet('en-us', 'pt-br', 'es-es')]
        [string]$Language
    )

    [void](Set-CompatConsoleMaximized)

    if (-not [string]::IsNullOrWhiteSpace($Language)) {
        [void](Set-CompatLanguage -Language $Language)
    }
    else {
        [void](Select-CompatLanguagePrompt)
    }

    $currentGame = $GamePath
    $running = $true

    while ($running) {
        $verDisplay = if ($script:ModulePrerelease) { "{0}-{1}" -f $script:ModuleVersion, $script:ModulePrerelease } else { $script:ModuleVersion }
        $gameDisplay = if ($currentGame) { $currentGame } else { (Get-CompatText -Key 'menu_no_game') }

        [Console]::WriteLine('')
        [Console]::WriteLine('========================================================================')
        [Console]::WriteLine((' ' + (Get-CompatText -Key 'menu_title' -FormatArgs @($verDisplay))))
        [Console]::WriteLine('========================================================================')
        [Console]::WriteLine((' ' + (Get-CompatText -Key 'menu_current_game' -FormatArgs @($gameDisplay))))
        [Console]::WriteLine('------------------------------------------------------------------------')
        [Console]::WriteLine((Get-CompatText -Key 'menu_opt_1'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_desc_1'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_opt_2'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_desc_2'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_opt_3'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_desc_3'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_opt_4'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_desc_4'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_opt_5'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_desc_5'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_opt_6'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_desc_6'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_opt_7'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_desc_7'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_opt_8'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_desc_8'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_opt_9'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_desc_9'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_opt_l'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_desc_l'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_opt_0'))
        [Console]::WriteLine((Get-CompatText -Key 'menu_desc_0'))
        [Console]::WriteLine('========================================================================')

        $opt = Read-Host (Get-CompatText -Key 'menu_choice')
        try {
            switch ($opt.ToUpperInvariant()) {
                '1' {
                    $p = Read-Host (Get-CompatText -Key 'prompt_game_path')
                    if (-not [string]::IsNullOrWhiteSpace($p)) {
                        $currentGame = Test-SafeGamePath -GamePath $p
                        [Console]::WriteLine((Get-CompatText -Key 'msg_game_selected' -FormatArgs @($currentGame)))
                    }
                }
                '2' {
                    $cap = Get-CompatCapability -Detailed
                    [Console]::WriteLine((Get-CompatText -Key 'msg_cap_summary' -FormatArgs @($cap.VulkanPresent, $cap.VulkanApiVersionMax, $cap.RecommendedTrack)))
                    foreach ($w in $cap.Warnings) { [Console]::WriteLine(('[!] {0}' -f $w)) }
                }
                '3' {
                    if (-not $currentGame) { $currentGame = Read-Host (Get-CompatText -Key 'prompt_game_path_short') }
                    $res = Find-CompatGameTarget -GamePath $currentGame -ListOnly
                    [Console]::WriteLine((Get-CompatText -Key 'msg_disc_summary' -FormatArgs @($res.Mode, $res.Confidence, $res.ConfidenceLabel)))
                    foreach ($c in $res.Candidates) {
                        [Console]::WriteLine(('  Score {0} | {1} | {2}' -f $c.Score, $c.Architecture, $c.RelativePath))
                    }
                }
                '4' {
                    if (-not $currentGame) { $currentGame = Read-Host (Get-CompatText -Key 'prompt_game_path_short') }
                    $comp = Read-Host (Get-CompatText -Key 'prompt_components')
                    if ([string]::IsNullOrWhiteSpace($comp)) {
                        $r = Install-CompatLayer -GamePath $currentGame
                    }
                    else {
                        $r = Install-CompatLayer -GamePath $currentGame -Component ($comp -split ',')
                    }
                    [Console]::WriteLine((Get-CompatText -Key 'msg_installed' -FormatArgs @($r.TargetDir)))
                }
                '5' {
                    if (-not $currentGame) { $currentGame = Read-Host (Get-CompatText -Key 'prompt_game_path_short') }
                    $st = Get-CompatStack -GamePath $currentGame
                    $layerNames = if ($st.Layers.Count -gt 0) { ($st.Layers.componentId -join ', ') } else { 'none' }
                    [Console]::WriteLine((Get-CompatText -Key 'msg_stack_summary' -FormatArgs @($st.Installed, $st.Track, $layerNames)))
                    $slotDir = if ($st.TargetDir) { $st.TargetDir } else { $currentGame }
                    $occupied = @(Get-CompatSlot -GamePath $currentGame -TargetDir $slotDir | Where-Object { $_.Occupied })
                    $slotText = if ($occupied.Count -gt 0) { (($occupied | ForEach-Object { "{0}({1})" -f $_.Slot, $_.OwnerId }) -join ', ') } else { 'none' }
                    [Console]::WriteLine((Get-CompatText -Key 'msg_slots_occupied' -FormatArgs @($slotText)))
                }
                '6' {
                    if (-not $currentGame) { $currentGame = Read-Host (Get-CompatText -Key 'prompt_game_path_short') }
                    $l = New-CompatLauncher -GamePath $currentGame -NoLaunch
                    [Console]::WriteLine((Get-CompatText -Key 'msg_launcher_ok' -FormatArgs @($l.CmdPath)))
                    $startAns = Read-Host (Get-CompatText -Key 'prompt_start_now')
                    if ($startAns -match '^(Y|y|S|s)$') {
                        $started = Start-CompatGame -GamePath $currentGame
                        [Console]::WriteLine((Get-CompatText -Key 'msg_started_pid' -FormatArgs @($started.ProcessId)))
                    }
                }
                '7' {
                    if (-not $currentGame) { $currentGame = Read-Host (Get-CompatText -Key 'prompt_game_path_short') }
                    $b = Measure-CompatPerformance -GamePath $currentGame -Mode compare
                    [Console]::WriteLine((Get-CompatText -Key 'msg_bench_summary' -FormatArgs @($b.RunId, $b.Verdict)))
                }
                '8' {
                    if (-not $currentGame) { $currentGame = Read-Host (Get-CompatText -Key 'prompt_game_path_short') }
                    $u = Uninstall-CompatLayer -GamePath $currentGame
                    [Console]::WriteLine((Get-CompatText -Key 'msg_uninstalled' -FormatArgs @($u.Status)))
                }
                '9' {
                    $upd = Update-DXVKManager -Check
                    [Console]::WriteLine((Get-CompatText -Key 'msg_update_summary' -FormatArgs @($upd.CurrentVersion, $upd.RemoteVersion, $upd.UpdateAvailable)))
                }
                'L' {
                    $newLang = Select-CompatLanguagePrompt
                    [Console]::WriteLine((Get-CompatText -Key 'msg_lang_changed' -FormatArgs @($newLang)))
                }
                '0' {
                    $running = $false
                }
                default {
                    [Console]::WriteLine((Get-CompatText -Key 'msg_invalid_opt'))
                }
            }
        }
        catch {
            [Console]::WriteLine((Get-CompatText -Key 'msg_error' -FormatArgs @($_.Exception.Message)))
        }
    }
}
