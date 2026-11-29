$script:ModuleRoot = $PSScriptRoot
$script:ModuleVersion = '0.0.2'
$script:ModulePrerelease = $null
$script:CompatLanguage = 'en-us'
$script:RepoBaseUrl = 'https://raw.githubusercontent.com/opydigital/dxvk-manager/main'
$script:LastCompatExitCode = 0

$privateFiles = Get-ChildItem -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue | Sort-Object Name
foreach ($file in $privateFiles) {
    . $file.FullName
}

$publicFiles = Get-ChildItem -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue | Sort-Object Name
foreach ($file in $publicFiles) {
    . $file.FullName
}

# Aliases preservados da v1.1 e compatibilidade
Set-Alias -Name 'Install-DXVK' -Value 'Install-CompatLayer'
Set-Alias -Name 'Uninstall-DXVK' -Value 'Uninstall-CompatLayer'
Set-Alias -Name 'Update-DXVK' -Value 'Update-CompatComponent'
Set-Alias -Name 'Get-DXVKStatus' -Value 'Get-CompatStack'
Set-Alias -Name 'Find-DXVKGameTarget' -Value 'Find-CompatGameTarget'
Set-Alias -Name 'Test-DXVKRequirement' -Value 'Test-CompatRequirement'
Set-Alias -Name 'New-DXVKConfig' -Value 'New-CompatConfig'
Set-Alias -Name 'Show-DXVKMenu' -Value 'Show-CompatMenu'
Set-Alias -Name 'Show-DXVKGui' -Value 'Show-CompatGui'
Set-Alias -Name 'Apply-CompatQuirk' -Value 'Set-CompatQuirk'

$exportedFunctions = @(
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

$exportedAliases = @(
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

Export-ModuleMember -Function $exportedFunctions -Alias $exportedAliases
