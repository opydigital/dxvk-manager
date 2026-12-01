function Get-CompatComponentRelease {
    <#
    .SYNOPSIS
        Consulta releases disponiveis de um componente na API oficial do GitHub.
    .DESCRIPTION
        Busca releases reais via API GitHub com User-Agent valido e cache local
        para mitigar o limite de 60 req/h.
    .EXAMPLE
        Get-CompatComponentRelease -Component dxvk
    .EXAMPLE
        Get-CompatComponentRelease -Component ddrawcompat -IncludePrerelease
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Component,

        [Parameter()]
        [switch]$IncludePrerelease,

        [Parameter()]
        [string]$Proxy,

        [Parameter()]
        [System.Management.Automation.PSCredential]$ProxyCredential,

        [Parameter()]
        [switch]$ProxyUseDefaultCredentials
    )

    $compObj = Get-CompatComponent | Where-Object { $_.id -eq $Component } | Select-Object -First 1
    if (-not $compObj) {
        throw [System.ArgumentException]::new(("Componente desconhecido: '{0}'." -f $Component))
    }

    $raw = $compObj.raw
    if ([string]::IsNullOrWhiteSpace($raw.repo)) {
        Write-Warning ("Componente '{0}' nao possui repositorio GitHub para consulta automatica; use -LocalPackage." -f $Component)
        return @()
    }

    $netParams = @{}
    if ($Proxy) { $netParams['Proxy'] = $Proxy }
    if ($ProxyCredential) { $netParams['ProxyCredential'] = $ProxyCredential }
    if ($ProxyUseDefaultCredentials) { $netParams['ProxyUseDefaultCredentials'] = $true }

    if (-not [string]::IsNullOrWhiteSpace($raw.tagFilter)) {
        $tagUri = "https://api.github.com/repos/$($raw.repo)/releases/tags/$($raw.tagFilter)"
        $single = Invoke-DownloadWithRetry -Uri $tagUri -AsJson -CacheKey ("release_" + $Component + "_" + $raw.tagFilter) @netParams
        $releases = if ($single) { @($single) } else { @() }
    }
    else {
        $uri = "https://api.github.com/repos/$($raw.repo)/releases?per_page=10"
        $releases = Invoke-DownloadWithRetry -Uri $uri -AsJson -CacheKey ("releases_" + $Component) @netParams
    }

    $filtered = @($releases | Where-Object {
        ($IncludePrerelease -or $raw.allowPrereleaseFallback -or -not $_.prerelease) -and
        (-not $raw.tagFilter -or $_.tag_name -eq $raw.tagFilter)
    })

    $out = foreach ($r in $filtered) {
        [PSCustomObject]@{
            PSTypeName  = 'DXVKManager.ComponentRelease'
            Component   = $Component
            TagName     = $r.tag_name
            Name        = $r.name
            Prerelease  = [bool]$r.prerelease
            PublishedAt = $r.published_at
            Assets      = @($r.assets | Select-Object -ExpandProperty name)
            Url         = $r.html_url
        }
    }

    return , @($out)
}
