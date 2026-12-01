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

    It 'isola cache de pacotes por componente e tag e baixa nova versao mesmo quando o asset tem nome fixo' {
        InModuleScope DXVKManager {
            $mockUserRoot = Join-Path $TestDrive 'pkgcache_root'
            Mock Get-CompatUserRoot { return $mockUserRoot }.GetNewClosure()

            $comp = [PSCustomObject]@{
                id                      = 'cnc-ddraw'
                repo                    = 'FunkyFr3sh/cnc-ddraw'
                sourceType              = 'github-release'
                redistributable         = $true
                tagFilter               = $null
                allowPrereleaseFallback = $false
                assetPattern            = '^cnc-ddraw\.zip$'
                sourceUrl               = 'https://github.com/FunkyFr3sh/cnc-ddraw'
            }

            $script:currentMockTag = 'v7.1.0.0'
            $script:mockDownloadCount = 0
            Mock Invoke-DownloadWithRetry {
                param($Uri, $OutFile, [switch]$AsJson)
                $null = $Uri
                if ($AsJson) {
                    return [PSCustomObject]@{
                        tag_name = $script:currentMockTag
                        assets   = @(
                            [PSCustomObject]@{
                                name                 = 'cnc-ddraw.zip'
                                browser_download_url = ('https://example.com/{0}/cnc-ddraw.zip' -f $script:currentMockTag)
                                digest               = $null
                            }
                        )
                    }
                }
                $script:mockDownloadCount++
                Set-Content -LiteralPath $OutFile -Value ('payload-' + $script:currentMockTag) -Encoding ASCII
                return $OutFile
            }

            $r1 = Get-ComponentAsset -Component $comp
            $r1.Version | Should -Be 'v7.1.0.0'
            $r1.ArchivePath | Should -Match ([regex]::Escape((Join-Path 'cnc-ddraw' 'v7.1.0.0')))
            (Get-Content -LiteralPath $r1.ArchivePath -Raw).Trim() | Should -Be 'payload-v7.1.0.0'

            $script:currentMockTag = 'v7.2.0.0'
            $r2 = Get-ComponentAsset -Component $comp -BypassCache
            $r2.Version | Should -Be 'v7.2.0.0'
            $r2.ArchivePath | Should -Match ([regex]::Escape((Join-Path 'cnc-ddraw' 'v7.2.0.0')))
            (Get-Content -LiteralPath $r2.ArchivePath -Raw).Trim() | Should -Be 'payload-v7.2.0.0'
            $script:mockDownloadCount | Should -Be 2
        }
    }

    It 'Invoke-DownloadWithRetry -BypassCache ignora cache JSON fresco e reconsulta endpoint' {
        InModuleScope DXVKManager {
            $mockUserRoot = Join-Path $TestDrive 'apicache_root'
            Mock Get-CompatUserRoot { return $mockUserRoot }.GetNewClosure()

            $script:apiCalls = 0
            Mock Invoke-RestMethod {
                $script:apiCalls++
                return [PSCustomObject]@{ tag_name = ('v1.0.' + $script:apiCalls) }
            }

            $uri = 'https://api.github.com/repos/example/repo/releases/latest'
            $first = Invoke-DownloadWithRetry -Uri $uri -AsJson -CacheKey 'test_bypass' -CacheTtlMinutes 30
            $cached = Invoke-DownloadWithRetry -Uri $uri -AsJson -CacheKey 'test_bypass' -CacheTtlMinutes 30
            $fresh = Invoke-DownloadWithRetry -Uri $uri -AsJson -CacheKey 'test_bypass' -CacheTtlMinutes 30 -BypassCache

            $first.tag_name | Should -Be 'v1.0.1'
            $cached.tag_name | Should -Be 'v1.0.1'
            $fresh.tag_name | Should -Be 'v1.0.2'
            $script:apiCalls | Should -Be 2
        }
    }

    It 'Get-CompatComponentRelease resolve tagFilter (dxvk-legacy) diretamente via releases/tags' {
        Mock -ModuleName DXVKManager Invoke-DownloadWithRetry {
            param($Uri, [switch]$AsJson)
            $null = $AsJson
            $Uri | Should -Match 'releases/tags/v1\.10\.3$'
            return [PSCustomObject]@{
                tag_name     = 'v1.10.3'
                name         = 'Version 1.10.3'
                prerelease   = $false
                published_at = '2022-08-13T00:00:00Z'
                html_url     = 'https://github.com/doitsujin/dxvk/releases/tag/v1.10.3'
                assets       = @([PSCustomObject]@{ name = 'dxvk-1.10.3.tar.gz' })
            }
        }

        $rels = Get-CompatComponentRelease -Component 'dxvk-legacy'
        $rels.Count | Should -Be 1
        $rels[0].TagName | Should -Be 'v1.10.3'
    }
}
