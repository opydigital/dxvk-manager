BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'DXWrapper (DirectX 1-7), Validacao V03 e Launcher Isolado' {
    It 'instala ddraw, dxwrapper e dxwrapper.ini via -LocalPackage e isola env do launcher' {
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

        $game = Join-Path $TestDrive 'GameDX7'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        $exe = New-MockPEFile -Path (Join-Path $game 'GameDX7.exe') -Architecture 'x32' -ImportedDlls @('ddraw.dll')

        $pkgStage = Join-Path $TestDrive 'dxw_stage'
        New-Item -ItemType Directory -Path $pkgStage -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $pkgStage 'ddraw.dll') -Architecture 'x32')
        [void](New-MockPEFile -Path (Join-Path $pkgStage 'dxwrapper.dll') -Architecture 'x32')
        Set-Content -LiteralPath (Join-Path $pkgStage 'dxwrapper.ini') -Value "[Compatibility]`r`nDd7to9 = 1" -Encoding ASCII
        $pkg = Join-Path $TestDrive 'dx7.games.zip'
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
        [System.IO.Compression.ZipFile]::CreateFromDirectory($pkgStage, $pkg)

        $res = Install-CompatLayer -GamePath $game -ExePath $exe -Component 'dxwrapper' -LocalPackage $pkg -Env @{ DXVK_HUD = 'fps' } -NonInteractive
        $res.Architecture | Should -Be 'x32'
        (Test-Path (Join-Path $game 'ddraw.dll')) | Should -Be $true
        (Test-Path (Join-Path $game 'dxwrapper.dll')) | Should -Be $true
        (Test-Path (Join-Path $game 'dxwrapper.ini')) | Should -Be $true
        (Get-Content (Join-Path $game 'dxwrapper.ini') -Raw) | Should -Match 'Dd7to9\s*=\s*1'
        (Test-Path (Join-Path $game '.compat\launch.cmd')) | Should -Be $true
        (Test-Path (Join-Path $game '.compat\launch.ps1')) | Should -Be $true

        # Sessao PowerShell nao deve ter sido poluida
        $env:DXVK_HUD | Should -BeNullOrEmpty

        $dry = Start-CompatGame -GamePath $game -ShowEnv
        $dry.DryRun | Should -Be $true
        $dry.Env['DXVK_HUD'] | Should -Be 'fps'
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