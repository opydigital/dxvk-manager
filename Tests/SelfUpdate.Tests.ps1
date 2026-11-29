BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'Autoatualizacao via Manifesto SHA256' {
    It 'Update-DXVKManager -Check compara versoes sem alterar arquivos' {
        Mock -ModuleName DXVKManager Invoke-DownloadWithRetry {
            return [PSCustomObject]@{
                version = '2.1.0'
                url     = 'https://example.com/DXVKManager-2.1.0.zip'
                sha256  = ('a' * 64)
            }
        }

        $res = Update-DXVKManager -Check
        $res.UpdateAvailable | Should -Be $true
        $res.Updated | Should -Be $false
        $res.RemoteVersion | Should -Be '2.1.0'
    }

    It 'rejeita atualizacao com SHA256 invalido (exit 25) antes de extrair' {
        $fakeZip = Join-Path $TestDrive 'update.zip'
        Set-Content -LiteralPath $fakeZip -Value 'payload' -Encoding ASCII

        Mock -ModuleName DXVKManager Invoke-DownloadWithRetry {
            param($Uri, $OutFile, [switch]$AsJson)
            $null = $Uri
            if ($AsJson) {
                return [PSCustomObject]@{
                    version = '2.9.0'
                    url     = 'https://example.com/DXVKManager-2.9.0.zip'
                    sha256  = ('f' * 64)
                }
            }
            Copy-Item -LiteralPath $fakeZip -Destination $OutFile -Force
            return $OutFile
        }

        $err = $null
        try {
            Update-DXVKManager -Confirm:$false
        }
        catch {
            $err = $_
        }
        $err | Should -Not -BeNullOrEmpty
        (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 25
    }
}
