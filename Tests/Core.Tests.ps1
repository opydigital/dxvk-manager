BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'Nucleo Privado (Caminhos, PE, Hash, Rede, Extracao)' {
    It 'aceita caminho relativo, com espacos e acentos em Test-SafeGamePath' {
        InModuleScope DXVKManager {
            $dir = Join-Path -Path $TestDrive -ChildPath 'Jogo Acao e Aventura'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            Push-Location $TestDrive
            try {
                $res = Test-SafeGamePath -GamePath '.\Jogo Acao e Aventura' -RequireWritable
                $res | Should -Be (Resolve-Path -LiteralPath $dir).ProviderPath
            }
            finally {
                Pop-Location
            }
        }
    }

    It 'bloqueia System32, SysWOW64, Windows e WinSxS' {
        InModuleScope DXVKManager {
            { Test-SafeGamePath -GamePath 'C:\Windows\System32' } | Should -Throw '*Protected*'
            { Test-SafeGamePath -GamePath 'C:\Windows\SysWOW64' } | Should -Throw '*Protected*'
            { Test-SafeGamePath -GamePath 'C:\Windows' } | Should -Throw '*Protected*'
            { Test-SafeGamePath -GamePath 'C:\Windows\WinSxS' } | Should -Throw '*Protected*'
        }
    }

    It 'identifica corretamente PE x32, x64, ARM64 e imports graficos' {
        InModuleScope DXVKManager {
            $p32 = New-MockPEFile -Path (Join-Path $TestDrive 'game32.exe') -Architecture 'x32' -ImportedDlls @('d3d9.dll')
            $p64 = New-MockPEFile -Path (Join-Path $TestDrive 'game64.exe') -Architecture 'x64' -ImportedDlls @('d3d11.dll', 'dxgi.dll')
            $pArm = New-MockPEFile -Path (Join-Path $TestDrive 'gameArm.exe') -Architecture 'ARM64'

            $r32 = Get-PEArchitecture -Path $p32 -IncludeImports
            $r64 = Get-PEArchitecture -Path $p64 -IncludeImports
            $rArm = Get-PEArchitecture -Path $pArm

            $r32.Architecture | Should -Be 'x32'
            $r32.DetectedGraphicApi | Should -Contain 'd3d9'
            $r64.Architecture | Should -Be 'x64'
            $r64.DetectedGraphicApi | Should -Contain 'd3d11'
            $rArm.Architecture | Should -Be 'ARM64'
        }
    }

    It 'falha com exit 25 quando hash SHA256 de pacote local e invalido' {
        InModuleScope DXVKManager {
            $pkg = Join-Path $TestDrive 'fake.zip'
            Set-Content -LiteralPath $pkg -Value 'conteudo' -Encoding ASCII
            $comp = [PSCustomObject]@{ id = 'dxvk'; redistributable = $true; sourceType = 'github-release'; sourceUrl = 'https://example.com' }

            $err = $null
            try {
                Get-ComponentAsset -Component $comp -LocalPackage $pkg -ExpectedSha256 ('0' * 64)
            }
            catch {
                $err = $_
            }
            $err | Should -Not -BeNullOrEmpty
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 25
        }
    }

    It 'falha com exit 26 em falha de rede apos retries' {
        InModuleScope DXVKManager {
            Mock Invoke-RestMethod { throw 'Timeout de rede' }
            $err = $null
            try {
                Invoke-DownloadWithRetry -Uri 'https://api.github.com/repos/doitsujin/dxvk/releases/latest' -AsJson -MaxRetries 1
            }
            catch {
                $err = $_
            }
            $err | Should -Not -BeNullOrEmpty
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 26
        }
    }

    It 'falha com exit 28 quando .tar.zst nao possui extractor disponivel' {
        InModuleScope DXVKManager {
            $zst = Join-Path $TestDrive 'sample.tar.zst'
            [System.IO.File]::WriteAllBytes($zst, [byte[]]@(0x28, 0xB5, 0x2F, 0xFD, 0x00, 0x00))
            Mock Get-Command { return $null }

            $err = $null
            try {
                Expand-CompatArchive -ArchivePath $zst -DestinationDir (Join-Path $TestDrive 'out_zst')
            }
            catch {
                $err = $_
            }
            $err | Should -Not -BeNullOrEmpty
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 28
        }
    }
}
