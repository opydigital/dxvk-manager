BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $script:RepoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $script:RepoRoot -ChildPath 'DXVKManager.psd1') -Force
    Import-Module PSScriptAnalyzer -ErrorAction Stop
}

Describe 'Qualidade, PSScriptAnalyzer, BOM UTF-8 e Compatibilidade PS 5.1' {
    It 'passa no PSScriptAnalyzer sem erros ou warnings' {
        $issues = Invoke-ScriptAnalyzer -Path $script:RepoRoot -Recurse -Severity Error, Warning
        if ($issues) {
            $issues | Format-Table ScriptName, Line, RuleName, Message -AutoSize | Out-String | Write-Warning
        }
        @($issues).Count | Should -Be 0
    }

    It 'exporta todas as funcoes publicas com verbos aprovados e Comment-Based Help' {
        $approved = (Get-Verb).Verb
        $cmds = Get-Command -Module DXVKManager -CommandType Function
        $cmds.Count | Should -Be 20
        foreach ($c in $cmds) {
            $verb = $c.Name.Split('-')[0]
            $approved | Should -Contain $verb
            $help = Get-Help $c.Name
            $help.Examples | Should -Not -BeNullOrEmpty
        }
    }

    It 'todos os arquivos .ps1/.psm1/.psd1 possuem UTF-8 com BOM (exceto bootstrap.ps1 sem BOM para irm | iex)' {
        $files = Get-ChildItem -LiteralPath $script:RepoRoot -Recurse -File | Where-Object { $_.Extension -in @('.ps1', '.psm1', '.psd1') }
        foreach ($f in $files) {
            $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
            $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
            if ($f.Name -eq 'bootstrap.ps1') {
                $hasBom | Should -Be $false -Because 'bootstrap.ps1 deve ser UTF-8 sem BOM para funcionar com irm | iex no PS 5.1'
                { [scriptblock]::Create(([System.IO.File]::ReadAllText($f.FullName))) } | Should -Not -Throw
            }
            else {
                $hasBom | Should -Be $true -Because ("Arquivo '{0}' deve estar em UTF-8 com BOM" -f $f.FullName)
            }
        }
    }
}
