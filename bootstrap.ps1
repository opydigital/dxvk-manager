#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter()]
    [string]$ManifestUrl = 'https://raw.githubusercontent.com/opydigital/dxvk-manager/main/manifest.json',

    [Parameter()]
    [string]$InstallBaseDir
)

$ErrorActionPreference = 'Stop'

# Maximize PowerShell console window in interactive sessions
if (-not $env:CI -and $env:DXVKMANAGER_NO_MAXIMIZE -ne '1' -and [Environment]::UserInteractive -and $env:OS -eq 'Windows_NT') {
    if (-not ('DXVKManager.Bootstrap.ConsoleWindow' -as [type])) {
        try {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace DXVKManager.Bootstrap {
    public static class ConsoleWindow {
        [DllImport("kernel32.dll", ExactSpelling = true)]
        public static extern IntPtr GetConsoleWindow();
        [DllImport("user32.dll", ExactSpelling = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    }
}
'@ -ErrorAction SilentlyContinue | Out-Null
        }
        catch {
            Write-Verbose 'Could not register console window helper.'
        }
    }
    if ('DXVKManager.Bootstrap.ConsoleWindow' -as [type]) {
        $hwnd = [DXVKManager.Bootstrap.ConsoleWindow]::GetConsoleWindow()
        if ($hwnd -ne [IntPtr]::Zero) {
            [void][DXVKManager.Bootstrap.ConsoleWindow]::ShowWindow($hwnd, 3)
        }
    }
}

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}
catch {
    Write-Verbose 'TLS 1.2 could not be set explicitly.'
}

$headers = @{ 'User-Agent' = 'DXVKManager-Bootstrap/0.0.1 (+https://github.com/opydigital/dxvk-manager)' }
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
    Copy-Item -LiteralPath (Join-Path -Path $srcDir -ChildPath '*') -Destination $InstallBaseDir -Recurse -Force

    Import-Module -Name (Join-Path -Path $InstallBaseDir -ChildPath 'DXVKManager.psd1') -Force
    $mod = Get-Module -Name 'DXVKManager'
    Write-Information ('[OK] DXVKManager v{0} installed at "{1}".' -f $mod.Version, $InstallBaseDir) -InformationAction Continue
}
finally {
    if (Test-Path -LiteralPath $tempZip) { Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue }
}
