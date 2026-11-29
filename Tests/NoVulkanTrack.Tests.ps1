BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'Rota Sem Vulkan e Gate de Licencas' {
    It 'retorna exit 30 para componente fechado nao redistribuivel (dgvoodoo2) sem -LocalPackage' {
        InModuleScope DXVKManager {
            $catalog = Get-CompatDataFile -FileName 'components.json'
            $dg = $catalog.components | Where-Object { $_.id -eq 'dgvoodoo2' } | Select-Object -First 1

            $err = $null
            try {
                Get-ComponentAsset -Component $dg
            }
            catch {
                $err = $_
            }
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 30
        }
    }

    It 'permite instalar rota novulkan (ddrawcompat) com -LocalPackage em GPU sem Vulkan' {
        Mock -ModuleName DXVKManager Get-CompatCapability {
            return [PSCustomObject]@{
                Gpus = @([PSCustomObject]@{ Index = 0; Name = 'Intel HD 4600'; VendorId = '8086'; DeviceId = '0412'; Vendor = 'Intel'; DriverVersion = '20.19'; DriverAgeDays = 900; Generation = 'Gen7.5'; WindowsVulkanCeiling = 'none'; KnownNotes = 'Sem Vulkan'; IsIntegrated = $true })
                ActiveAdapter = [PSCustomObject]@{ Name = 'Intel HD 4600'; VendorId = '8086'; DeviceId = '0412'; DriverVersion = '20.19' }
                VulkanPresent = $false; VulkanApiVersionMax = $null; Extensions = @()
                RegisteredIcds = @(); IsSoftwareRasterizer = $false; IsHybrid = $false
                DriverAgeDays = 900; Warnings = @('Sem Vulkan'); RecommendedTrack = 'novulkan'; TrackReason = 'Sem Vulkan'; ProbeSource = 'none'
            }
        }

        $game = Join-Path $TestDrive 'GameNoVk'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        $exe = New-MockPEFile -Path (Join-Path $game 'OldGame.exe') -Architecture 'x32' -ImportedDlls @('ddraw.dll')
        $pkg = New-MockZipPackage -ZipPath (Join-Path $TestDrive 'ddrawcompat.zip') -X32Dlls @('ddraw.dll') -X64Dlls @()

        $res = Install-CompatLayer -GamePath $game -ExePath $exe -Component 'ddrawcompat' -LocalPackage $pkg -NonInteractive
        $res.Track | Should -Be 'novulkan'
        (Test-Path (Join-Path $game 'ddraw.dll')) | Should -Be $true
    }
}
