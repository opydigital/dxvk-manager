function Set-CompatConsoleMaximized {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param()

    if ($env:CI -or $env:DXVKMANAGER_NO_MAXIMIZE -eq '1') {
        return $false
    }

    if (-not [Environment]::UserInteractive) {
        return $false
    }

    if ($env:OS -ne 'Windows_NT') {
        return $false
    }

    if (-not ('DXVKManager.Native.ConsoleWindowV3' -as [type])) {
        $signature = @'
using System;
using System.Text;
using System.Runtime.InteropServices;

namespace DXVKManager.Native {
    public static class ConsoleWindowV3 {
        [DllImport("kernel32.dll", ExactSpelling = true)]
        public static extern IntPtr GetConsoleWindow();

        [DllImport("user32.dll", ExactSpelling = true)]
        public static extern IntPtr GetForegroundWindow();

        [DllImport("user32.dll", ExactSpelling = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool IsWindowVisible(IntPtr hWnd);

        [DllImport("user32.dll", ExactSpelling = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool IsZoomed(IntPtr hWnd);

        [DllImport("user32.dll", CharSet = CharSet.Auto)]
        private static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

        [DllImport("user32.dll", ExactSpelling = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

        public static string GetWindowClassName(IntPtr hWnd) {
            if (hWnd == IntPtr.Zero) { return string.Empty; }
            StringBuilder sb = new StringBuilder(256);
            int len = GetClassName(hWnd, sb, sb.Capacity);
            return len > 0 ? sb.ToString() : string.Empty;
        }
    }
}
'@
        try {
            Add-Type -TypeDefinition $signature -ErrorAction Stop | Out-Null
        }
        catch {
            return $false
        }
    }

    # IMPORTANT: On Windows 11 with Windows Terminal / ConPTY handoff, $env:WT_SESSION may be empty
    # while GetConsoleWindow() returns an invisible PseudoConsoleWindow. Calling ShowWindow(SW_MAXIMIZE)
    # on PseudoConsoleWindow reveals an invisible fullscreen ghost window that captures mouse clicks.
    $consoleHwnd = [DXVKManager.Native.ConsoleWindowV3]::GetConsoleWindow()
    $consoleClass = [DXVKManager.Native.ConsoleWindowV3]::GetWindowClassName($consoleHwnd)

    $targetHwnd = [IntPtr]::Zero
    if ($consoleClass -eq 'ConsoleWindowClass') {
        $targetHwnd = $consoleHwnd
    }
    else {
        # Running inside Windows Terminal / ConPTY: only maximize if foreground is the real Windows Terminal host
        $fgHwnd = [DXVKManager.Native.ConsoleWindowV3]::GetForegroundWindow()
        $fgClass = [DXVKManager.Native.ConsoleWindowV3]::GetWindowClassName($fgHwnd)
        if ($fgClass -eq 'CASCADIA_HOSTING_WINDOW_CLASS') {
            $targetHwnd = $fgHwnd
        }
    }

    if ($targetHwnd -eq [IntPtr]::Zero) {
        return $false
    }

    if (-not [DXVKManager.Native.ConsoleWindowV3]::IsWindowVisible($targetHwnd)) {
        return $false
    }

    if ([DXVKManager.Native.ConsoleWindowV3]::IsZoomed($targetHwnd)) {
        return $true
    }

    if ($PSCmdlet.ShouldProcess('ConsoleWindow', 'Maximize PowerShell console window')) {
        # SW_MAXIMIZE = 3
        return [DXVKManager.Native.ConsoleWindowV3]::ShowWindow($targetHwnd, 3)
    }

    return $false
}
