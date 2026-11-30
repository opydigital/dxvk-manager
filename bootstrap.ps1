function Invoke-DXVKManagerBootstrap {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$ManifestUrl = 'https://raw.githubusercontent.com/opydigital/dxvk-manager/main/manifest.json',

        [Parameter()]
        [string]$InstallBaseDir,

        [Parameter()]
        [switch]$NoLaunch
    )

    $ErrorActionPreference = 'Stop'

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    }
    catch {
        Write-Verbose 'TLS 1.2 could not be set explicitly.'
    }

    $headers = @{ 'User-Agent' = 'DXVKManager-Bootstrap/0.0.3 (+https://github.com/opydigital/dxvk-manager)' }
    Write-Information '[*] Fetching DXVKManager manifest...' -InformationAction Continue
    $manifest = Invoke-RestMethod -Uri $ManifestUrl -Headers $headers -TimeoutSec 30

    if ([string]::IsNullOrWhiteSpace($InstallBaseDir)) {
        $docs = [Environment]::GetFolderPath('MyDocuments')
        $psSub = if ($PSVersionTable.PSVersion.Major -ge 6) { 'PowerShell' } else { 'WindowsPowerShell' }
        $InstallBaseDir = Join-Path -Path (Join-Path -Path (Join-Path -Path $docs -ChildPath $psSub) -ChildPath 'Modules') -ChildPath 'DXVKManager'
    }

    $tempZip = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('DXVKManager-bootstrap-' + [guid]::NewGuid().ToString('N') + '.zip')
    $staging = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('DXVKManager-bootstage-' + [guid]::NewGuid().ToString('N'))

    try {
        Write-Information ('[*] Downloading version {0}...' -f $manifest.version) -InformationAction Continue
        Invoke-WebRequest -Uri $manifest.url -OutFile $tempZip -Headers $headers -UseBasicParsing -TimeoutSec 60

        $actualHash = (Get-FileHash -LiteralPath $tempZip -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actualHash -ne $manifest.sha256.ToLowerInvariant()) {
            throw ("Security check failed: invalid SHA256! Expected={0}, Actual={1}" -f $manifest.sha256, $actualHash)
        }

        New-Item -ItemType Directory -Path $staging -Force | Out-Null
        Expand-Archive -LiteralPath $tempZip -DestinationPath $staging -Force

        $innerPsd = Get-ChildItem -LiteralPath $staging -Filter 'DXVKManager.psd1' -Recurse -File | Select-Object -First 1
        $srcDir = if ($innerPsd) { $innerPsd.DirectoryName } else { $staging }

        if (Test-Path -LiteralPath $InstallBaseDir) {
            Remove-Item -LiteralPath $InstallBaseDir -Recurse -Force
        }
        New-Item -ItemType Directory -Path $InstallBaseDir -Force | Out-Null
        Get-ChildItem -LiteralPath $srcDir -Force | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination $InstallBaseDir -Recurse -Force
        }

        if ($env:OS -eq 'Windows_NT') {
            try {
                Get-ChildItem -LiteralPath $InstallBaseDir -Recurse -File -ErrorAction SilentlyContinue |
                    Unblock-File -ErrorAction SilentlyContinue
            }
            catch {
                Write-Verbose ('Could not unblock installed module files: {0}' -f $_.Exception.Message)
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

        Import-Module -Name (Join-Path -Path $InstallBaseDir -ChildPath 'DXVKManager.psd1') -Force
        $mod = Get-Module -Name 'DXVKManager'
        Write-Information ('[OK] DXVKManager v{0} installed at "{1}".' -f $mod.Version, $InstallBaseDir) -InformationAction Continue

        if (-not $NoLaunch -and -not $env:CI -and [Environment]::UserInteractive -and $env:OS -eq 'Windows_NT') {
            Write-Information '[*] Launching DXVKManager GUI...' -InformationAction Continue
            Show-CompatGui -Detached
        }
    }
    finally {
        if (Test-Path -LiteralPath $tempZip) { Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Invoke-DXVKManagerBootstrap
