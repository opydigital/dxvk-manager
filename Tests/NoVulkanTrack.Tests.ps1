BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'Rota Sem Vulkan e Gate de Licencas' {
    It 'retorna exit 30 para componente fechado nao redistribuivel (nglide) sem -LocalPackage' {
        InModuleScope DXVKManager {
            $catalog = Get-CompatDataFile -FileName 'components.json'
            $ng = $catalog.components | Where-Object { $_.id -eq 'nglide' } | Select-Object -First 1

            $err = $null
            try {
                Get-ComponentAsset -Component $ng
            }
            catch {
                $err = $_
            }
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 30
        }
    }

    It 'implanta apenas DLLs x32 nativas de dgVoodoo2 (ignorando arm64_chpe_x86 e Napalm) + dgVoodoo.conf' {
        $stage = Join-Path $TestDrive 'dgv_stage32'
        New-Item -ItemType Directory -Path (Join-Path $stage 'MS\x86'), (Join-Path $stage 'MS\x64'), (Join-Path $stage 'MS\arm64_chpe_x86'), (Join-Path $stage '3Dfx\x86'), (Join-Path $stage '3Dfx\x86\Napalm'), (Join-Path $stage '3Dfx\x64') -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $stage 'MS\x86\DDraw.dll') -Architecture 'x32' -SizeBytes 4096)
        [void](New-MockPEFile -Path (Join-Path $stage 'MS\x86\D3DImm.dll') -Architecture 'x32' -SizeBytes 4096)
        [void](New-MockPEFile -Path (Join-Path $stage 'MS\x86\D3D8.dll') -Architecture 'x32' -SizeBytes 4096)
        [void](New-MockPEFile -Path (Join-Path $stage 'MS\x86\D3D9.dll') -Architecture 'x32' -SizeBytes 4096)
        [void](New-MockPEFile -Path (Join-Path $stage '3Dfx\x86\Glide.dll') -Architecture 'x32' -SizeBytes 4096)
        [void](New-MockPEFile -Path (Join-Path $stage '3Dfx\x86\Glide2x.dll') -Architecture 'x32' -SizeBytes 4096)
        [void](New-MockPEFile -Path (Join-Path $stage '3Dfx\x86\Glide3x.dll') -Architecture 'x32' -SizeBytes 4096)
        [void](New-MockPEFile -Path (Join-Path $stage '3Dfx\x86\Napalm\Glide3x.dll') -Architecture 'x32' -SizeBytes 10240)
        [void](New-MockPEFile -Path (Join-Path $stage 'MS\arm64_chpe_x86\DDraw.dll') -Architecture 'x32' -SizeBytes 12288)
        [void](New-MockPEFile -Path (Join-Path $stage 'MS\x64\D3D9.dll') -Architecture 'x64' -SizeBytes 8192)
        [void](New-MockPEFile -Path (Join-Path $stage '3Dfx\x64\Glide.dll') -Architecture 'x64' -SizeBytes 8192)
        [void](New-MockPEFile -Path (Join-Path $stage 'dgVoodooCpl.exe') -Architecture 'x32')
        Set-Content -LiteralPath (Join-Path $stage 'dgVoodoo.conf') -Value '[General]' -Encoding ASCII
        $zipPkg = Join-Path $TestDrive 'dgvoodoo_test.zip'
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
        [System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $zipPkg)

        $x86DdrawSha = (Get-FileHash -LiteralPath (Join-Path $stage 'MS\x86\DDraw.dll') -Algorithm SHA256).Hash
        $x86Glide3Sha = (Get-FileHash -LiteralPath (Join-Path $stage '3Dfx\x86\Glide3x.dll') -Algorithm SHA256).Hash

        $game = Join-Path $TestDrive 'GameDgv32'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        $exe = New-MockPEFile -Path (Join-Path $game 'Old32.exe') -Architecture 'x32' -ImportedDlls @('ddraw.dll')

        $res = Install-CompatLayer -GamePath $game -ExePath $exe -Component 'dgvoodoo2' -LocalPackage $zipPkg -NonInteractive
        $res.Architecture | Should -Be 'x32'
        foreach ($dll in @('ddraw.dll', 'd3dimm.dll', 'd3d8.dll', 'd3d9.dll', 'glide.dll', 'glide2x.dll', 'glide3x.dll')) {
            (Test-Path (Join-Path $game $dll)) | Should -Be $true
        }
        (Get-FileHash -LiteralPath (Join-Path $game 'ddraw.dll') -Algorithm SHA256).Hash | Should -Be $x86DdrawSha
        (Get-FileHash -LiteralPath (Join-Path $game 'glide3x.dll') -Algorithm SHA256).Hash | Should -Be $x86Glide3Sha
        (Test-Path (Join-Path $game 'dgVoodoo.conf')) | Should -Be $true
        (Test-Path (Join-Path $game 'dgVoodooCpl.exe')) | Should -Be $false
    }

    It 'implanta apenas DLLs x64 nativas de dgVoodoo2 em binario 64-bit + dgVoodoo.conf' {
        $stage = Join-Path $TestDrive 'dgv_stage64'
        New-Item -ItemType Directory -Path (Join-Path $stage 'MS\x86'), (Join-Path $stage 'MS\x64'), (Join-Path $stage '3Dfx\x64') -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $stage 'MS\x86\DDraw.dll') -Architecture 'x32')
        [void](New-MockPEFile -Path (Join-Path $stage 'MS\x64\D3D9.dll') -Architecture 'x64' -SizeBytes 8192)
        [void](New-MockPEFile -Path (Join-Path $stage '3Dfx\x64\Glide.dll') -Architecture 'x64' -SizeBytes 8192)
        [void](New-MockPEFile -Path (Join-Path $stage '3Dfx\x64\Glide2x.dll') -Architecture 'x64' -SizeBytes 8192)
        [void](New-MockPEFile -Path (Join-Path $stage '3Dfx\x64\Glide3x.dll') -Architecture 'x64' -SizeBytes 8192)
        Set-Content -LiteralPath (Join-Path $stage 'dgVoodoo.conf') -Value '[General]' -Encoding ASCII
        $zipPkg = Join-Path $TestDrive 'dgvoodoo_test64.zip'
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
        [System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $zipPkg)

        $game = Join-Path $TestDrive 'GameDgv64'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        $exe = New-MockPEFile -Path (Join-Path $game 'Game64.exe') -Architecture 'x64' -ImportedDlls @('d3d9.dll')

        $res = Install-CompatLayer -GamePath $game -ExePath $exe -Component 'dgvoodoo2' -LocalPackage $zipPkg -NonInteractive
        $res.Architecture | Should -Be 'x64'
        foreach ($dll in @('d3d9.dll', 'glide.dll', 'glide2x.dll', 'glide3x.dll')) {
            $p = Join-Path $game $dll
            (Test-Path $p) | Should -Be $true
            InModuleScope DXVKManager -Parameters @{ DllPath = $p } {
                (Get-PEArchitecture -Path $DllPath).Architecture | Should -Be 'x64'
            }
        }
        foreach ($excluded in @('ddraw.dll', 'd3d8.dll', 'd3dimm.dll', 'dgVoodooCpl.exe')) {
            (Test-Path (Join-Path $game $excluded)) | Should -Be $false
        }
        (Test-Path (Join-Path $game 'dgVoodoo.conf')) | Should -Be $true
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
