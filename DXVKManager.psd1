@{
    RootModule           = 'DXVKManager.psm1'
    ModuleVersion        = '2.0.0'
    GUID                 = 'a8c9d4e1-7c32-4d15-9b4a-8824e1f20a01'
    Author               = 'opydigital'
    CompanyName          = 'opydigital'
    Copyright            = '(c) 2026 opydigital. MIT License.'
    Description          = 'DXVKManager v2.0 - Per-game Compat Stack Manager (Proton-like) for native Windows.'
    PowerShellVersion    = '5.1'
    FunctionsToExport    = @(
        'Find-CompatGameTarget',
        'Get-CompatCapability',
        'Get-CompatStack',
        'Get-CompatSlot',
        'Test-CompatRequirement',
        'Select-CompatAdapter',
        'Get-CompatComponent',
        'Get-CompatComponentRelease',
        'Install-CompatLayer',
        'Uninstall-CompatLayer',
        'Update-CompatComponent',
        'New-CompatConfig',
        'New-CompatLauncher',
        'Start-CompatGame',
        'Get-CompatQuirk',
        'Set-CompatQuirk',
        'Measure-CompatPerformance',
        'Update-DXVKManager',
        'Show-CompatMenu'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @(
        'Install-DXVK',
        'Uninstall-DXVK',
        'Update-DXVK',
        'Get-DXVKStatus',
        'Find-DXVKGameTarget',
        'Test-DXVKRequirement',
        'New-DXVKConfig',
        'Show-DXVKMenu',
        'Apply-CompatQuirk'
    )
    PrivateData          = @{
        PSData = @{
            Tags       = @('DXVK', 'VKD3D', 'Gaming', 'Compatibility', 'Windows', 'Vulkan')
            Prerelease = 'alpha.1'
            LicenseUri = 'https://github.com/opydigital/dxvk-manager/blob/main/LICENSE'
            ProjectUri = 'https://github.com/opydigital/dxvk-manager'
        }
    }
}
