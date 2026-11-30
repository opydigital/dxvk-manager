function Update-DXVKManager {
    <#
    .SYNOPSIS
        Verifica e instala atualizacoes do modulo DXVKManager via manifesto SHA256.
    .DESCRIPTION
        Consulta manifest.json remoto, compara versoes, valida SHA256 em $env:TEMP
        ANTES de extrair, cria backup de rollback em %LOCALAPPDATA%\DXVKManager\versions
        e restaura automaticamente em caso de falha.
    .EXAMPLE
        Update-DXVKManager -Check
    .EXAMPLE
        Update-DXVKManager
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    param(
        [Parameter()]
        [switch]$Check,

        [Parameter()]
        [ValidateSet('stable', 'dev')]
        [string]$Channel = 'stable',

        [Parameter()]
        [switch]$Force,

        [Parameter()]
        [string]$ManifestUrl,

        [Parameter()]
        [string]$Proxy,

        [Parameter()]
        [System.Management.Automation.PSCredential]$ProxyCredential,

        [Parameter()]
        [switch]$ProxyUseDefaultCredentials
    )

    $url = if ($ManifestUrl) { $ManifestUrl } else { ($script:RepoBaseUrl + '/manifest.json') }
    $netParams = @{}
    if ($Proxy) { $netParams['Proxy'] = $Proxy }
    if ($ProxyCredential) { $netParams['ProxyCredential'] = $ProxyCredential }
    if ($ProxyUseDefaultCredentials) { $netParams['ProxyUseDefaultCredentials'] = $true }

    $remote = Invoke-DownloadWithRetry -Uri $url -AsJson @netParams
    $currentVer = [version]$script:ModuleVersion
    $remoteVer = [version]$remote.version
    $updateAvailable = ($remoteVer -gt $currentVer)

    if ($Check -or (-not $updateAvailable -and -not $Force)) {
        return [PSCustomObject]@{
            PSTypeName      = 'DXVKManager.SelfUpdateResult'
            CurrentVersion  = $currentVer.ToString()
            RemoteVersion   = $remoteVer.ToString()
            Channel         = $Channel
            UpdateAvailable = $updateAvailable
            Updated         = $false
            RollbackPath    = $null
        }
    }

    if (-not $PSCmdlet.ShouldProcess($script:ModuleRoot, ("Update DXVKManager to {0}" -f $remoteVer))) {
        return $null
    }

    $tempZip = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('DXVKManager-update-' + [guid]::NewGuid().ToString('N') + '.zip')
    $stagingDir = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('DXVKManager-stage-' + [guid]::NewGuid().ToString('N'))
    $rollbackDir = Join-Path -Path (Join-Path -Path (Get-CompatUserRoot) -ChildPath 'versions') -ChildPath ('rollback-' + $currentVer.ToString())

    try {
        [void](Invoke-DownloadWithRetry -Uri $remote.url -OutFile $tempZip @netParams)
        $actualSha = Get-FileSha256 -Path $tempZip
        if ($actualSha -ne $remote.sha256.ToLowerInvariant()) {
            Invoke-CompatFailure -ExitCode 25 -Message ("Invalid SHA256 hash on self-update. Expected: {0}, actual: {1}." -f $remote.sha256, $actualSha)
        }

        [void](Expand-CompatArchive -ArchivePath $tempZip -DestinationDir $stagingDir)

        if (Test-Path -LiteralPath $rollbackDir) {
            Remove-Item -LiteralPath $rollbackDir -Recurse -Force
        }
        New-Item -ItemType Directory -Path (Split-Path -Path $rollbackDir -Parent) -Force | Out-Null
        Copy-Item -LiteralPath $script:ModuleRoot -Destination $rollbackDir -Recurse -Force

        $sourceRoot = $stagingDir
        $innerManifest = Get-ChildItem -LiteralPath $stagingDir -Filter 'DXVKManager.psd1' -Recurse -File | Select-Object -First 1
        if ($innerManifest) {
            $sourceRoot = $innerManifest.DirectoryName
        }

        Get-ChildItem -LiteralPath $sourceRoot -Force | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination $script:ModuleRoot -Recurse -Force
        }
        if ($env:OS -eq 'Windows_NT') {
            try {
                Get-ChildItem -LiteralPath $script:ModuleRoot -Recurse -File -ErrorAction SilentlyContinue |
                    Unblock-File -ErrorAction SilentlyContinue
            }
            catch {
                Write-Verbose ('Could not unblock updated module files: {0}' -f $_.Exception.Message)
            }

            $currentPolicy = Get-ExecutionPolicy
            if ($currentPolicy -notin @('Bypass', 'Unrestricted')) {
                try {
                    Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force -ErrorAction Stop
                }
                catch {
                    Write-Verbose ('Could not adjust process ExecutionPolicy: {0}' -f $_.Exception.Message)
                }
            }
        }
        Import-Module -Name (Join-Path -Path $script:ModuleRoot -ChildPath 'DXVKManager.psd1') -Force

        return [PSCustomObject]@{
            PSTypeName      = 'DXVKManager.SelfUpdateResult'
            CurrentVersion  = $currentVer.ToString()
            RemoteVersion   = $remoteVer.ToString()
            Channel         = $Channel
            UpdateAvailable = $updateAvailable
            Updated         = $true
            RollbackPath    = $rollbackDir
        }
    }
    catch {
        if (Test-Path -LiteralPath $rollbackDir) {
            Write-Warning ("Falha na atualizacao; restaurando versao anterior de '{0}'." -f $rollbackDir)
            Get-ChildItem -LiteralPath $rollbackDir -Force -ErrorAction SilentlyContinue | ForEach-Object {
                Copy-Item -LiteralPath $_.FullName -Destination $script:ModuleRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        throw
    }
    finally {
        if (Test-Path -LiteralPath $tempZip) { Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $stagingDir) { Remove-Item -LiteralPath $stagingDir -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
