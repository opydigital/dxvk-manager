BeforeAll {
    $env:DXVKMANAGER_NO_MAXIMIZE = '1'
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path -Path $root -ChildPath 'DXVKManager.psd1') -Force
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
}

Describe 'Quirks Declarativos e Medicao A/B PresentMon' {
    It 'rejeita quirk com campo ou payload executavel' {
        InModuleScope DXVKManager {
            $badQuirk1 = [PSCustomObject]@{ id = 'bad1'; match = @{}; postInstallScript = 'calc.exe' }
            $v1 = Test-CompatQuirkSchema -QuirkObject $badQuirk1
            $v1.IsValid | Should -Be $false

            $badQuirk2 = [PSCustomObject]@{ id = 'bad2'; match = @{}; env = @{ DXVK_HUD = '$(Invoke-Expression evil)' } }
            $v2 = Test-CompatQuirkSchema -QuirkObject $badQuirk2
            $v2.IsValid | Should -Be $false
        }
    }

    It 'emite aviso em modo degradado sem PresentMon e exige runId no relatorio' {
        $game = Join-Path $TestDrive 'GameBench'
        New-Item -ItemType Directory -Path $game -Force | Out-Null

        Mock -ModuleName DXVKManager Get-Command { return $null }
        $res = Measure-CompatPerformance -GamePath $game -Mode compare -WarningAction SilentlyContinue
        $res.DegradedMode | Should -Be $true
        $res.RunId | Should -Not -BeNullOrEmpty
        $res.Verdict | Should -Be 'inconclusive'
    }

    It 'calcula veredito A/B (gain/loss) com margem de erro a partir de CSVs PresentMon' {
        $game = Join-Path $TestDrive 'GameBenchCsv'
        New-Item -ItemType Directory -Path $game -Force | Out-Null
        $baseCsv = Join-Path $TestDrive 'base.csv'
        $layCsv = Join-Path $TestDrive 'lay.csv'

        "MsBetweenPresents,MsGpuBusy`n20.0,15.0`n20.0,15.0`n20.0,15.0" | Set-Content -LiteralPath $baseCsv -Encoding ASCII
        "MsBetweenPresents,MsGpuBusy`n10.0,8.0`n10.0,8.0`n10.0,8.0" | Set-Content -LiteralPath $layCsv -Encoding ASCII

        $res = Measure-CompatPerformance -GamePath $game -Mode compare -BaselineCsvPath $baseCsv -LayeredCsvPath $layCsv -MarginPercent 5.0
        $res.Baseline.AvgFps | Should -Be 50
        $res.Layered.AvgFps | Should -Be 100
        $res.Verdict | Should -Be 'gain'
        $res.Recommendation | Should -Match $res.RunId
    }
}
