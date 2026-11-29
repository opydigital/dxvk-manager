BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
}

Describe 'Menu Interativo e i18n (en-us default / pt-br)' {
    It 'usa en-us como idioma padrao e alterna para pt-br via Set-CompatLanguage' {
        InModuleScope DXVKManager {
            (Get-CompatLanguage) | Should -Be 'en-us'
            (Get-CompatText -Key 'menu_opt_1') | Should -Match 'Select game folder'

            [void](Set-CompatLanguage -Language 'pt-br')
            (Get-CompatLanguage) | Should -Be 'pt-br'
            (Get-CompatText -Key 'menu_opt_1') | Should -Match 'Selecionar pasta do jogo'

            # Restaurar padrao
            [void](Set-CompatLanguage -Language 'en-us')
        }
    }

    It 'Select-CompatLanguagePrompt retorna en-us no Enter e pt-br na opcao 2' {
        InModuleScope DXVKManager {
            Mock Read-Host { return '' }
            (Select-CompatLanguagePrompt) | Should -Be 'en-us'

            Mock Read-Host { return '2' }
            (Select-CompatLanguagePrompt) | Should -Be 'pt-br'

            [void](Set-CompatLanguage -Language 'en-us')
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
