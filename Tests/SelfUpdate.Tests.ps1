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
                version = '0.0.4'
                url     = 'https://example.com/DXVKManager-0.0.4.zip'
                sha256  = ('a' * 64)
            }
        }

        $res = Update-DXVKManager -Check
        $res.UpdateAvailable | Should -Be $true
        $res.Updated | Should -Be $false
        $res.RemoteVersion | Should -Be '0.0.4'
    }

    It 'rejeita atualizacao com SHA256 invalido (exit 25) antes de extrair' {
        $fakeZip = Join-Path $TestDrive 'update.zip'
        Set-Content -LiteralPath $fakeZip -Value 'payload' -Encoding ASCII

        Mock -ModuleName DXVKManager Invoke-DownloadWithRetry {
            param($Uri, $OutFile, [switch]$AsJson)
            $null = $Uri
            if ($AsJson) {
                return [PSCustomObject]@{
                    version = '0.1.0'
                    url     = 'https://example.com/DXVKManager-0.1.0.zip'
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

    It 'bootstrap.ps1 e Update-DXVKManager.ps1 nao usam Copy-Item -LiteralPath com wildcard e bootstrap nao tem BOM' {
        $root = Split-Path -Path $PSScriptRoot -Parent
        $bootstrapPath = Join-Path -Path $root -ChildPath 'bootstrap.ps1'
        $updatePath = Join-Path -Path $root -ChildPath 'Public\Update-DXVKManager.ps1'

        $bootstrapRaw = Get-Content -LiteralPath $bootstrapPath -Raw -Encoding UTF8
        $updateRaw = Get-Content -LiteralPath $updatePath -Raw -Encoding UTF8

        $bootstrapRaw | Should -Not -Match 'Copy-Item\s+-LiteralPath.*\*'
        $updateRaw | Should -Not -Match 'Copy-Item\s+-LiteralPath.*\*'

        $bytes = [System.IO.File]::ReadAllBytes($bootstrapPath)
        (($bytes.Length -ge 3) -and ($bytes[0] -eq 0xEF) -and ($bytes[1] -eq 0xBB) -and ($bytes[2] -eq 0xBF)) | Should -Be $false

        $tokens = $null
        $parseErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseInput($bootstrapRaw, [ref]$tokens, [ref]$parseErrors)
        $parseErrors.Count | Should -Be 0
    }

    It 'bootstrap.ps1 desbloqueia arquivos e usa ExecutionPolicy Process sem alterar escopos persistentes nem maximizar console' {
        $root = Split-Path -Path $PSScriptRoot -Parent
        $bootstrapPath = Join-Path -Path $root -ChildPath 'bootstrap.ps1'
        $bootstrapRaw = Get-Content -LiteralPath $bootstrapPath -Raw -Encoding UTF8

        $bootstrapRaw | Should -Match 'Set-ExecutionPolicy\s+-Scope\s+Process\s+-ExecutionPolicy\s+Bypass'
        $bootstrapRaw | Should -Match 'Unblock-File'
        $bootstrapRaw | Should -Not -Match '-Scope\s+(CurrentUser|LocalMachine)'
        $bootstrapRaw | Should -Not -Match 'ShowWindow|ConsoleWindowV3'
    }
}
