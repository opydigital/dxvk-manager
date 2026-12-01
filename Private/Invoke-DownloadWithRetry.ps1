function Invoke-DownloadWithRetry {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Uri,

        [Parameter()]
        [string]$OutFile,

        [Parameter()]
        [switch]$AsJson,

        [Parameter()]
        [int]$MaxRetries = 3,

        [Parameter()]
        [int]$TimeoutSec = 30,

        [Parameter()]
        [string]$Proxy,

        [Parameter()]
        [System.Management.Automation.PSCredential]$ProxyCredential,

        [Parameter()]
        [switch]$ProxyUseDefaultCredentials,

        [Parameter()]
        [string]$CacheKey,

        [Parameter()]
        [int]$CacheTtlMinutes = 30,

        [Parameter()]
        [switch]$BypassCache
    )

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    }
    catch {
        Write-Verbose 'Nao foi possivel ajustar TLS 1.2 explicitamente.'
    }

    $cacheFile = $null
    if ($AsJson -and -not [string]::IsNullOrWhiteSpace($CacheKey)) {
        $apiCacheDir = Join-Path -Path (Join-Path -Path (Get-CompatUserRoot) -ChildPath 'cache') -ChildPath 'api'
        if (-not (Test-Path -LiteralPath $apiCacheDir)) {
            New-Item -ItemType Directory -Path $apiCacheDir -Force | Out-Null
        }
        $safeKey = ($CacheKey -replace '[^A-Za-z0-9_.-]', '_')
        $cacheFile = Join-Path -Path $apiCacheDir -ChildPath ($safeKey + '.json')
        if (-not $BypassCache -and (Test-Path -LiteralPath $cacheFile -PathType Leaf)) {
            $age = (Get-Date) - (Get-Item -LiteralPath $cacheFile).LastWriteTime
            if ($age.TotalMinutes -le $CacheTtlMinutes) {
                $cachedRaw = Get-Content -LiteralPath $cacheFile -Raw -Encoding UTF8
                if (-not [string]::IsNullOrWhiteSpace($cachedRaw)) {
                    return ($cachedRaw | ConvertFrom-Json)
                }
            }
        }
    }

    $headers = @{
        'User-Agent' = 'DXVKManager/0.0.3 (+https://github.com/opydigital/dxvk-manager)'
        'Accept'     = 'application/vnd.github+json'
    }

    $attempt = 0
    $lastError = $null

    while ($attempt -lt $MaxRetries) {
        $attempt++
        try {
            $commonParams = @{
                Uri        = $Uri
                Headers    = $headers
                TimeoutSec = $TimeoutSec
            }
            if (-not [string]::IsNullOrWhiteSpace($Proxy)) {
                $commonParams['Proxy'] = $Proxy
            }
            if ($null -ne $ProxyCredential) {
                $commonParams['ProxyCredential'] = $ProxyCredential
            }
            if ($ProxyUseDefaultCredentials) {
                $commonParams['ProxyUseDefaultCredentials'] = $true
            }

            if ($AsJson) {
                $resp = Invoke-RestMethod @commonParams -ErrorAction Stop
                if ($cacheFile) {
                    try {
                        $resp | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $cacheFile -Encoding UTF8
                    }
                    catch {
                        Write-Verbose 'Falha nao critica ao gravar cache da API.'
                    }
                }
                return $resp
            }
            else {
                if ([string]::IsNullOrWhiteSpace($OutFile)) {
                    throw [System.ArgumentException]::new('OutFile obrigatorio quando AsJson nao e usado.')
                }
                $parent = Split-Path -Path $OutFile -Parent
                if ($parent -and -not (Test-Path -LiteralPath $parent)) {
                    New-Item -ItemType Directory -Path $parent -Force | Out-Null
                }
                $webParams = @{}
                foreach ($k in $commonParams.Keys) { $webParams[$k] = $commonParams[$k] }
                $webParams['OutFile'] = $OutFile
                $webParams['UseBasicParsing'] = $true
                Invoke-WebRequest @webParams -ErrorAction Stop | Out-Null
                return $OutFile
            }
        }
        catch {
            $lastError = $_
            $msg = $_.Exception.Message

            # Rate limit GitHub (403/429): usar cache antigo se existir
            if ($msg -match '403|429|rate limit' -and $cacheFile -and (Test-Path -LiteralPath $cacheFile -PathType Leaf)) {
                Write-Warning 'GitHub API rate limit reached; using recent local cache.'
                return ((Get-Content -LiteralPath $cacheFile -Raw -Encoding UTF8) | ConvertFrom-Json)
            }

            if ($attempt -lt $MaxRetries) {
                $delaySec = [Math]::Pow(2, $attempt - 1)
                Start-Sleep -Seconds $delaySec
            }
        }
    }

    Invoke-CompatFailure -ExitCode 26 -Message ("Network failure accessing '{0}': {1}" -f $Uri, $lastError.Exception.Message)
}
