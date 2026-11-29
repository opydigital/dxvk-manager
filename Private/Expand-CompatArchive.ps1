function Get-ArchiveFormat {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ArchivePath
    )

    $lower = $ArchivePath.ToLowerInvariant()
    if ($lower.EndsWith('.tar.zst') -or $lower.EndsWith('.tzst')) { return 'tar-zst' }
    if ($lower.EndsWith('.tar.gz') -or $lower.EndsWith('.tgz')) { return 'tar-gz' }
    if ($lower.EndsWith('.zip')) { return 'zip' }
    if ($lower.EndsWith('.7z')) { return '7z' }

    # Magic bytes fallback
    $bytes = New-Object byte[] 6
    $fs = [System.IO.File]::OpenRead($ArchivePath)
    try {
        [void]$fs.Read($bytes, 0, 6)
    }
    finally {
        $fs.Dispose()
    }

    if ($bytes[0] -eq 0x50 -and $bytes[1] -eq 0x4B) { return 'zip' }
    if ($bytes[0] -eq 0x1F -and $bytes[1] -eq 0x8B) { return 'tar-gz' }
    if ($bytes[0] -eq 0x28 -and $bytes[1] -eq 0xB5 -and $bytes[2] -eq 0x2F -and $bytes[3] -eq 0xFD) { return 'tar-zst' }
    if ($bytes[0] -eq 0x37 -and $bytes[1] -eq 0x7A -and $bytes[2] -eq 0xBC -and $bytes[3] -eq 0xAF) { return '7z' }

    return 'unknown'
}

function Expand-CompatArchive {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ArchivePath,

        [Parameter(Mandatory = $true)]
        [string]$DestinationDir
    )

    if (-not (Test-Path -LiteralPath $ArchivePath -PathType Leaf)) {
        Invoke-CompatFailure -ExitCode 28 -Message ("Archive not found for extraction: '{0}'." -f $ArchivePath)
    }

    if (-not (Test-Path -LiteralPath $DestinationDir)) {
        New-Item -ItemType Directory -Path $DestinationDir -Force | Out-Null
    }

    $format = Get-ArchiveFormat -ArchivePath $ArchivePath
    $tarCmd = Get-Command -Name 'tar' -ErrorAction SilentlyContinue
    $zstdCmd = Get-Command -Name 'zstd' -ErrorAction SilentlyContinue
    $sevenZipCmd = Get-Command -Name '7z' -ErrorAction SilentlyContinue

    $tarVersion = ''
    if ($tarCmd) {
        try {
            $tarVersion = (& $tarCmd.Source --version 2>&1 | Out-String)
        }
        catch {
            $tarVersion = ''
        }
    }

    switch ($format) {
        'zip' {
            try {
                Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
                [System.IO.Compression.ZipFile]::ExtractToDirectory($ArchivePath, $DestinationDir)
            }
            catch {
                Expand-Archive -LiteralPath $ArchivePath -DestinationPath $DestinationDir -Force
            }
        }
        'tar-gz' {
            if ($tarCmd) {
                & $tarCmd.Source -xzf $ArchivePath -C $DestinationDir
                if ($LASTEXITCODE -ne 0) {
                    Invoke-CompatFailure -ExitCode 28 -Message ("Falha ao extrair '{0}' com tar (exit {1})." -f $ArchivePath, $LASTEXITCODE)
                }
            }
            elseif ($sevenZipCmd) {
                & $sevenZipCmd.Source x $ArchivePath "-o$DestinationDir" -y | Out-Null
            }
            else {
                Invoke-CompatFailure -ExitCode 28 -Message "Nenhum extractor para .tar.gz disponivel (instale tar ou 7z)."
            }
        }
        'tar-zst' {
            if ($tarCmd -and ($tarVersion -match 'libzstd|zstd')) {
                & $tarCmd.Source --zstd -xf $ArchivePath -C $DestinationDir
                if ($LASTEXITCODE -ne 0) {
                    Invoke-CompatFailure -ExitCode 28 -Message ("Falha ao extrair '{0}' com tar --zstd (exit {1})." -f $ArchivePath, $LASTEXITCODE)
                }
            }
            elseif ($zstdCmd -and $tarCmd) {
                $tmpTar = Join-Path -Path $DestinationDir -ChildPath 'payload.tar'
                & $zstdCmd.Source -d $ArchivePath -o $tmpTar -f
                if ($LASTEXITCODE -ne 0) {
                    Invoke-CompatFailure -ExitCode 28 -Message ("Falha ao descomprimir '{0}' com zstd." -f $ArchivePath)
                }
                & $tarCmd.Source -xf $tmpTar -C $DestinationDir
                Remove-Item -LiteralPath $tmpTar -Force -ErrorAction SilentlyContinue
            }
            elseif ($sevenZipCmd) {
                & $sevenZipCmd.Source x $ArchivePath "-o$DestinationDir" -y | Out-Null
            }
            else {
                Invoke-CompatFailure -ExitCode 28 -Message "Missing .tar.zst extractor: update Windows tar (bsdtar with libzstd) or install zstd / 7-Zip Zstandard."
            }
        }
        '7z' {
            if ($sevenZipCmd) {
                & $sevenZipCmd.Source x $ArchivePath "-o$DestinationDir" -y | Out-Null
                if ($LASTEXITCODE -ne 0) {
                    Invoke-CompatFailure -ExitCode 28 -Message ("Failed to extract '{0}' with 7z." -f $ArchivePath)
                }
            }
            elseif ($tarCmd -and ($tarVersion -match 'libarchive')) {
                & $tarCmd.Source -xf $ArchivePath -C $DestinationDir
                if ($LASTEXITCODE -ne 0) {
                    Invoke-CompatFailure -ExitCode 28 -Message ("Failed to extract '{0}' with bsdtar." -f $ArchivePath)
                }
            }
            else {
                Invoke-CompatFailure -ExitCode 28 -Message "Missing .7z extractor: install 7-Zip (7z.exe) or use bsdtar with libarchive."
            }
        }
        default {
            Invoke-CompatFailure -ExitCode 28 -Message ("Unsupported package format: '{0}'." -f $ArchivePath)
        }
    }

    # Descobrir DLLs reais extraidas por arquitetura PE (V02)
    $discovered = @{ x32 = @(); x64 = @(); other = @() }
    $dllFiles = Get-ChildItem -LiteralPath $DestinationDir -Filter '*.dll' -Recurse -File -ErrorAction SilentlyContinue
    foreach ($dll in $dllFiles) {
        $pe = Get-PEArchitecture -Path $dll.FullName
        if ($pe.Architecture -eq 'x32') {
            $discovered.x32 += $dll.FullName
        }
        elseif ($pe.Architecture -eq 'x64') {
            $discovered.x64 += $dll.FullName
        }
        else {
            $discovered.other += $dll.FullName
        }
    }

    $confFiles = Get-ChildItem -LiteralPath $DestinationDir -Filter '*.conf' -Recurse -File -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty FullName

    return [PSCustomObject]@{
        StagingDir     = $DestinationDir
        Format         = $format
        DiscoveredDlls = $discovered
        ConfigFiles    = @($confFiles)
    }
}
