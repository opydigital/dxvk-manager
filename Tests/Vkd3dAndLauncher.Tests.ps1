BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'VKD3D-Proton, Validacao V03/V04 e Launcher Isolado' {
    It 'instala d3d12 e d3d12core via -LocalPackage e valida VKD3D_* sem alterar env da sessao' {
        Mock -ModuleName DXVKManager Get-CompatCapability {
            return [PSCustomObject]@{
                Gpus = @([PSCustomObject]@{ Index = 0; Name = 'AMD RX 7900'; VendorId = '1002'; DeviceId = '744C'; Vendor = 'AMD'; DriverVersion = '31.0'; DriverAgeDays = 10; Generation = 'RDNA3'; WindowsVulkanCeiling = '1.3'; KnownNotes = $null; IsIntegrated = $false })
                ActiveAdapter = [PSCustomObject]@{ Name = 'AMD RX 7900'; VendorId = '1002'; DeviceId = '744C'; DriverVersion = '31.0' }
                VulkanPresent = $true; VulkanApiVersionMax = '1.3.280'
                Extensions = @('VK_KHR_timeline_semaphore', 'VK_EXT_robustness2', 'VK_EXT_descriptor_indexing')
                RegisteredIcds = @(); IsSoftwareRasterizer = $false; IsHybrid = $false
                DriverAgeDays = 10; Warnings = @(); RecommendedTrack = 'modern'; TrackReason = 'ok'; ProbeSource = 'mock'
            }
        }

        $game = Join-Path $TestDrive 'GameD3D12'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        $exe = New-MockPEFile -Path (Join-Path $game 'Game12.exe') -Architecture 'x64' -ImportedDlls @('d3d12.dll')
        $pkg = New-MockZipPackage -ZipPath (Join-Path $TestDrive 'vkd3d.zip') -X32Dlls @('d3d12.dll', 'd3d12core.dll') -X64Dlls @('d3d12.dll', 'd3d12core.dll')

        $res = Install-CompatLayer -GamePath $game -ExePath $exe -Component 'vkd3d-proton' -LocalPackage $pkg -Env @{ VKD3D_CONFIG = 'dxr' } -NonInteractive
        $res.Architecture | Should -Be 'x64'
        (Test-Path (Join-Path $game 'd3d12.dll')) | Should -Be $true
        (Test-Path (Join-Path $game 'd3d12core.dll')) | Should -Be $true
        (Test-Path (Join-Path $game '.compat\launch.cmd')) | Should -Be $true
        (Test-Path (Join-Path $game '.compat\launch.ps1')) | Should -Be $true

        # Sessao PowerShell nao deve ter sido poluida
        $env:VKD3D_CONFIG | Should -BeNullOrEmpty

        $dry = Start-CompatGame -GamePath $game -ShowEnv
        $dry.DryRun | Should -Be $true
        $dry.Env['VKD3D_CONFIG'] | Should -Be 'dxr'
    }

    It 'valida opcoes de dxvk.conf contra o dxvk.conf do release (V03)' {
        InModuleScope DXVKManager {
            $relConf = Join-Path $TestDrive 'release_dxvk.conf'
            Set-Content -LiteralPath $relConf -Value "# dxvk.hud = fps`n# dxvk.numCompilerThreads = 0" -Encoding UTF8

            $res = Test-DxvkConfigOption -Settings @{ 'dxvk.hud' = 'fps'; 'dxvk.opcaoInexistente' = '1' } -ReleaseConfPath $relConf -WarningAction SilentlyContinue
            $res.Accepted.Contains('dxvk.hud') | Should -Be $true
            $res.Rejected | Should -Contain 'dxvk.opcaoInexistente'
        }
    }
}
