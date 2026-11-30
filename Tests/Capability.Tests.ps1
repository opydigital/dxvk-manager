BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'Capability Probe e Gate Vulkan' {
    It 'bloqueia dxvk sem Vulkan e oferece rota novulkan (exit 24 se forcado)' {
        Mock -ModuleName DXVKManager Get-GpuIdentity {
            return @([PSCustomObject]@{
                Index = 0; Name = 'Intel(R) HD Graphics 4600'; VendorId = '8086'; DeviceId = '0412'
                Vendor = 'Intel'; DriverVersion = '20.19.15'; DriverAgeDays = 1200; Generation = 'Gen7.5'
                WindowsVulkanCeiling = 'none'; KnownNotes = 'Sem Vulkan no Windows'; IsIntegrated = $true
            })
        }
        Mock -ModuleName DXVKManager Get-VulkanCapability {
            return [PSCustomObject]@{
                VulkanPresent = $false; VulkanApiVersionMax = $null; Devices = @(); Extensions = @()
                RegisteredIcds = @(); IsSoftwareRasterizer = $false; ProbeSource = 'none'; ProbeError = $null
            }
        }

        $cap = Get-CompatCapability
        $cap.VulkanPresent | Should -Be $false
        $cap.RecommendedTrack | Should -Be 'novulkan'

        InModuleScope DXVKManager -Parameters @{ Cap = $cap } {
            $err = $null
            try { Resolve-CompatTrack -Capability $Cap -RequestedComponent 'dxvk' } catch { $err = $_ }
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 24
        }
    }

    It 'Vulkan 1.1 permite somente dxvk-legacy e bloqueia dxvk 2.x/3.x' {
        InModuleScope DXVKManager {
            $cap11 = [PSCustomObject]@{
                VulkanPresent = $true; VulkanApiVersionMax = '1.1.126'; Extensions = @()
            }
            $tr = Resolve-CompatTrack -Capability $cap11 -RequestedComponent 'dxvk-legacy'
            $tr.Track | Should -Be 'legacy'

            $err = $null
            try { Resolve-CompatTrack -Capability $cap11 -RequestedComponent 'dxvk' } catch { $err = $_ }
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 24
        }
    }

    It 'Vulkan 1.3 sem extensoes exigidas bloqueia componente com motivo' {
        Mock -ModuleName DXVKManager Get-CompatDataFile {
            return [PSCustomObject]@{
                components = @(
                    [PSCustomObject]@{
                        id        = 'mock-vk13-ext'
                        targetApi = 'vulkan'
                        requires  = [PSCustomObject]@{
                            vulkanMinVersion = '1.3.0'
                            vulkanExtensions = @('VK_KHR_timeline_semaphore', 'VK_EXT_robustness2')
                        }
                    }
                )
            }
        }
        InModuleScope DXVKManager {
            $capNoExt = [PSCustomObject]@{
                VulkanPresent = $true; VulkanApiVersionMax = '1.3.250'; Extensions = @('VK_KHR_swapchain')
            }
            $err = $null
            try { Resolve-CompatTrack -Capability $capNoExt -RequestedComponent 'mock-vk13-ext' } catch { $err = $_ }
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 24
            $err.Exception.Message | Should -Match 'missing Vulkan extensions'
        }
    }

    It 'sinaliza ICD de software e sistema hibrido' {
        Mock -ModuleName DXVKManager Get-GpuIdentity {
            return @(
                [PSCustomObject]@{ Index = 0; Name = 'Intel UHD 630'; VendorId = '8086'; DeviceId = '3E92'; Vendor = 'Intel'; DriverVersion = '31.0'; DriverAgeDays = 10; Generation = 'Gen9.5'; WindowsVulkanCeiling = '1.3'; KnownNotes = $null; IsIntegrated = $true },
                [PSCustomObject]@{ Index = 1; Name = 'NVIDIA RTX 3080'; VendorId = '10DE'; DeviceId = '2206'; Vendor = 'NVIDIA'; DriverVersion = '555.0'; DriverAgeDays = 10; Generation = 'Ampere'; WindowsVulkanCeiling = '1.3'; KnownNotes = $null; IsIntegrated = $false }
            )
        }
        Mock -ModuleName DXVKManager Get-VulkanCapability {
            return [PSCustomObject]@{
                VulkanPresent = $true; VulkanApiVersionMax = '1.3.280'; Devices = @(); Extensions = @()
                RegisteredIcds = @('lavapipe_icd.json'); IsSoftwareRasterizer = $true; ProbeSource = 'vulkan-1.dll'; ProbeError = $null
            }
        }

        $cap = Get-CompatCapability
        $cap.IsHybrid | Should -Be $true
        $cap.IsSoftwareRasterizer | Should -Be $true
        ($cap.Warnings -join ' ') | Should -Match 'software'

        $sel = Select-CompatAdapter -Gpu 1
        $sel.Name | Should -Be 'NVIDIA RTX 3080'
    }

    It 'rejeita arquitetura ARM64 com exit 23' {
        InModuleScope DXVKManager {
            $cap = [PSCustomObject]@{ VulkanPresent = $true; VulkanApiVersionMax = '1.3.0'; Extensions = @() }
            $err = $null
            try { Resolve-CompatTrack -Capability $cap -Architecture 'ARM64' } catch { $err = $_ }
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 23
        }
    }
}
