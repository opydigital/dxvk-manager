function Set-CompatConsoleMaximized {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param()

    if ($env:CI -or $env:DXVKMANAGER_NO_MAXIMIZE -eq '1') {
        return $false
    }

    if (-not [Environment]::UserInteractive) {
        return $false
    }

    $isWin = ($env:OS -eq 'Windows_NT')
    if (-not $isWin) {
        return $false
    }

    if (-not ('DXVKManager.Native.ConsoleWindow' -as [type])) {
        $signature = @'
using System;
using System.Runtime.InteropServices;

namespace DXVKManager.Native {
    public static class ConsoleWindow {
        [DllImport("kernel32.dll", ExactSpelling = true)]
        public static extern IntPtr GetConsoleWindow();

        [DllImport("user32.dll", ExactSpelling = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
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

    $hwnd = [DXVKManager.Native.ConsoleWindow]::GetConsoleWindow()
    if ($hwnd -eq [IntPtr]::Zero) {
        return $false
    }

    if ($PSCmdlet.ShouldProcess('ConsoleWindow', 'Maximize PowerShell console window')) {
        # SW_MAXIMIZE = 3
        return [DXVKManager.Native.ConsoleWindow]::ShowWindow($hwnd, 3)
    }

    return $false
}
