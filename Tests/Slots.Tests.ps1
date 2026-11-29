BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'Resolucao de Slots e Deteccao de Mod Loaders' {
    It 'retorna exit 27 em -NonInteractive quando dxgi.dll esta ocupado por ReShade' {
        $dir = Join-Path $TestDrive 'SlotReShade'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $dir 'dxgi.dll') -Architecture 'x64')

        Mock -ModuleName DXVKManager Get-DllClassification {
            return [PSCustomObject]@{
                OwnerId = 'reshade'; Classification = 'wrapper'; ProtectedModLoader = $false
                ProductName = 'ReShade'; FileDescription = 'ReShade'; CompanyName = 'crosire'
            }
        }

        InModuleScope DXVKManager -Parameters @{ Dir = $dir } {
            $err = $null
            try {
                Resolve-CompatSlot -TargetDir $Dir -RequiredSlots @('dxgi.dll') -NewComponentId 'dxvk' -NonInteractive
            }
            catch {
                $err = $_
            }
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 27
        }
    }

    It 'nunca sobrescreve dsound.dll ocupado por ASI Loader sem confirmacao/Force' {
        $dir = Join-Path $TestDrive 'SlotAsi'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $dir 'dsound.dll') -Architecture 'x32')

        Mock -ModuleName DXVKManager Get-DllClassification {
            return [PSCustomObject]@{
                OwnerId = 'asi-loader'; Classification = 'modloader'; ProtectedModLoader = $true
                ProductName = 'Ultimate ASI Loader'; FileDescription = 'ASI Loader'; CompanyName = 'ThirteenAG'
            }
        }

        InModuleScope DXVKManager -Parameters @{ Dir = $dir } {
            $err = $null
            try {
                Resolve-CompatSlot -TargetDir $Dir -RequiredSlots @('dsound.dll') -NewComponentId 'dsoal' -SlotConflict 'replace' -NonInteractive
            }
            catch {
                $err = $_
            }
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 27
        }
    }

    It 'nao inventa chain nao documentado em modo interativo e permite apenas R ou A' {
        $dir = Join-Path $TestDrive 'SlotNoChain'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $dir 'dxgi.dll') -Architecture 'x64')

        Mock -ModuleName DXVKManager Get-DllClassification {
            return [PSCustomObject]@{
                OwnerId = 'reshade'; Classification = 'wrapper'; ProtectedModLoader = $false
                ProductName = 'ReShade'; FileDescription = 'ReShade'; CompanyName = 'crosire'
            }
        }
        Mock -ModuleName DXVKManager Read-Host { return 'C' }

        InModuleScope DXVKManager -Parameters @{ Dir = $dir } {
            $err = $null
            try {
                Resolve-CompatSlot -TargetDir $Dir -RequiredSlots @('dxgi.dll') -NewComponentId 'dxvk'
            }
            catch {
                $err = $_
            }
            (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 27
        }
    }

    It 'detecta Agility SDK (D3D12Core.dll) no diretorio alvo' {
        $dir = Join-Path $TestDrive 'AgilityGame'
        New-Item -ItemType Directory -Path (Join-Path $dir 'D3D12') -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $dir 'D3D12\D3D12Core.dll') -Architecture 'x64')

        InModuleScope DXVKManager -Parameters @{ Dir = $dir } {
            $ag = Test-AgilitySdkPresence -TargetDir $Dir
            $ag.Detected | Should -Be $true
        }
    }
}
