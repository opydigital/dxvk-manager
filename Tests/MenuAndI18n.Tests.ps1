BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
}

Describe 'Menu Interativo e i18n (en-us default / pt-br / es-es)' {
    It 'usa en-us como idioma padrao e alterna para pt-br e es-es via Set-CompatLanguage' {
        InModuleScope DXVKManager {
            (Get-CompatLanguage) | Should -Be 'en-us'
            (Get-CompatText -Key 'menu_opt_1') | Should -Match 'Select game folder'

            [void](Set-CompatLanguage -Language 'pt-br')
            (Get-CompatLanguage) | Should -Be 'pt-br'
            (Get-CompatText -Key 'menu_opt_1') | Should -Match 'Selecionar pasta do jogo'

            [void](Set-CompatLanguage -Language 'es-es')
            (Get-CompatLanguage) | Should -Be 'es-es'
            (Get-CompatText -Key 'menu_opt_1') | Should -Match 'Seleccionar carpeta del juego'

            # Restaurar padrao
            [void](Set-CompatLanguage -Language 'en-us')
        }
    }

    It 'Select-CompatLanguagePrompt retorna en-us no Enter, pt-br na opcao 2 e es-es na opcao 3' {
        InModuleScope DXVKManager {
            Mock Read-Host { return '' }
            (Select-CompatLanguagePrompt) | Should -Be 'en-us'

            Mock Read-Host { return '2' }
            (Select-CompatLanguagePrompt) | Should -Be 'pt-br'

            Mock Read-Host { return '3' }
            (Select-CompatLanguagePrompt) | Should -Be 'es-es'

            [void](Set-CompatLanguage -Language 'en-us')
        }
    }

    It 'mantem 100 por cento de paridade de chaves entre en-us, pt-br e es-es' {
        $root = Split-Path -Path $PSScriptRoot -Parent
        $i18nDir = Join-Path -Path (Join-Path -Path $root -ChildPath 'Data') -ChildPath 'i18n'
        $en = (Get-Content -LiteralPath (Join-Path -Path $i18nDir -ChildPath 'en-us.json') -Raw -Encoding UTF8 | ConvertFrom-Json).strings
        $pt = (Get-Content -LiteralPath (Join-Path -Path $i18nDir -ChildPath 'pt-br.json') -Raw -Encoding UTF8 | ConvertFrom-Json).strings
        $es = (Get-Content -LiteralPath (Join-Path -Path $i18nDir -ChildPath 'es-es.json') -Raw -Encoding UTF8 | ConvertFrom-Json).strings

        $enKeys = @($en.PSObject.Properties.Name)
        $ptKeys = @($pt.PSObject.Properties.Name)
        $esKeys = @($es.PSObject.Properties.Name)

        foreach ($k in $enKeys) {
            ($ptKeys -contains $k) | Should -Be $true -Because "pt-br deve conter a chave $k"
            ($esKeys -contains $k) | Should -Be $true -Because "es-es deve conter a chave $k"
            [string]::IsNullOrWhiteSpace([string]$pt.$k) | Should -Be $false -Because "pt-br.$k nao pode ser vazio"
            [string]::IsNullOrWhiteSpace([string]$es.$k) | Should -Be $false -Because "es-es.$k nao pode ser vazio"
        }
    }

    It 'Show-CompatMenu exibe descricoes das opcoes e sai com 0' {
        Mock -ModuleName DXVKManager Read-Host { return '0' }
        { Show-CompatMenu -Language 'en-us' } | Should -Not -Throw
        InModuleScope DXVKManager {
            (Get-CompatLanguage) | Should -Be 'en-us'
            (Get-CompatText -Key 'menu_desc_1') | Should -Not -BeNullOrEmpty
            (Get-CompatText -Key 'menu_desc_9') | Should -Not -BeNullOrEmpty
        }
    }
}
