function Restore-CompatFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        $BackupEntry,

        [Parameter()]
        [string]$GamePath
    )

    $orig = $BackupEntry.originalPath
    $bak = $BackupEntry.backupPath
    $expectedSha = $BackupEntry.sha256

    if (-not (Test-Path -LiteralPath $bak -PathType Leaf)) {
        Invoke-CompatFailure -ExitCode 25 -Message ("Missing backup file: '{0}'." -f $bak) -GamePath $GamePath
    }

    $actualBakSha = Get-FileSha256 -Path $bak
    if ($expectedSha -and ($actualBakSha -ne $expectedSha.ToLowerInvariant())) {
        Invoke-CompatFailure -ExitCode 25 -Message ("Corrupted backup (SHA256 mismatch): '{0}'." -f $bak) -GamePath $GamePath
    }

    [void](Copy-CompatFileAtomic -SourcePath $bak -DestinationPath $orig)
    Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue
    return $orig
}
