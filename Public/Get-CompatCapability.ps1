function Get-CompatCapability {
    <#
    .SYNOPSIS
        Coleta capacidades de GPU, driver e suporte Vulkan do sistema.
    .DESCRIPTION
        Executa Win32_VideoController, cruza PCI IDs com Data\gpu-db.json,
        consulta ICDs Vulkan no registro e executa probe P/Invoke em vulkan-1.dll.
    .EXAMPLE
        Get-CompatCapability
    .EXAMPLE
        Get-CompatCapability -Detailed
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [switch]$Detailed
    )

    $gpus = Get-GpuIdentity
    $vk = Get-VulkanCapability
    $warnings = New-Object System.Collections.Generic.List[string]

    $vendors = @($gpus | Where-Object { $_.Vendor -ne 'Unknown' } | Select-Object -ExpandProperty Vendor -Unique)
    $isHybrid = ($gpus.Count -gt 1 -and $vendors.Count -gt 1)

    $activeAdapter = $gpus | Where-Object { -not $_.IsIntegrated } | Select-Object -First 1
    if (-not $activeAdapter) {
        $activeAdapter = $gpus | Select-Object -First 1
    }

    if (-not $vk.VulkanPresent) {
        [void]$warnings.Add('No functional Vulkan ICD detected; DXVK and VKD3D-Proton are blocked (use non-Vulkan track).')
    }
    elseif ($vk.IsSoftwareRasterizer) {
        [void]$warnings.Add('Software Vulkan ICD detected (SwiftShader/Lavapipe); performance will be very low (CPU rendering).')
    }

    if ($activeAdapter -and $activeAdapter.DriverAgeDays -and $activeAdapter.DriverAgeDays -gt 365) {
        [void]$warnings.Add(("GPU driver for '{0}' is {1} days old; consider updating if issues occur." -f $activeAdapter.Name, $activeAdapter.DriverAgeDays))
    }

    if ($activeAdapter -and $activeAdapter.KnownNotes) {
        [void]$warnings.Add($activeAdapter.KnownNotes)
    }

    $tmpCap = [PSCustomObject]@{
        VulkanPresent       = $vk.VulkanPresent
        VulkanApiVersionMax = $vk.VulkanApiVersionMax
        Extensions          = $vk.Extensions
    }
    $trackInfo = Resolve-CompatTrack -Capability $tmpCap

    $report = [PSCustomObject]@{
        PSTypeName           = 'DXVKManager.CapabilityReport'
        Gpus                 = $gpus
        ActiveAdapter        = $activeAdapter
        VulkanPresent        = $vk.VulkanPresent
        VulkanApiVersionMax  = $vk.VulkanApiVersionMax
        Extensions           = if ($Detailed) { $vk.Extensions } else { @($vk.Extensions | Select-Object -First 10) }
        AllExtensionsCount   = $vk.Extensions.Count
        RegisteredIcds       = $vk.RegisteredIcds
        IsSoftwareRasterizer = $vk.IsSoftwareRasterizer
        IsHybrid             = $isHybrid
        DriverAgeDays        = if ($activeAdapter) { $activeAdapter.DriverAgeDays } else { $null }
        Warnings             = $warnings.ToArray()
        RecommendedTrack     = $trackInfo.Track
        TrackReason          = $trackInfo.Reason
        ProbeSource          = $vk.ProbeSource
    }

    return $report
}
