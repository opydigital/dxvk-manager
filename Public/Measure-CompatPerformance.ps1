function Get-PercentileValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [double[]]$SortedValues,

        [Parameter(Mandatory = $true)]
        [double]$Percentile
    )

    if ($SortedValues.Count -eq 0) { return 0.0 }
    $idx = [Math]::Ceiling(($Percentile / 100.0) * $SortedValues.Count) - 1
    $idx = [Math]::Max(0, [Math]::Min($SortedValues.Count - 1, $idx))
    return [Math]::Round($SortedValues[$idx], 3)
}

function Convert-PresentMonCsvMetric {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$CsvPath
    )

    $rows = Import-Csv -LiteralPath $CsvPath
    $frameTimes = New-Object System.Collections.Generic.List[double]
    $gpuBusyList = New-Object System.Collections.Generic.List[double]

    foreach ($r in $rows) {
        $ftStr = if ($r.PSObject.Properties['MsBetweenPresents']) { $r.MsBetweenPresents } elseif ($r.PSObject.Properties['FrameTime']) { $r.FrameTime } else { $null }
        $ft = 0.0
        if ($ftStr -and [double]::TryParse($ftStr, [System.Globalization.NumberStyles]::Any, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$ft) -and $ft -gt 0) {
            [void]$frameTimes.Add($ft)
        }

        $gbStr = if ($r.PSObject.Properties['MsGpuBusy']) { $r.MsGpuBusy } elseif ($r.PSObject.Properties['GPUBusy']) { $r.GPUBusy } else { $null }
        $gb = 0.0
        if ($gbStr -and [double]::TryParse($gbStr, [System.Globalization.NumberStyles]::Any, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$gb)) {
            [void]$gpuBusyList.Add($gb)
        }
    }

    if ($frameTimes.Count -eq 0) {
        return $null
    }

    $sortedFt = @($frameTimes.ToArray() | Sort-Object)
    $avgFt = ($sortedFt | Measure-Object -Average).Average
    $avgFps = if ($avgFt -gt 0) { [Math]::Round(1000.0 / $avgFt, 2) } else { 0.0 }
    $p99Ft = Get-PercentileValue -SortedValues $sortedFt -Percentile 99.0
    $p999Ft = Get-PercentileValue -SortedValues $sortedFt -Percentile 99.9
    $p1Low = if ($p99Ft -gt 0) { [Math]::Round(1000.0 / $p99Ft, 2) } else { 0.0 }
    $p01Low = if ($p999Ft -gt 0) { [Math]::Round(1000.0 / $p999Ft, 2) } else { 0.0 }
    $stutterCount = @($sortedFt | Where-Object { $_ -gt ($avgFt * 2.0) }).Count

    return [PSCustomObject]@{
        SampleCount  = $sortedFt.Count
        AvgFps       = $avgFps
        P1Low        = $p1Low
        P01Low       = $p01Low
        P50FrameMs   = (Get-PercentileValue -SortedValues $sortedFt -Percentile 50.0)
        P95FrameMs   = (Get-PercentileValue -SortedValues $sortedFt -Percentile 95.0)
        P99FrameMs   = $p99Ft
        StutterEvents= $stutterCount
        AvgGpuBusyMs = if ($gpuBusyList.Count -gt 0) { [Math]::Round(($gpuBusyList | Measure-Object -Average).Average, 3) } else { $null }
    }
}

function Measure-CompatPerformance {
    <#
    .SYNOPSIS
        Mede performance A/B (baseline vs layered) usando PresentMon oficial.
    .DESCRIPTION
        Coleta frametimes via PresentMon CLI, calcula FPS medio, 1% low, 0.1% low,
        percentis p50/p95/p99, eventos de stutter e emite veredito com margem de erro.
        Sem PresentMon disponivel, opera em modo degradado com aviso explicito.
    .EXAMPLE
        Measure-CompatPerformance -GamePath "C:\Games\MyGame" -Duration 60 -Mode compare
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [ValidateRange(5, 3600)]
        [int]$Duration = 60,

        [Parameter()]
        [ValidateSet('baseline', 'layered', 'compare')]
        [string]$Mode = 'compare',

        [Parameter()]
        [string]$OutDir,

        [Parameter()]
        [double]$MarginPercent = 5.0,

        [Parameter()]
        [string]$PresentMonPath,

        [Parameter()]
        [string]$BaselineCsvPath,

        [Parameter()]
        [string]$LayeredCsvPath
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath -RequireWritable
    $benchDir = if ($OutDir) { $OutDir } else { Join-Path -Path (Join-Path -Path $safeGamePath -ChildPath '.compat') -ChildPath 'bench' }
    if (-not (Test-Path -LiteralPath $benchDir)) {
        New-Item -ItemType Directory -Path $benchDir -Force | Out-Null
    }

    $runId = "{0}-{1}" -f (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmmss'), ([guid]::NewGuid().ToString('N').Substring(0, 4))

    $pmExe = $PresentMonPath
    if ([string]::IsNullOrWhiteSpace($pmExe)) {
        $cmdPm = Get-Command -Name 'PresentMon*' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmdPm) { $pmExe = $cmdPm.Source }
    }

    $degraded = $false
    if ([string]::IsNullOrWhiteSpace($pmExe) -and [string]::IsNullOrWhiteSpace($BaselineCsvPath) -and [string]::IsNullOrWhiteSpace($LayeredCsvPath)) {
        $degraded = $true
        Write-Warning 'PresentMon CLI not found. Running in degraded mode (no live ETW capture).'
    }

    $baselineMetrics = $null
    $layeredMetrics = $null

    if ($BaselineCsvPath -and (Test-Path -LiteralPath $BaselineCsvPath -PathType Leaf)) {
        $baselineMetrics = Convert-PresentMonCsvMetric -CsvPath $BaselineCsvPath
    }
    if ($LayeredCsvPath -and (Test-Path -LiteralPath $LayeredCsvPath -PathType Leaf)) {
        $layeredMetrics = Convert-PresentMonCsvMetric -CsvPath $LayeredCsvPath
    }

    if (-not $degraded -and $pmExe -and (Test-Path -LiteralPath $pmExe -PathType Leaf)) {
        $manifest = Read-CompatManifest -GamePath $safeGamePath
        $targetExeName = if ($manifest -and $manifest.exePath) { Split-Path -Path $manifest.exePath -Leaf } else { $null }
        if ($targetExeName -and $Mode -in @('baseline', 'compare') -and -not $baselineMetrics) {
            $bCsv = Join-Path -Path $benchDir -ChildPath ($runId + '-baseline.csv')
            & $pmExe --process_name $targetExeName --timed $Duration --output_file $bCsv --terminate_after_timed 2>&1 | Out-Null
            if (Test-Path -LiteralPath $bCsv -PathType Leaf) {
                $baselineMetrics = Convert-PresentMonCsvMetric -CsvPath $bCsv
            }
        }
        if ($targetExeName -and $Mode -in @('layered', 'compare') -and -not $layeredMetrics) {
            $lCsv = Join-Path -Path $benchDir -ChildPath ($runId + '-layered.csv')
            & $pmExe --process_name $targetExeName --timed $Duration --output_file $lCsv --terminate_after_timed 2>&1 | Out-Null
            if (Test-Path -LiteralPath $lCsv -PathType Leaf) {
                $layeredMetrics = Convert-PresentMonCsvMetric -CsvPath $lCsv
            }
        }
    }

    $verdict = 'inconclusive'
    $deltaPercent = 0.0
    $recommendation = $null

    if ($baselineMetrics -and $layeredMetrics -and $baselineMetrics.AvgFps -gt 0) {
        $deltaPercent = [Math]::Round((($layeredMetrics.AvgFps - $baselineMetrics.AvgFps) / $baselineMetrics.AvgFps) * 100.0, 2)
        if ($deltaPercent -gt $MarginPercent) {
            $verdict = 'gain'
            $recommendation = ("Measured gain of {0}% (above +/-{1}% margin). RunId: {2}." -f $deltaPercent, $MarginPercent, $runId)
        }
        elseif ($deltaPercent -lt (-1.0 * $MarginPercent)) {
            $verdict = 'loss'
            $recommendation = ("Measured loss of {0}% (RunId: {1}). Recommended removal: Uninstall-CompatLayer -GamePath `"{2}`"" -f $deltaPercent, $runId, $safeGamePath)
        }
        else {
            $verdict = 'neutral'
            $recommendation = ("Variation of {0}% within error margin (+/-{1}%). RunId: {2}." -f $deltaPercent, $MarginPercent, $runId)
        }
    }

    $report = [PSCustomObject]@{
        PSTypeName     = 'DXVKManager.BenchmarkResult'
        RunId          = $runId
        GamePath       = $safeGamePath
        Mode           = $Mode
        DurationSec    = $Duration
        MarginPercent  = $MarginPercent
        DegradedMode   = $degraded
        Baseline       = $baselineMetrics
        Layered        = $layeredMetrics
        DeltaPercent   = $deltaPercent
        Verdict        = $verdict
        Recommendation = $recommendation
        Timestamp      = (Get-Date).ToUniversalTime().ToString('o')
    }

    $jsonPath = Join-Path -Path $benchDir -ChildPath ($runId + '.json')
    $report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $jsonPath -Encoding UTF8

    $manifestObj = Read-CompatManifest -GamePath $safeGamePath
    if ($manifestObj) {
        $avgShow = if ($layeredMetrics) { $layeredMetrics.AvgFps } elseif ($baselineMetrics) { $baselineMetrics.AvgFps } else { 0 }
        $p1Show = if ($layeredMetrics) { $layeredMetrics.P1Low } elseif ($baselineMetrics) { $baselineMetrics.P1Low } else { 0 }
        $p01Show = if ($layeredMetrics) { $layeredMetrics.P01Low } elseif ($baselineMetrics) { $baselineMetrics.P01Low } else { 0 }
        $entry = [PSCustomObject]@{
            runId     = $runId
            mode      = $Mode
            avgFps    = $avgShow
            p1Low     = $p1Show
            p01Low    = $p01Show
            verdict   = $verdict
            timestamp = $report.Timestamp
        }
        $manifestObj.measurements = @($manifestObj.measurements) + @($entry)
        [void](Write-CompatManifest -GamePath $safeGamePath -Manifest $manifestObj)
    }

    return $report
}
