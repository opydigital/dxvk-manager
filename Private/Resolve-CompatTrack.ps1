function Resolve-CompatTrack {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        $Capability,

        [Parameter()]
        [string]$RequestedComponent,

        [Parameter()]
        [string]$RequestedTrack = 'auto',

        [Parameter()]
        [string]$Architecture = 'x64'
    )

    if ($Architecture -eq 'ARM64') {
        Invoke-CompatFailure -ExitCode 23 -Message 'ARM64 architecture is not supported by compatibility layers.'
    }

    $vulkanPresent = [bool]$Capability.VulkanPresent
    $vkVer = $null
    if ($Capability.VulkanApiVersionMax) {
        try { $vkVer = [version]$Capability.VulkanApiVersionMax } catch { $vkVer = $null }
    }

    $track = 'novulkan'
    $reason = ''
    if (-not $vulkanPresent -or $null -eq $vkVer) {
        $track = 'novulkan'
        $reason = 'No functional Vulkan ICD detected on system; DXVK and VKD3D-Proton require a Vulkan driver.'
    }
    elseif ($vkVer -ge [version]'1.3.0') {
        $track = 'modern'
        $reason = ("Vulkan {0} available; modern track enabled." -f $vkVer)
    }
    elseif ($vkVer -ge [version]'1.1.0') {
        $track = 'legacy'
        $reason = ("Vulkan {0} (< 1.3) available; only dxvk-legacy (1.10.3) and d8vk are supported." -f $vkVer)
    }
    else {
        $track = 'novulkan'
        $reason = ("Vulkan {0} insufficient (< 1.1); using non-Vulkan track." -f $vkVer)
    }

    if ($RequestedTrack -and $RequestedTrack -ne 'auto') {
        if ($RequestedTrack -in @('modern', 'legacy') -and $track -eq 'novulkan') {
            Invoke-CompatFailure -ExitCode 24 -Message ("Track '{0}' requires Vulkan, but: {1}" -f $RequestedTrack, $reason)
        }
        if ($RequestedTrack -eq 'modern' -and $track -eq 'legacy') {
            Invoke-CompatFailure -ExitCode 24 -Message ("Track 'modern' requires Vulkan 1.3+, but system provides only {0}." -f $vkVer)
        }
        $track = $RequestedTrack
    }

    if ($RequestedComponent) {
        $catalog = Get-CompatDataFile -FileName 'components.json'
        $comp = $catalog.components | Where-Object { $_.id -eq $RequestedComponent } | Select-Object -First 1
        if ($comp -and $comp.targetApi -eq 'vulkan') {
            if (-not $vulkanPresent -or $null -eq $vkVer) {
                Invoke-CompatFailure -ExitCode 24 -Message ("Component '{0}' blocked: {1} Use a non-Vulkan route (wined3d-win, dgvoodoo2, ddrawcompat, or cnc-ddraw)." -f $RequestedComponent, $reason)
            }
            if ($comp.requires -and $comp.requires.vulkanMinVersion) {
                $minReq = [version]$comp.requires.vulkanMinVersion
                if ($vkVer -lt $minReq) {
                    Invoke-CompatFailure -ExitCode 24 -Message ("Component '{0}' requires Vulkan {1}, but system has only {2}." -f $RequestedComponent, $minReq, $vkVer)
                }
            }
            if ($comp.requires -and $comp.requires.vulkanExtensions -and $comp.requires.vulkanExtensions.Count -gt 0) {
                $missingExts = @()
                foreach ($reqExt in $comp.requires.vulkanExtensions) {
                    if ($Capability.Extensions -notcontains $reqExt) {
                        $missingExts += $reqExt
                    }
                }
                if ($missingExts.Count -gt 0) {
                    Invoke-CompatFailure -ExitCode 24 -Message ("Component '{0}' blocked due to missing Vulkan extensions: {1}." -f $RequestedComponent, ($missingExts -join ', '))
                }
            }
        }
    }

    return [PSCustomObject]@{
        Track  = $track
        Reason = $reason
    }
}
