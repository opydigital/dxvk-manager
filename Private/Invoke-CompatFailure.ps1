function Invoke-CompatFailure {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateRange(20, 30)]
        [int]$ExitCode,

        [Parameter(Mandatory = $true)]
        [string]$Message,

        [Parameter()]
        [string]$GamePath,

        [Parameter()]
        [System.Management.Automation.ErrorCategory]$Category = [System.Management.Automation.ErrorCategory]::InvalidOperation
    )

    $codeNames = @{
        20 = 'AmbiguousTarget'
        21 = 'NoExecutableFound'
        22 = 'NoOriginalDllWithoutExePath'
        23 = 'UnsupportedArchitecture'
        24 = 'VulkanUnavailableOrInsufficient'
        25 = 'InvalidHash'
        26 = 'NetworkFailure'
        27 = 'SlotConflict'
        28 = 'MissingExtractor'
        29 = 'AntiCheatNotAccepted'
        30 = 'NonRedistributableWithoutLocalPackage'
    }

    $codeName = $codeNames[$ExitCode]
    if (-not $codeName) {
        $codeName = 'UnknownCompatError'
    }

    $script:LastCompatExitCode = $ExitCode
    $global:LASTEXITCODE = $ExitCode

    if (Get-Command -Name 'Write-CompatLog' -ErrorAction SilentlyContinue) {
        Write-CompatLog -Level 'ERROR' -Message ("[{0}:{1}] {2}" -f $ExitCode, $codeName, $Message) -GamePath $GamePath
    }

    $ex = New-Object System.InvalidOperationException(("[Exit {0} - {1}] {2}" -f $ExitCode, $codeName, $Message))
    $ex.Data['CompatExitCode'] = $ExitCode
    $ex.Data['CompatErrorName'] = $codeName

    $errorId = "DXVKManager.Exit{0}.{1}" -f $ExitCode, $codeName
    $record = New-Object System.Management.Automation.ErrorRecord($ex, $errorId, $Category, $null)
    throw $record
}
