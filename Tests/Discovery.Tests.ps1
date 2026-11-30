BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'Descoberta de Alvo (Find-CompatGameTarget)' {
    It 'ancora em system/ quando ddraw.dll original existe la' {
        $game = Join-Path $TestDrive 'GameOrigDll'
        $sysDir = Join-Path $game 'system'
        New-Item -ItemType Directory -Path $sysDir -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $sysDir 'Game.exe') -Architecture 'x32' -ImportedDlls @('ddraw.dll'))
        [void](New-MockPEFile -Path (Join-Path $sysDir 'ddraw.dll') -Architecture 'x32')
        # Simular versao de arquivo via mock de Get-DllClassification
        Mock -ModuleName DXVKManager Get-DllClassification {
            return [PSCustomObject]@{
                OwnerId = 'game'; Classification = 'original'; ProtectedModLoader = $false
                ProductName = 'Game'; FileDescription = 'Game DirectDraw'; CompanyName = 'Studio'
            }
        }

        $res = Find-CompatGameTarget -GamePath $game -ListOnly
        $res.Mode | Should -Be 'DllAnchored'
        $res.Candidates[0].TargetDir | Should -Be $sysDir
    }

    It 'classifica wrapper ReShade e nao trata como DLL original' {
        $game = Join-Path $TestDrive 'GameWrapper'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $game 'Game.exe') -Architecture 'x64' -ImportedDlls @('d3d9.dll'))
        [void](New-MockPEFile -Path (Join-Path $game 'd3d9.dll') -Architecture 'x64')
        Mock -ModuleName DXVKManager Get-DllClassification {
            return [PSCustomObject]@{
                OwnerId = 'reshade'; Classification = 'wrapper'; ProtectedModLoader = $false
                ProductName = 'ReShade'; FileDescription = 'ReShade'; CompanyName = 'crosire'
            }
        }

        $res = Find-CompatGameTarget -GamePath $game -ListOnly
        $res.Mode | Should -Be 'ExeInferred'
        $res.OriginalDlls.Count | Should -Be 0
        $res.WrapperDlls.Count | Should -Be 1
    }

    It 'pontua shipping em Binaries/Win64 acima do launcher na raiz' {
        $game = Join-Path $TestDrive 'UnrealGame'
        $win64 = Join-Path $game 'Binaries\Win64'
        New-Item -ItemType Directory -Path $win64 -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $game 'GameLauncher.exe') -Architecture 'x32' -SizeBytes 4096)
        [void](New-MockPEFile -Path (Join-Path $win64 'Game-Win64-Shipping.exe') -Architecture 'x64' -ImportedDlls @('d3d11.dll') -SizeBytes 131072)

        $res = Find-CompatGameTarget -GamePath $game -ListOnly
        $res.Candidates[0].RelativePath | Should -Be 'Binaries\Win64\Game-Win64-Shipping.exe'
        $res.Candidates[0].Score | Should -BeGreaterThan $res.Candidates[1].Score
    }

    It 'em -NonInteractive com alvo ambiguo (Win32+Win64) aborta com exit 20 e zero escrita' {
        $game = Join-Path $TestDrive 'MultiArchGame'
        $w32 = Join-Path $game 'Binaries\Win32'
        $w64 = Join-Path $game 'Binaries\Win64'
        New-Item -ItemType Directory -Path $w32, $w64 -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $w32 'Game32.exe') -Architecture 'x32' -ImportedDlls @('d3d9.dll') -SizeBytes 65536)
        [void](New-MockPEFile -Path (Join-Path $w64 'Game64.exe') -Architecture 'x64' -ImportedDlls @('d3d11.dll') -SizeBytes 65536)

        $err = $null
        try {
            Find-CompatGameTarget -GamePath $game -NonInteractive
        }
        catch {
            $err = $_
        }
        $err | Should -Not -BeNullOrEmpty
        (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 20
        (Test-Path (Join-Path $game '.compat')) | Should -Be $false
    }

    It 'em -NonInteractive sem DLL original e sem -ExePath aborta com exit 22' {
        $game = Join-Path $TestDrive 'NoOrigDll'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $game 'Single.exe') -Architecture 'x64' -ImportedDlls @('d3d11.dll'))

        $err = $null
        try {
            Find-CompatGameTarget -GamePath $game -NonInteractive
        }
        catch {
            $err = $_
        }
        $err | Should -Not -BeNullOrEmpty
        (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 22
    }

    It 'sem executavel aborta com exit 21' {
        $emptyGame = Join-Path $TestDrive 'EmptyGame'
        New-Item -ItemType Directory -Path $emptyGame -Force | Out-Null

        $err = $null
        try {
            Find-CompatGameTarget -GamePath $emptyGame -NonInteractive
        }
        catch {
            $err = $_
        }
        $err | Should -Not -BeNullOrEmpty
        (Get-CompatErrorExitCode -ErrorRecord $err) | Should -Be 21
    }

    It 'retorna todos os alvos com suas arquiteturas quando -AllTargets e usado' {
        $game = Join-Path $TestDrive 'AllTargetsGame'
        $w32 = Join-Path $game 'Binaries\Win32'
        $w64 = Join-Path $game 'Binaries\Win64'
        New-Item -ItemType Directory -Path $w32, $w64 -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $w32 'App32.exe') -Architecture 'x32' -ImportedDlls @('d3d9.dll'))
        [void](New-MockPEFile -Path (Join-Path $w64 'App64.exe') -Architecture 'x64' -ImportedDlls @('d3d11.dll'))

        $res = Find-CompatGameTarget -GamePath $game -AllTargets
        $res.SelectedTargets.Count | Should -Be 2
        ($res.SelectedTargets.Architecture | Sort-Object) | Should -Be @('x32', 'x64')
    }

    It 'detecta d3d12 via indicadores DX12 na pasta mesmo quando o exe importa apenas dxgi/d3d11' {
        $game = Join-Path $TestDrive 'DynamicDx12Game'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        [void](New-MockPEFile -Path (Join-Path $game 'Game12-Win64-Shipping.exe') -Architecture 'x64' -ImportedDlls @('dxgi.dll', 'd3d11.dll'))
        [void](New-MockPEFile -Path (Join-Path $game 'amd_fidelityfx_dx12.dll') -Architecture 'x64')

        $res = Find-CompatGameTarget -GamePath $game -ListOnly
        $res.Candidates[0].DetectedGraphicApi | Should -Contain 'd3d12'
        $res.Candidates[0].DetectedGraphicApi[0] | Should -Be 'd3d12'
    }
}
