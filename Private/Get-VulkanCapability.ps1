function Get-VulkanRegistryIcd {
    [CmdletBinding()]
    param()

    $icds = @()
    $regPaths = @(
        'HKLM:\SOFTWARE\Khronos\Vulkan\Drivers',
        'HKLM:\SOFTWARE\WOW6432Node\Khronos\Vulkan\Drivers'
    )

    foreach ($rp in $regPaths) {
        if (Test-Path -LiteralPath $rp) {
            try {
                $props = Get-ItemProperty -LiteralPath $rp -ErrorAction SilentlyContinue
                foreach ($p in $props.PSObject.Properties) {
                    if ($p.Name -match '^PS(Path|ParentPath|ChildName|Drive|Provider)$') { continue }
                    if ([int]$p.Value -eq 0) {
                        $icds += $p.Name
                    }
                }
            }
            catch {
                Write-Verbose ("Falha ao ler ICDs Vulkan em '{0}'." -f $rp)
            }
        }
    }

    if ($env:VK_DRIVER_FILES) {
        $icds += ($env:VK_DRIVER_FILES -split ';')
    }
    elseif ($env:VK_ICD_FILENAMES) {
        $icds += ($env:VK_ICD_FILENAMES -split ';')
    }

    return @($icds | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
}

function Get-VulkanCapability {
    [CmdletBinding()]
    param()

    $icds = Get-VulkanRegistryIcd
    $probe = Invoke-VulkanNativeProbe

    $maxVer = $null
    $allExts = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $isSoftware = $false

    foreach ($dev in $probe.Devices) {
        if ($dev.ApiVersion) {
            $v = [version]$dev.ApiVersion
            if ($null -eq $maxVer -or $v -gt $maxVer) {
                $maxVer = $v
            }
        }
        if ($dev.DeviceType -eq 4 -or $dev.DeviceName -match 'SwiftShader|llvmpipe|lavapipe') {
            $isSoftware = $true
        }
        foreach ($e in $dev.Extensions) {
            [void]$allExts.Add($e)
        }
    }

    if (-not $maxVer -and $probe.InstanceApi) {
        try { $maxVer = [version]$probe.InstanceApi } catch { $maxVer = $null }
    }

    foreach ($icd in $icds) {
        if ($icd -match 'swiftshader|lvp|lavapipe') {
            $isSoftware = $true
        }
    }

    return [PSCustomObject]@{
        VulkanPresent        = [bool]$probe.VulkanPresent
        VulkanApiVersionMax  = if ($maxVer) { $maxVer.ToString() } else { $null }
        Devices              = @($probe.Devices)
        Extensions           = @($allExts)
        RegisteredIcds       = $icds
        IsSoftwareRasterizer = $isSoftware
        ProbeSource          = $probe.Source
        ProbeError           = $probe.Error
    }
}
