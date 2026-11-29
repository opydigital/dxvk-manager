# DXVKManager (`v0.0.2`)

> A per-game compatibility stack manager ("Proton-like") for native Windows with a modern dark-theme WPF GUI and PowerShell CLI.

---

## What is DXVKManager?

**DXVKManager** is a modular PowerShell toolkit (`5.1` and `7+`) that lets you manage graphics, audio, input, and presentation compatibility layers **on a per-game basis** on native Windows 10/11 — without modifying system directories, global environment variables, or the Windows registry.

Inspired by how Steam Proton bundles translation layers (`DXVK`, `VKD3D-Proton`, `FAudio`, game quirks, and isolated prefixes), DXVKManager brings a similar workflow to native Windows games: every game keeps its own `.compat\` profile containing backups, SHA256 manifests, isolated launch scripts, and optional A/B benchmark reports.

## What is it for?

Many older or poorly optimized DirectX games suffer from compatibility bugs, stuttering, or driver overhead on modern or legacy GPUs (for example, DirectX 8/9/10/11/12, DirectDraw, or Glide titles). DXVKManager helps you:

- **Translate legacy/modern DirectX safely**: install **DXVK**, **DXVK Legacy (1.10.3)**, **d8vk**, or **VKD3D-Proton** (D3D12) in the exact executable directory and architecture (`x32` or `x64`, detected via PE/COFF headers).
- **Avoid broken GPU combinations automatically**: runs a mandatory GPU & Vulkan capability probe (`vulkan-1.dll` P/Invoke) before picking a layer. GPUs without Windows Vulkan drivers (such as legacy Intel HD 4000/4400/4600) are blocked from DXVK/VKD3D and routed to non-Vulkan alternatives (**WineD3D for Windows**, **dgVoodoo2**, **DDrawCompat**, **cnc-ddraw**, **nGlide**).
- **Prevent DLL slot conflicts & mod loader overwrites**: inspects occupied DLL slots (`dxgi.dll`, `d3d9.dll`, `d3d11.dll`, `d3d12.dll`, `dsound.dll`, `dinput8.dll`, etc.) and protects mod loaders like **Ultimate ASI Loader** from accidental overwrite.
- **Isolate environment variables per game**: generates `.compat\launch.cmd` and `.compat\launch.ps1` using `System.Diagnostics.ProcessStartInfo` so variables like `VKD3D_CONFIG`, `DXVK_HUD`, or `__COMPAT_LAYER` apply only to the game process.
- **Verify performance with data, not guesses**: integrates with **Intel PresentMon** to run A/B benchmarks (baseline vs. layered) and compute FPS average, 1% low, 0.1% low, and a statistical verdict.
- **Restore byte-for-byte**: every overwritten file is backed up with SHA256 verification and can be cleanly restored at any time (with automatic rollback on failure).
- **Bilingual interactive menu**: starts maximized in PowerShell and lets you choose **`en-us` (default)** or **`pt-br`** at launch, with a short description for every menu option.

## Requirements

- **OS**: Windows 10 (1803 / Build 17134+) or Windows 11
- **PowerShell**: Windows PowerShell `5.1` or PowerShell `7+`
- **Privileges**: Standard user (no Administrator privileges required)

## How to Install

### Option 1: One-Line Bootstrap (Recommended, Official GUI, No Admin)

Run this command in PowerShell to download the latest `manifest.json`, verify the package SHA256, install the module into your user `Modules` folder, and automatically launch the **DXVKManager GUI**:

```powershell
irm https://raw.githubusercontent.com/opydigital/dxvk-manager/main/bootstrap.ps1 | iex
```

After installation, you can launch either the **GUI** (official default) or the **interactive console menu** anytime:

```powershell
# Launch native dark-theme WPF GUI
Import-Module DXVKManager
Show-CompatGui

# Or launch interactive console menu
Show-CompatMenu
```

### Option 2: Manual / Local Clone

1. Download the release `.zip` from [Releases](https://github.com/opydigital/dxvk-manager/releases) or clone the repository:
   ```powershell
   git clone https://github.com/opydigital/dxvk-manager.git
   cd dxvk-manager
   ```
2. Double-click **`Start-DXVKManager-GUI.cmd`** (launches the WPF GUI) or **`Start-DXVKManager.cmd`** (opens PowerShell maximized with the console menu), or run:
   ```powershell
   Import-Module .\DXVKManager.psd1 -Force
   Show-CompatGui
   ```

## Quick Start Examples (CLI)

```powershell
# 1. Inspect GPU, driver age, and Vulkan capabilities
Get-CompatCapability -Detailed

# 2. Discover target executable and architecture (read-only)
Find-CompatGameTarget -GamePath "C:\Games\MyGame" -ListOnly

# 3. Install a compatibility layer (auto-selected or explicit)
Install-CompatLayer -GamePath "C:\Games\MyGame" -Component dxvk -Preset amd-legacy

# 4. Generate an isolated launcher and preview child environment variables
New-CompatLauncher -GamePath "C:\Games\MyGame" -Env @{ DXVK_HUD = "fps,frametimes" } -NoLaunch
Start-CompatGame -GamePath "C:\Games\MyGame" -ShowEnv

# 5. Run an A/B performance benchmark with PresentMon
Measure-CompatPerformance -GamePath "C:\Games\MyGame" -Duration 60 -Mode compare

# 6. Uninstall layers and restore original files
Uninstall-CompatLayer -GamePath "C:\Games\MyGame" -Purge
```

## Core Safety Principles

1. **Per-game only (`-GamePath`)**: never writes to `System32`, `SysWOW64`, `Windows`, or `WinSxS`.
2. **No global side effects**: never alters system `PATH`, global `ExecutionPolicy`, or driver registry keys.
3. **Anti-cheat gate**: detects common anti-cheat files and requires explicit `-IAcceptBanRisk`.
4. **No closed-source redistribution**: closed freeware tools (`dgVoodoo2`, `nGlide`, `IndirectSound`) are never downloaded from mirrors; supply them locally via `-LocalPackage`.

## Running Tests

```powershell
Import-Module Pester -MinimumVersion 5.0
$env:DXVKMANAGER_NO_MAXIMIZE = '1'
Invoke-Pester -Path .\Tests -Output Detailed
```

## License

MIT — Copyright (c) 2026 opydigital. See [LICENSE](LICENSE) and [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) for details.
