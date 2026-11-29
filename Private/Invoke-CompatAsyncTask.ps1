function Invoke-CompatAsyncTask {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [scriptblock]$ScriptBlock,

        [Parameter()]
        [hashtable]$Parameters = @{},

        [Parameter()]
        $State = $null,

        [Parameter(Mandatory = $true)]
        [scriptblock]$OnCompleted,

        [Parameter(Mandatory = $true)]
        [scriptblock]$OnError
    )

    $rs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
    $rs.ApartmentState = [System.Threading.ApartmentState]::MTA
    $rs.ThreadOptions = [System.Management.Automation.Runspaces.PSThreadOptions]::ReuseThread
    $rs.Open()

    $ps = [System.Management.Automation.PowerShell]::Create()
    $ps.Runspace = $rs

    $manifestPath = Join-Path -Path $script:ModuleRoot -ChildPath 'DXVKManager.psd1'
    $runnerText = @'
param($ModuleManifest, $ScriptText, $InnerParams)
$ErrorActionPreference = 'Stop'
Import-Module -Name $ModuleManifest -Force
$sb = [scriptblock]::Create($ScriptText)
& $sb @InnerParams
'@
    [void]$ps.AddScript($runnerText).AddArgument($manifestPath).AddArgument($ScriptBlock.ToString()).AddArgument($Parameters)

    $handle = $ps.BeginInvoke()

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(100)
    $timerState = [PSCustomObject]@{
        Timer       = $timer
        PowerShell  = $ps
        Runspace    = $rs
        Handle      = $handle
        State       = $State
        OnCompleted = $OnCompleted
        OnError     = $OnError
    }

    $timer.Tag = $timerState
    $timer.Add_Tick({
        param($EventSender)
        $st = $EventSender.Tag
        if (-not $st.Handle.IsCompleted) { return }

        $EventSender.Stop()
        $result = $null
        $errMsg = $null
        try {
            $result = $st.PowerShell.EndInvoke($st.Handle)
            if ($st.PowerShell.HadErrors -and $st.PowerShell.Streams.Error.Count -gt 0) {
                $errMsg = $st.PowerShell.Streams.Error[0].Exception.Message
            }
        }
        catch {
            $errMsg = $_.Exception.Message
        }
        finally {
            try { $st.PowerShell.Dispose() } catch { Write-Verbose 'Dispose ps failed.' }
            try { $st.Runspace.Close(); $st.Runspace.Dispose() } catch { Write-Verbose 'Dispose runspace failed.' }
        }

        if ($errMsg) {
            & $st.OnError $errMsg $st.State
        }
        else {
            & $st.OnCompleted $result $st.State
        }
    })
    $timer.Start()
}
