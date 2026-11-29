function New-CompatConfig {
    <#
    .SYNOPSIS
        Gera configuracao validada para DXVK (dxvk.conf) ou VKD3D-Proton (env).
    .DESCRIPTION
        Aplica preset de Data\presets.json e/ou settings customizados, validando
        opcoes do DXVK contra o dxvk.conf do release (V03) e variaveis do
        VKD3D-Proton contra o catalogo verificado (V04). Faz backup se existir.
    .EXAMPLE
        New-CompatConfig -GamePath "C:\Games\MyGame" -Component dxvk -Preset amd-legacy
    .EXAMPLE
        New-CompatConfig -GamePath "C:\Games\MyGame" -Component vkd3d-proton -Settings @{ VKD3D_CONFIG = "dxr" }
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [ValidateSet('dxvk', 'dxvk-legacy', 'd8vk', 'vkd3d-proton')]
        [string]$Component = 'dxvk',

        [Parameter()]
        [string]$Preset,

        [Parameter()]
        [hashtable]$Settings = @{},

        [Parameter()]
        [string]$TargetDir,

        [Parameter()]
        [string]$ReleaseConfPath
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath -RequireWritable
    $manifest = Read-CompatManifest -GamePath $safeGamePath
    $destDir = if ($TargetDir) { $TargetDir } elseif ($manifest -and $manifest.targetDir) { $manifest.targetDir } else { $safeGamePath }

    $merged = [ordered]@{}
    if (-not [string]::IsNullOrWhiteSpace($Preset)) {
        $presetsData = Get-CompatDataFile -FileName 'presets.json'
        $pObj = $presetsData.presets | Where-Object { $_.id -eq $Preset } | Select-Object -First 1
        if (-not $pObj) {
            throw [System.ArgumentException]::new(("Preset '{0}' nao encontrado em Data\presets.json." -f $Preset))
        }
        foreach ($prop in $pObj.settings.PSObject.Properties) {
            $merged[$prop.Name] = [string]$prop.Value
        }
    }

    if ($Settings) {
        foreach ($k in $Settings.Keys) {
            $merged[$k] = [string]$Settings[$k]
        }
    }

    if ($Component -eq 'vkd3d-proton') {
        $vCheck = Test-Vkd3dEnvOption -Env $merged
        if ($PSCmdlet.ShouldProcess($safeGamePath, 'Atualizar variaveis VKD3D-Proton no launcher')) {
            $launcherRes = New-CompatLauncher -GamePath $safeGamePath -Env $vCheck.Accepted -NoLaunch
            return [PSCustomObject]@{
                PSTypeName    = 'DXVKManager.ConfigResult'
                Component     = $Component
                ConfigModel   = 'env'
                ConfigPath    = $launcherRes.CmdPath
                Applied       = $vCheck.Accepted
                Rejected      = $vCheck.Unknown
            }
        }
        return $null
    }

    $dxvkCheck = Test-DxvkConfigOption -Settings $merged -ReleaseConfPath $ReleaseConfPath
    $confPath = Join-Path -Path $destDir -ChildPath 'dxvk.conf'

    if ($PSCmdlet.ShouldProcess($confPath, 'Gravar dxvk.conf')) {
        if (Test-Path -LiteralPath $confPath -PathType Leaf) {
            [void](Backup-CompatFile -SourcePath $confPath -GamePath $safeGamePath -PreviousOwner 'config')
        }
        $lines = New-Object System.Collections.Generic.List[string]
        [void]$lines.Add('# Gerado por DXVKManager v2.0')
        foreach ($k in $dxvkCheck.Accepted.Keys) {
            [void]$lines.Add(("{0} = {1}" -f $k, $dxvkCheck.Accepted[$k]))
        }
        $tmpConf = Join-Path -Path $destDir -ChildPath ('.tmp_dxvk_' + [guid]::NewGuid().ToString('N') + '.conf')
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllLines($tmpConf, $lines.ToArray(), $utf8NoBom)
        Move-Item -LiteralPath $tmpConf -Destination $confPath -Force
    }

    return [PSCustomObject]@{
        PSTypeName    = 'DXVKManager.ConfigResult'
        Component     = $Component
        ConfigModel   = 'file'
        ConfigPath    = $confPath
        Applied       = $dxvkCheck.Accepted
        Rejected      = $dxvkCheck.Rejected
    }
}
