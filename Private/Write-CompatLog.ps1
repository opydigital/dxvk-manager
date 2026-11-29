function Get-CompatUserRoot {
    [CmdletBinding()]
    param()

    $base = $env:LOCALAPPDATA
    if ([string]::IsNullOrWhiteSpace($base)) {
        $base = [System.IO.Path]::GetTempPath()
    }

    return (Join-Path -Path $base -ChildPath 'DXVKManager')
}

function Write-CompatLog {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('INFO', 'WARN', 'ERROR', 'DEBUG')]
        [string]$Level = 'INFO',

        [Parameter(Mandatory = $true)]
        [string]$Message,

        [Parameter()]
        [string]$GamePath,

        [Parameter()]
        [hashtable]$Data
    )

    $timestamp = (Get-Date).ToUniversalTime().ToString('o')
    $entry = [ordered]@{
        timestamp = $timestamp
        level     = $Level
        message   = $Message
        data      = $Data
    }
    $line = ($entry | ConvertTo-Json -Compress -Depth 6)

    $userLogDir = Join-Path -Path (Get-CompatUserRoot) -ChildPath 'logs'
    try {
        if (-not (Test-Path -LiteralPath $userLogDir)) {
            New-Item -ItemType Directory -Path $userLogDir -Force | Out-Null
        }
        $userLogFile = Join-Path -Path $userLogDir -ChildPath 'dxvk-manager.log'
        Add-Content -LiteralPath $userLogFile -Value $line -Encoding UTF8
    }
    catch {
        Write-Verbose ("Falha ao gravar log do usuario: {0}" -f $_.Exception.Message)
    }

    $gameCompatDir = if (-not [string]::IsNullOrWhiteSpace($GamePath)) { Join-Path -Path $GamePath -ChildPath '.compat' } else { $null }
    if ($gameCompatDir -and (Test-Path -LiteralPath $gameCompatDir -PathType Container)) {
        try {
            $gameLogDir = Join-Path -Path $gameCompatDir -ChildPath 'logs'
            if (-not (Test-Path -LiteralPath $gameLogDir)) {
                New-Item -ItemType Directory -Path $gameLogDir -Force | Out-Null
            }
            $gameLogFile = Join-Path -Path $gameLogDir -ChildPath 'compat.log'
            Add-Content -LiteralPath $gameLogFile -Value $line -Encoding UTF8
        }
        catch {
            Write-Verbose ("Falha ao gravar log do jogo: {0}" -f $_.Exception.Message)
        }
    }
}
