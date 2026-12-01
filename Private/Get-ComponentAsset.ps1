function Get-ComponentAsset {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        $Component,

        [Parameter()]
        [string]$Version,

        [Parameter()]
        [string]$LocalPackage,

        [Parameter()]
        [string]$ExpectedSha256,

        [Parameter()]
        [string]$Proxy,

        [Parameter()]
        [System.Management.Automation.PSCredential]$ProxyCredential,

        [Parameter()]
        [switch]$ProxyUseDefaultCredentials,

        [Parameter()]
        [switch]$BypassCache
    )

    if (-not [string]::IsNullOrWhiteSpace($LocalPackage)) {
        if (-not (Test-Path -LiteralPath $LocalPackage)) {
            Invoke-CompatFailure -ExitCode 26 -Message ("Local package not found: '{0}'." -f $LocalPackage)
        }

        $item = Get-Item -LiteralPath $LocalPackage
        if ($item.PSIsContainer) {
            return [PSCustomObject]@{
                ComponentId = $Component.id
                Version     = if ($Version) { $Version } else { 'local' }
                Source      = $item.FullName
                ArchivePath = $null
                LocalDir    = $item.FullName
                Sha256      = $null
                IsLocal     = $true
            }
        }

        $actualHash = Get-FileSha256 -Path $item.FullName
        if (-not [string]::IsNullOrWhiteSpace($ExpectedSha256)) {
            if ($actualHash -ne $ExpectedSha256.ToLowerInvariant()) {
                Invoke-CompatFailure -ExitCode 25 -Message ("Invalid SHA256 hash for '{0}'. Expected: {1}, actual: {2}." -f $item.FullName, $ExpectedSha256, $actualHash)
            }
        }
        else {
            Write-Warning ("No official hash for '{0}'; computed local SHA256: {1}" -f $item.Name, $actualHash)
        }

        return [PSCustomObject]@{
            ComponentId = $Component.id
            Version     = if ($Version) { $Version } else { 'local' }
            Source      = $item.FullName
            ArchivePath = $item.FullName
            LocalDir    = $null
            Sha256      = $actualHash
            IsLocal     = $true
        }
    }

    if (-not $Component.redistributable) {
        Invoke-CompatFailure -ExitCode 30 -Message ("Component '{0}' ({1}) is not redistributable. Download from official source ({2}) and pass -LocalPackage." -f $Component.id, $Component.license, $Component.sourceUrl)
    }

    if ($Component.sourceType -eq 'manual-local' -or [string]::IsNullOrWhiteSpace($Component.repo)) {
        Invoke-CompatFailure -ExitCode 30 -Message ("Component '{0}' requires a local package via -LocalPackage (official source: {1})." -f $Component.id, $Component.sourceUrl)
    }

    $netParams = @{}
    if ($Proxy) { $netParams['Proxy'] = $Proxy }
    if ($ProxyCredential) { $netParams['ProxyCredential'] = $ProxyCredential }
    if ($ProxyUseDefaultCredentials) { $netParams['ProxyUseDefaultCredentials'] = $true }
    if ($BypassCache) { $netParams['BypassCache'] = $true }

    $targetTag = if ($Version) { $Version } elseif ($Component.tagFilter) { $Component.tagFilter } else { $null }
    $release = $null

    if ($targetTag) {
        $uri = "https://api.github.com/repos/$($Component.repo)/releases/tags/$targetTag"
        $release = Invoke-DownloadWithRetry -Uri $uri -AsJson -CacheKey "$($Component.id)_$targetTag" @netParams
    }
    else {
        $uriLatest = "https://api.github.com/repos/$($Component.repo)/releases/latest"
        try {
            $release = Invoke-DownloadWithRetry -Uri $uriLatest -AsJson -CacheKey "$($Component.id)_latest" @netParams
        }
        catch {
            if ($Component.allowPrereleaseFallback) {
                $uriList = "https://api.github.com/repos/$($Component.repo)/releases?per_page=5"
                $list = Invoke-DownloadWithRetry -Uri $uriList -AsJson -CacheKey "$($Component.id)_list" @netParams
                if ($list -and $list.Count -gt 0) {
                    $release = $list[0]
                }
                else {
                    throw
                }
            }
            else {
                throw
            }
        }
    }

    $asset = $release.assets | Where-Object { $_.name -match $Component.assetPattern } | Select-Object -First 1
    if (-not $asset) {
        Invoke-CompatFailure -ExitCode 26 -Message ("Nenhum asset correspondente a '{0}' encontrado no release '{1}' de '{2}'." -f $Component.assetPattern, $release.tag_name, $Component.repo)
    }

    $safeCompId = ($Component.id -replace '[^A-Za-z0-9_.-]', '_')
    $rawTag = if ($release.tag_name) { [string]$release.tag_name } else { 'latest' }
    $safeTag = ($rawTag -replace '[^A-Za-z0-9_.-]', '_')
    $pkgCacheDir = Join-Path -Path (Join-Path -Path (Join-Path -Path (Get-CompatUserRoot) -ChildPath 'cache') -ChildPath 'packages') -ChildPath (Join-Path -Path $safeCompId -ChildPath $safeTag)
    if (-not (Test-Path -LiteralPath $pkgCacheDir)) {
        New-Item -ItemType Directory -Path $pkgCacheDir -Force | Out-Null
    }

    $destPath = Join-Path -Path $pkgCacheDir -ChildPath $asset.name
    if ((Test-Path -LiteralPath $destPath -PathType Leaf) -and $asset.digest -and $asset.digest -match '^sha256:([a-fA-F0-9]{64})$') {
        $officialCachedSha = $Matches[1].ToLowerInvariant()
        $cachedSha = Get-FileSha256 -Path $destPath
        if ($cachedSha -ne $officialCachedSha) {
            Remove-Item -LiteralPath $destPath -Force -ErrorAction SilentlyContinue
        }
    }
    if (-not (Test-Path -LiteralPath $destPath -PathType Leaf)) {
        Invoke-DownloadWithRetry -Uri $asset.browser_download_url -OutFile $destPath @netParams | Out-Null
    }

    $sha = Get-FileSha256 -Path $destPath
    if (-not [string]::IsNullOrWhiteSpace($ExpectedSha256)) {
        if ($sha -ne $ExpectedSha256.ToLowerInvariant()) {
            Remove-Item -LiteralPath $destPath -Force -ErrorAction SilentlyContinue
            Invoke-CompatFailure -ExitCode 25 -Message ("Hash SHA256 invalido para '{0}'. Esperado: {1}, obtido: {2}." -f $asset.name, $ExpectedSha256, $sha)
        }
    }
    elseif ($asset.digest -and $asset.digest -match '^sha256:([a-fA-F0-9]{64})$') {
        $officialSha = $Matches[1].ToLowerInvariant()
        if ($sha -ne $officialSha) {
            Remove-Item -LiteralPath $destPath -Force -ErrorAction SilentlyContinue
            Invoke-CompatFailure -ExitCode 25 -Message ("Hash SHA256 oficial divergente para '{0}'." -f $asset.name)
        }
    }
    else {
        Write-Warning ("Release '{0}' de '{1}' nao fornece SHA256 oficial; hash calculado registrado: {2}" -f $release.tag_name, $Component.id, $sha)
    }

    return [PSCustomObject]@{
        ComponentId = $Component.id
        Version     = $release.tag_name
        Source      = $asset.browser_download_url
        ArchivePath = $destPath
        LocalDir    = $null
        Sha256      = $sha
        IsLocal     = $false
    }
}
