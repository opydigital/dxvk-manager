function New-CompatLauncher {
    <#
    .SYNOPSIS
        Gera scripts de launcher isolados (.compat\launch.cmd e launch.ps1) para o jogo.
    .DESCRIPTION
        Configura variaveis de ambiente apenas para o processo filho via
        System.Diagnostics.ProcessStartInfo, sem alterar sessao ou sistema.
    .EXAMPLE
        New-CompatLauncher -GamePath "C:\Games\MyGame" -Env @{ DXVK_HUD = "fps" } -NoLaunch
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [hashtable]$Env = @{},

        [Parameter()]
        [string[]]$CompatLayer = @(),

        [Parameter()]
        [Nullable[int64]]$Affinity,

        [Parameter()]
        [ValidateSet('Normal', 'AboveNormal', 'High', 'BelowNormal')]
        [string]$Priority = 'Normal',

        [Parameter()]
        [string]$ExePath,

        [Parameter()]
        [switch]$NoLaunch
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath -RequireWritable
    $manifest = Read-CompatManifest -GamePath $safeGamePath

    $resolvedExe = $ExePath
    if ([string]::IsNullOrWhiteSpace($resolvedExe) -and $manifest -and $manifest.exePath) {
        $resolvedExe = $manifest.exePath
    }
    if ([string]::IsNullOrWhiteSpace($resolvedExe)) {
        $found = Find-CompatGameTarget -GamePath $safeGamePath -ListOnly
        if ($found.Candidates.Count -gt 0) {
            $resolvedExe = $found.Candidates[0].ExePath
        }
    }

    if ([string]::IsNullOrWhiteSpace($resolvedExe) -or -not (Test-Path -LiteralPath $resolvedExe -PathType Leaf)) {
        Invoke-CompatFailure -ExitCode 21 -Message ("Executavel do jogo nao encontrado para gerar launcher em '{0}'." -f $safeGamePath) -GamePath $safeGamePath
    }

    $workDir = Split-Path -Path $resolvedExe -Parent
    $compatDir = Join-Path -Path $safeGamePath -ChildPath '.compat'
    if (-not (Test-Path -LiteralPath $compatDir)) {
        New-Item -ItemType Directory -Path $compatDir -Force | Out-Null
    }

    $envBlock = Get-ProcessEnvBlock -Env $Env -CompatLayer $CompatLayer
    $ps1Path = Join-Path -Path $compatDir -ChildPath 'launch.ps1'
    $cmdPath = Join-Path -Path $compatDir -ChildPath 'launch.cmd'

    if ($PSCmdlet.ShouldProcess($compatDir, 'Gerar launch.ps1 e launch.cmd isolados')) {
        $ps1Lines = New-Object System.Collections.Generic.List[string]
        [void]$ps1Lines.Add('# Gerado por DXVKManager v2.0 - ambiente isolado por processo filho')
        [void]$ps1Lines.Add('$psi = New-Object System.Diagnostics.ProcessStartInfo')
        [void]$ps1Lines.Add(('$psi.FileName = "{0}"' -f $resolvedExe.Replace('"', '\"')))
        [void]$ps1Lines.Add(('$psi.WorkingDirectory = "{0}"' -f $workDir.Replace('"', '\"')))
        [void]$ps1Lines.Add('$psi.UseShellExecute = $false')
        foreach ($k in $envBlock.Keys) {
            $val = [string]$envBlock[$k]
            [void]$ps1Lines.Add(('$psi.EnvironmentVariables["{0}"] = "{1}"' -f $k, $val.Replace('"', '\"')))
        }
        [void]$ps1Lines.Add('$proc = [System.Diagnostics.Process]::Start($psi)')
        if ($null -ne $Affinity) {
            [void]$ps1Lines.Add(('if ($proc) {{ try {{ $proc.ProcessorAffinity = [IntPtr]{0} }} catch {{}} }}' -f $Affinity))
        }
        if ($Priority -ne 'Normal') {
            [void]$ps1Lines.Add(('if ($proc) {{ try {{ $proc.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::{0} }} catch {{}} }}' -f $Priority))
        }

        $utf8Bom = New-Object System.Text.UTF8Encoding($true)
        [System.IO.File]::WriteAllLines($ps1Path, $ps1Lines.ToArray(), $utf8Bom)

        $cmdLines = New-Object System.Collections.Generic.List[string]
        [void]$cmdLines.Add('@echo off')
        [void]$cmdLines.Add('setlocal')
        [void]$cmdLines.Add(('cd /d "{0}"' -f $workDir))
        foreach ($k in $envBlock.Keys) {
            [void]$cmdLines.Add(('set "{0}={1}"' -f $k, $envBlock[$k]))
        }
        [void]$cmdLines.Add(('start "" "{0}" %*' -f $resolvedExe))
        [void]$cmdLines.Add('endlocal')
        $ascii = [System.Text.Encoding]::ASCII
        [System.IO.File]::WriteAllLines($cmdPath, $cmdLines.ToArray(), $ascii)

        if ($manifest) {
            $manifest.launcher = [PSCustomObject]@{
                path        = $cmdPath
                ps1Path     = $ps1Path
                env         = $envBlock
                compatLayer = @($CompatLayer)
                affinity    = $Affinity
                priority    = $Priority
            }
            [void](Write-CompatManifest -GamePath $safeGamePath -Manifest $manifest)
        }
    }

    $result = [PSCustomObject]@{
        PSTypeName       = 'DXVKManager.LauncherResult'
        GamePath         = $safeGamePath
        ExePath          = $resolvedExe
        WorkingDirectory = $workDir
        CmdPath          = $cmdPath
        Ps1Path          = $ps1Path
        Env              = $envBlock
        CompatLayer      = @($CompatLayer)
        Affinity         = $Affinity
        Priority         = $Priority
        Launched         = $false
    }

    if (-not $NoLaunch -and $false) {
        # Nunca iniciar jogo automaticamente sem pedido explicito via Start-CompatGame
        Write-Verbose 'Launcher criado.'
    }

    return $result
}
