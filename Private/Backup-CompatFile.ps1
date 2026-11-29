function Backup-CompatFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$SourcePath,

        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [string]$PreviousOwner = 'unknown'
    )

    if (-not (Test-Path -LiteralPath $SourcePath -PathType Leaf)) {
        return $null
    }

    $backupDir = Join-Path -Path (Join-Path -Path $GamePath -ChildPath '.compat') -ChildPath 'backup'
    if (-not (Test-Path -LiteralPath $backupDir)) {
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    }

    $sha = Get-FileSha256 -Path $SourcePath
    $fileName = Split-Path -Path $SourcePath -Leaf
    $stamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmssfff')
    $backupName = "{0}.{1}.{2}.bak" -f $fileName, $stamp, $sha.Substring(0, 8)
    $backupPath = Join-Path -Path $backupDir -ChildPath $backupName

    Copy-Item -LiteralPath $SourcePath -Destination $backupPath -Force
    $backupSha = Get-FileSha256 -Path $backupPath
    if ($backupSha -ne $sha) {
        Remove-Item -LiteralPath $backupPath -Force -ErrorAction SilentlyContinue
        Invoke-CompatFailure -ExitCode 25 -Message ("Integrity check failed creating backup for '{0}'." -f $SourcePath) -GamePath $GamePath
    }

    return [PSCustomObject]@{
        originalPath  = $SourcePath
        backupPath    = $backupPath
        sha256        = $sha
        previousOwner = $PreviousOwner
        backedUpAt    = (Get-Date).ToUniversalTime().ToString('o')
    }
}

function Copy-CompatFileAtomic {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$SourcePath,

        [Parameter(Mandatory = $true)]
        [string]$DestinationPath
    )

    $destDir = Split-Path -Path $DestinationPath -Parent
    if (-not (Test-Path -LiteralPath $destDir)) {
        New-Item -ItemType Directory -Path $destDir -Force | Out-Null
    }

    $tempPath = Join-Path -Path $destDir -ChildPath ('.tmp_' + [guid]::NewGuid().ToString('N') + '_' + (Split-Path -Path $DestinationPath -Leaf))
    try {
        Copy-Item -LiteralPath $SourcePath -Destination $tempPath -Force
        $expectedSha = Get-FileSha256 -Path $SourcePath
        $tempSha = Get-FileSha256 -Path $tempPath
        if ($tempSha -ne $expectedSha) {
            Invoke-CompatFailure -ExitCode 25 -Message ("Falha na copia atomica para '{0}'." -f $DestinationPath)
        }
        Move-Item -LiteralPath $tempPath -Destination $DestinationPath -Force
        return $expectedSha
    }
    catch {
        if (Test-Path -LiteralPath $tempPath) {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
        throw
    }
}
