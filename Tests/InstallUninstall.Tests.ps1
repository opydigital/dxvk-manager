BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'Instalacao, Backup, Rollback e Remocao' {
    BeforeEach {
        Mock -ModuleName DXVKManager Get-CompatCapability {
            return [PSCustomObject]@{
                Gpus = @([PSCustomObject]@{ Index = 0; Name = 'AMD RX 6800'; VendorId = '1002'; DeviceId = '73BF'; Vendor = 'AMD'; DriverVersion = '31.0'; DriverAgeDays = 10; Generation = 'RDNA2'; WindowsVulkanCeiling = '1.3'; KnownNotes = $null; IsIntegrated = $false })
                ActiveAdapter = [PSCustomObject]@{ Name = 'AMD RX 6800'; VendorId = '1002'; DeviceId = '73BF'; DriverVersion = '31.0' }
                VulkanPresent = $true; VulkanApiVersionMax = '1.3.280'
                Extensions = @('VK_KHR_timeline_semaphore', 'VK_EXT_robustness2', 'VK_EXT_descriptor_indexing')
                RegisteredIcds = @(); IsSoftwareRasterizer = $false; IsHybrid = $false
                DriverAgeDays = 10; Warnings = @(); RecommendedTrack = 'modern'; TrackReason = 'ok'; ProbeSource = 'mock'
            }
        }
    }

    It 'instala DLL x32 com backup e restaura byte a byte na remocao idempotente' {
        $game = Join-Path $TestDrive 'Game32Install'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        $exe = New-MockPEFile -Path (Join-Path $game 'Game32.exe') -Architecture 'x32' -ImportedDlls @('d3d9.dll')
        $origD3d9 = Join-Path $game 'd3d9.dll'
        [void](New-MockPEFile -Path $origD3d9 -Architecture 'x32' -SizeBytes 8192)
        $origSha = (Get-FileHash -LiteralPath $origD3d9 -Algorithm SHA256).Hash

        $pkg = New-MockZipPackage -ZipPath (Join-Path $TestDrive 'dxvk-test.zip') -X32Dlls @('d3d9.dll') -X64Dlls @('d3d9.dll')

        $res = Install-CompatLayer -GamePath $game -ExePath $exe -Component 'dxvk' -LocalPackage $pkg -SlotConflict replace -NonInteractive
        $res.Architecture | Should -Be 'x32'
        $res.BackupsCount | Should -Be 1
        (Get-FileHash -LiteralPath $origD3d9 -Algorithm SHA256).Hash | Should -Not -Be $origSha

        $stack = Get-CompatStack -GamePath $game
        $stack.Installed | Should -Be $true

        $un1 = Uninstall-CompatLayer -GamePath $game -Purge -Force
        $un1.Status | Should -Be 'Uninstalled'
        (Get-FileHash -LiteralPath $origD3d9 -Algorithm SHA256).Hash | Should -Be $origSha
        (Test-Path (Join-Path $game '.compat')) | Should -Be $false

        # Segunda execucao idempotente
        $un2 = Uninstall-CompatLayer -GamePath $game -Force
        $un2.Status | Should -Be 'CleanedWithForce'
    }

    It 'remove logs, configs e caches de wrappers na remocao completa (-Purge) sem afetar arquivos do jogo' {
        $game = Join-Path $TestDrive 'GamePurgeArtifacts'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        $exe = New-MockPEFile -Path (Join-Path $game 'Game.exe') -Architecture 'x64' -ImportedDlls @('d3d11.dll')
        $origD3d11 = Join-Path $game 'd3d11.dll'
        [void](New-MockPEFile -Path $origD3d11 -Architecture 'x64' -SizeBytes 6144)
        $origSha = (Get-FileHash -LiteralPath $origD3d11 -Algorithm SHA256).Hash
        Set-Content -LiteralPath (Join-Path $game 'keep.txt') -Value 'original' -Encoding ASCII

        $pkg = New-MockZipPackage -ZipPath (Join-Path $TestDrive 'dxvk-purge.zip') -X64Dlls @('d3d11.dll')
        [void](Install-CompatLayer -GamePath $game -ExePath $exe -Component 'dxvk' -LocalPackage $pkg -SlotConflict replace -NonInteractive)

        $wrapperArtifacts = @(
            'dxvk.conf', 'OptiScaler.ini', 'OptiScaler.log',
            'Game_dxgi.log', 'Game.dxvk-cache', 'dxwrapper.ini', 'dxwrapper.log'
        )
        foreach ($wa in $wrapperArtifacts) {
            Set-Content -LiteralPath (Join-Path $game $wa) -Value 'artifact' -Encoding ASCII
        }

        $res = Uninstall-CompatLayer -GamePath $game -Purge -Force
        $res.Status | Should -Be 'Uninstalled'
        (Get-FileHash -LiteralPath $origD3d11 -Algorithm SHA256).Hash | Should -Be $origSha
        (Test-Path (Join-Path $game '.compat')) | Should -Be $false
        foreach ($wa in $wrapperArtifacts) {
            (Test-Path (Join-Path $game $wa)) | Should -Be $false
        }
        (Test-Path $exe) | Should -Be $true
        (Test-Path (Join-Path $game 'keep.txt')) | Should -Be $true
    }

    It 'faz rollback automatico completo se ocorrer falha no meio da copia' {
        $game = Join-Path $TestDrive 'GameRollback'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        $exe = New-MockPEFile -Path (Join-Path $game 'Game.exe') -Architecture 'x64' -ImportedDlls @('d3d11.dll')
        $origD3d11 = Join-Path $game 'd3d11.dll'
        [void](New-MockPEFile -Path $origD3d11 -Architecture 'x64')
        $origSha = (Get-FileHash -LiteralPath $origD3d11 -Algorithm SHA256).Hash

        $pkg = New-MockZipPackage -ZipPath (Join-Path $TestDrive 'dxvk-rb.zip') -X64Dlls @('d3d11.dll', 'dxgi.dll')

        Mock -ModuleName DXVKManager Copy-CompatFileAtomic {
            param($SourcePath, $DestinationPath)
            if ($DestinationPath -like '*dxgi.dll') {
                throw 'Falha simulada no meio da copia'
            }
            Copy-Item -LiteralPath $SourcePath -Destination $DestinationPath -Force
            return (Get-FileHash -LiteralPath $DestinationPath -Algorithm SHA256).Hash.ToLowerInvariant()
        }

        { Install-CompatLayer -GamePath $game -ExePath $exe -Component 'dxvk' -LocalPackage $pkg -SlotConflict replace -NonInteractive } | Should -Throw '*Falha simulada*'

        # d3d11.dll original restaurada e dxgi.dll nao deixada para tras
        (Get-FileHash -LiteralPath $origD3d11 -Algorithm SHA256).Hash | Should -Be $origSha
        (Test-Path (Join-Path $game 'dxgi.dll')) | Should -Be $false
    }

    It 'bloqueia instalacao quando anti-cheat e detectado sem -IAcceptBanRisk (exit 29)' {
        $game = Join-Path $TestDrive 'GameEAC'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        $exe = New-MockPEFile -Path (Join-Path $game 'Game.exe') -Architecture 'x64' -ImportedDlls @('d3d11.dll')
        Set-Content -LiteralPath (Join-Path $game 'EasyAntiCheat_x64.dll') -Value 'eac' -Encoding ASCII

        $err = $null
        try {
            Install-CompatLayer -GamePath $game -ExePath $exe -Component 'dxvk' -NonInteractive
        }
        catch {
            $err = $_
        }
        (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 29
    }
}
