function Read-CompatManifest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath
    )

    $manifestPath = Join-Path -Path (Join-Path -Path $GamePath -ChildPath '.compat') -ChildPath 'install.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
        return $null
    }

    $raw = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8
    if ([string]::IsNullOrWhiteSpace($raw)) {
        return $null
    }

    return ($raw | ConvertFrom-Json)
}

function Write-CompatManifest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter(Mandatory = $true)]
        $Manifest
    )

    $compatDir = Join-Path -Path $GamePath -ChildPath '.compat'
    if (-not (Test-Path -LiteralPath $compatDir)) {
        New-Item -ItemType Directory -Path $compatDir -Force | Out-Null
    }

    $manifestPath = Join-Path -Path $compatDir -ChildPath 'install.json'
    $tempPath = Join-Path -Path $compatDir -ChildPath ('.tmp_install_' + [guid]::NewGuid().ToString('N') + '.json')

    $json = $Manifest | ConvertTo-Json -Depth 12
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($tempPath, $json, $utf8NoBom)
    Move-Item -LiteralPath $tempPath -Destination $manifestPath -Force
    return $manifestPath
}
