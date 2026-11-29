function Test-CompatRequirement {
    <#
    .SYNOPSIS
        Valida pre-requisitos de sistema, Vulkan e pasta do jogo.
    .DESCRIPTION
        Verifica build minimo do Windows 10 (1803 / 17134), versao do PowerShell,
        capacidade Vulkan e, opcionalmente, requisitos de um componente especifico
        ou permissao de escrita em -GamePath.
    .EXAMPLE
        Test-CompatRequirement
    .EXAMPLE
        Test-CompatRequirement -GamePath "C:\Games\MyGame" -Component "vkd3d-proton"
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$GamePath,

        [Parameter()]
        [string]$Component
    )

    $osBuild = [int]([System.Environment]::OSVersion.Version.Build)
    $osOk = ($osBuild -ge 17134)
    $psOk = ($PSVersionTable.PSVersion -ge [version]'5.1')
    $cap = Get-CompatCapability -Detailed

    $issues = New-Object System.Collections.Generic.List[string]
    if (-not $osOk) { [void]$issues.Add(("Windows build {0} is below minimum 17134 (1803)." -f $osBuild)) }
    if (-not $psOk) { [void]$issues.Add('PowerShell 5.1 or higher is required.') }

    $pathOk = $true
    if (-not [string]::IsNullOrWhiteSpace($GamePath)) {
        try {
            [void](Test-SafeGamePath -GamePath $GamePath -RequireWritable)
        }
        catch {
            $pathOk = $false
            [void]$issues.Add($_.Exception.Message)
        }
    }

    $compOk = $true
    if (-not [string]::IsNullOrWhiteSpace($Component)) {
        try {
            [void](Resolve-CompatTrack -Capability $cap -RequestedComponent $Component)
        }
        catch {
            $compOk = $false
            [void]$issues.Add($_.Exception.Message)
        }
    }

    return [PSCustomObject]@{
        PSTypeName       = 'DXVKManager.RequirementCheck'
        IsReady          = ($issues.Count -eq 0)
        OSBuild          = $osBuild
        PSVersion        = $PSVersionTable.PSVersion.ToString()
        VulkanPresent    = $cap.VulkanPresent
        VulkanApiVersion = $cap.VulkanApiVersionMax
        RecommendedTrack = $cap.RecommendedTrack
        PathWritable     = $pathOk
        ComponentReady   = $compOk
        Issues           = $issues.ToArray()
    }
}
