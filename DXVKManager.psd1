@{
    RootModule           = 'DXVKManager.psm1'
    ModuleVersion        = '0.0.3'
    GUID                 = 'a8c9d4e1-7c32-4d15-9b4a-8824e1f20a01'
    Author               = 'opydigital'
    CompanyName          = 'opydigital'
    Copyright            = '(c) 2026 opydigital. MIT License.'
    Description          = 'DXVKManager - Per-game Windows compatibility & upscaling manager (DXVK, DXWrapper DX1-7, OptiScaler FSR4/XeSS/DLSS + FrameGen, Combined DXVK+OptiScaler mode, and native WPF GUI).'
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
        'Show-CompatMenu',
        'Show-CompatGui'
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
        'Show-DXVKGui',
        'Apply-CompatQuirk'
    )
    PrivateData          = @{
        PSData = @{
            Tags       = @('DXVK', 'DXWrapper', 'OptiScaler', 'FSR', 'XeSS', 'DLSS', 'Gaming', 'Compatibility', 'Windows', 'Vulkan')
            LicenseUri = 'https://github.com/opydigital/dxvk-manager/blob/main/LICENSE'
            ProjectUri = 'https://github.com/opydigital/dxvk-manager'
        }
    }
}
