# DXVKManager v2.0 (Pre-release)

Per-game compatibility stack manager ("Proton-like") for native Windows 10/11, written in PowerShell (compatible with **5.1** and **7+**).

## Quick Install (No Admin Required)

```powershell
irm https://raw.githubusercontent.com/opydigital/dxvk-manager/main/bootstrap.ps1 | iex
```

To launch the interactive menu with PowerShell maximized from a local clone, run `Start-DXVKManager.cmd` or:

```powershell
Import-Module .\DXVKManager.psd1 -Force
Show-CompatMenu
```

At startup, the interactive menu prompts for your preferred display language (`en-us` by default on Enter, or `pt-br`) and shows a short description under every option.

## Core Safety Principles

1. **Always per-game (`-GamePath`)**: never writes to `System32`, `SysWOW64`, `Windows`, or `WinSxS`.
2. **Process-level isolation**: environment variables (`VKD3D_*`, `DXVK_*`, `__COMPAT_LAYER`) are applied only to child processes via `System.Diagnostics.ProcessStartInfo`.
3. **Mandatory capability probe**: `Get-CompatCapability` queries `vulkan-1.dll` via P/Invoke before selecting any layer. GPUs without Vulkan (e.g., legacy Intel HD 4000/4400/4600 on Windows) are blocked from DXVK/VKD3D and routed to non-Vulkan alternatives (`wined3d-win`, `dgVoodoo2`, `DDrawCompat`, `cnc-ddraw`).
4. **Data-driven performance claims**: use `Measure-CompatPerformance` (PresentMon) to run A/B benchmarks before keeping any layer.
5. **Backup and automatic rollback**: overwritten files are backed up with SHA256 verification in `<GamePath>\.compat\backup\` and restored automatically on failure.

## Common Examples

```powershell
# 1. Diagnose GPU and Vulkan support
Get-CompatCapability -Detailed

# 2. Discover target executable (read-only)
Find-CompatGameTarget -GamePath "C:\Games\MyGame" -ListOnly

# 3. Install compatibility layer (or let DXVKManager pick by GPU/API)
Install-CompatLayer -GamePath "C:\Games\MyGame" -Component dxvk -Preset amd-legacy

# 4. Generate isolated launcher and inspect child env
New-CompatLauncher -GamePath "C:\Games\MyGame" -Env @{ DXVK_HUD = "fps,frametimes" } -NoLaunch
Start-CompatGame -GamePath "C:\Games\MyGame" -ShowEnv

# 5. Run A/B performance benchmark with PresentMon
Measure-CompatPerformance -GamePath "C:\Games\MyGame" -Duration 60 -Mode compare

# 6. Uninstall and restore original files
Uninstall-CompatLayer -GamePath "C:\Games\MyGame" -Purge
```

## Running Tests

```powershell
Import-Module Pester -MinimumVersion 5.0
$env:DXVKMANAGER_NO_MAXIMIZE = '1'
Invoke-Pester -Path .\Tests -Output Detailed
```

## License

MIT — Copyright (c) 2026 opydigital. See [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) for managed component licenses and source notices.
