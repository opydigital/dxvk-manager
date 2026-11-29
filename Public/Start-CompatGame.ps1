function Start-CompatGame {
    <#
    .SYNOPSIS
        Inicia o jogo usando o bloco de variaveis de ambiente isolado do launcher.
    .DESCRIPTION
        Usa System.Diagnostics.ProcessStartInfo.EnvironmentVariables para aplicar
        variaveis apenas no processo filho, sem modificar a sessao PowerShell ou
        o registro do Windows. Suporta -ShowEnv para dry run.
    .EXAMPLE
        Start-CompatGame -GamePath "C:\Games\MyGame" -ShowEnv
    .EXAMPLE
        Start-CompatGame -GamePath "C:\Games\MyGame"
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [switch]$ShowEnv,

        [Parameter()]
        [string[]]$ArgumentList = @()
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath
    $manifest = Read-CompatManifest -GamePath $safeGamePath

    $exePath = if ($manifest -and $manifest.exePath) { $manifest.exePath } else { $null }
    if ([string]::IsNullOrWhiteSpace($exePath)) {
        $found = Find-CompatGameTarget -GamePath $safeGamePath -ListOnly
        if ($found.Candidates.Count -gt 0) {
            $exePath = $found.Candidates[0].ExePath
        }
    }

    if ([string]::IsNullOrWhiteSpace($exePath) -or -not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
        Invoke-CompatFailure -ExitCode 21 -Message ("Executavel nao encontrado para iniciar em '{0}'." -f $safeGamePath) -GamePath $safeGamePath
    }

    $envMap = @{}
    if ($manifest -and $manifest.launcher -and $manifest.launcher.env) {
        $envMap = ConvertTo-CompatHashtable -InputObject $manifest.launcher.env
    }

    $compatLayer = @()
    if ($manifest -and $manifest.launcher -and $manifest.launcher.compatLayer) {
        $compatLayer = @($manifest.launcher.compatLayer)
    }
    $envBlock = Get-ProcessEnvBlock -Env $envMap -CompatLayer $compatLayer

    if ($ShowEnv) {
        return [PSCustomObject]@{
            PSTypeName       = 'DXVKManager.LaunchProcessResult'
            DryRun           = $true
            ExePath          = $exePath
            WorkingDirectory = (Split-Path -Path $exePath -Parent)
            Env              = $envBlock
            ProcessId        = $null
        }
    }

    if ($PSCmdlet.ShouldProcess($exePath, 'Iniciar jogo com ambiente isolado')) {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $exePath
        $psi.WorkingDirectory = Split-Path -Path $exePath -Parent
        $psi.UseShellExecute = $false
        if ($ArgumentList -and $ArgumentList.Count -gt 0) {
            $psi.Arguments = ($ArgumentList -join ' ')
        }
        foreach ($k in $envBlock.Keys) {
            $psi.EnvironmentVariables[[string]$k] = [string]$envBlock[$k]
        }

        $proc = [System.Diagnostics.Process]::Start($psi)
        if ($proc -and $manifest -and $manifest.launcher -and $null -ne $manifest.launcher.affinity) {
            try { $proc.ProcessorAffinity = [IntPtr][int64]$manifest.launcher.affinity } catch { Write-Verbose 'Falha ao aplicar afinidade.' }
        }

        return [PSCustomObject]@{
            PSTypeName       = 'DXVKManager.LaunchProcessResult'
            DryRun           = $false
            ExePath          = $exePath
            WorkingDirectory = $psi.WorkingDirectory
            Env              = $envBlock
            ProcessId        = if ($proc) { $proc.Id } else { $null }
        }
    }

    return $null
}
