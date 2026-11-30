# DXVKManager (`v0.0.3`)

> A per-game Windows compatibility, DXVK optimization, and upscaling/FrameGen stack manager with a native dark-theme WPF GUI and PowerShell CLI (`5.1` and `7+`).

---

## What is DXVKManager?

**DXVKManager** is a modular PowerShell toolkit (`5.1` and `7+`) that lets you manage graphics translation, upscaling, frame generation, audio, input, and presentation compatibility layers **on a per-game basis** on native Windows 10/11 — without modifying system directories, global environment variables, or the Windows registry.

Inspired by how Steam Proton bundles translation layers (`DXVK`, `DXWrapper`, `FAudio`, game quirks, and isolated prefixes), DXVKManager brings a clean, reversible workflow to native Windows games: every game keeps its own `.compat\` profile containing backups, SHA256 manifests, isolated launch scripts, and optional A/B benchmark reports.

## Key Features

### DirectX & Legacy Translation Layers
- **Translate DirectX 1–11 safely**: install **DXVK** (D3D8/9/10/11), **DXVK Legacy (1.10.3)**, **d8vk** (D3D8), or **DXWrapper** (`elishacloud/dxwrapper`, DirectDraw / DirectX 1–7 -> D3D9) in the exact executable directory and architecture (`x32` or `x64`, detected via PE/COFF headers). Native DirectX 12 games keep Windows' native D3D12 driver and can use **OptiScaler** directly for upscaling and Frame Generation.
- **Automatic GPU & Vulkan capability probing**: runs a mandatory capability check (`vulkan-1.dll` P/Invoke) before picking a layer. GPUs without Windows Vulkan drivers are blocked from DXVK and routed to non-Vulkan alternatives (**DXWrapper**, **WineD3D for Windows**, **dgVoodoo2**, **DDrawCompat**, **cnc-ddraw**, **nGlide**).

### OptiScaler (`v0.9.5+`) Upscaling & Frame Generation
- **Guided 3-step UX in the WPF GUI**:
  1. **GPU Preset**: curated presets for **AMD RX 580 (Polaris)**, **RDNA2** (*FSR4 + AMD FG*, *FSR4 + XeSS FG*, and *FSR 3.1 + AMD FG*), **RDNA3** (with FSR4 support), **RDNA4**, **Intel Arc 1st / 2nd / 3rd Gen**, **Intel UHD/Xe (DX11on12)**, and **NVIDIA DLSS**.
  2. **Monitor Refresh Rate Target**: performance targets for **`60Hz`, `75Hz`, `90Hz`, `100Hz`, `120Hz`, `144Hz`, and `165Hz`** displays.
  3. **Advanced Controls**: collapsible full `OptiScaler.ini` editor preserving existing comments and unrelated sections.

### Combined DXVK + OptiScaler Mode (`x64` DX11)
- **Conflict-free coexistence**: **DXVK** owns `dxgi.dll` + `d3d11.dll`, while **OptiScaler** installs automatically via a proxy DLL (`winmm.dll`, or `version.dll` fallback).
- **Automatic DX11 `OptiScaler.ini` sanitization (`ConvertTo-OptiScalerDxvkConfig`)**: converts DX12-only upscaler modes to native DX11, disables Frame Generation, removes `OptiFG`/`FSRFG` sections, enables `Inputs.UseFsr2Dx11Inputs=true`, and removes duplicate FPS caps when DXVK manages the framerate limit.
- **Architecture guard**: blocks `x32` executables with exit code `23` (`UnsupportedArchitecture`).

### Vendor DXVK Optimizations, Safety & Benchmarking
- **Vendor DXVK Optimization Profiles**: dedicated **Intel**, **AMD**, and **NVIDIA** `dxvk.conf` presets with GPL, compiler threads, and FrameGen-friendly FPS caps (`30`, `45`, `60+`), plus live preview.
- **DLL slot protection & mod loader safety**: inspects occupied DLL slots (`dxgi.dll`, `d3d9.dll`, `d3d11.dll`, `d3d12.dll`, `dsound.dll`, `dinput8.dll`, `winmm.dll`, `version.dll`) and protects mod loaders like **Ultimate ASI Loader** from accidental overwrite.
- **Isolated per-game launcher**: generates `.compat\launch.cmd` and `.compat\launch.ps1` using `System.Diagnostics.ProcessStartInfo` so environment variables like `DXVK_HUD` or `__COMPAT_LAYER` apply only to the game process.
- **A/B Performance Benchmarking**: integrates with **Intel PresentMon** to compare baseline vs. layered frametimes (FPS average, 1% low, 0.1% low, and statistical verdict).
- **Atomic backup & byte-for-byte restore**: every overwritten file is backed up with SHA256 verification and automatic rollback on failure.
- **Multilingual UI (`en-us` / `pt-br` / `es-es`)**: available in both the dark-theme WPF GUI and PowerShell console menu.

## Requirements

- **OS**: Windows 10 (1803 / Build 17134+, or 2004 / Build 19041+ for OptiScaler) or Windows 11
- **PowerShell**: Windows PowerShell `5.1` or PowerShell `7+`
- **Privileges**: Standard user for games outside protected system folders (for example `D:\Games` or `C:\Games`). **If the game is installed inside `C:\Program Files` or `C:\Program Files (x86)`, PowerShell must be run as Administrator (elevated)** so DXVKManager can write compatibility DLLs and backups into the game directory.

## How to Install

> [!IMPORTANT]
> **Games inside Program Files:** If your game is installed under `C:\Program Files` or `C:\Program Files (x86)`, right-click PowerShell and choose **Run as Administrator** (elevated) before running DXVKManager; otherwise Windows UAC will deny write access to the game's folder. For games in `D:\Games`, secondary drives, or user folders, standard user permissions work without elevation.

### Option 1: One-Line Bootstrap (Recommended, Official GUI)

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
2. Double-click **`Start-DXVKManager-GUI.cmd`** (launches the WPF GUI) or **`Start-DXVKManager.cmd`** (opens PowerShell with the console menu), or run:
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

# 3. Install DXVK (auto-selected or explicit)
Install-CompatLayer -GamePath "C:\Games\MyGame" -Component dxvk -Preset amd-legacy

# 4. Install OptiScaler alongside DXVK in combined mode (64-bit DX11)
Install-CompatLayer -GamePath "C:\Games\MyGame" -Component optiscaler -OptiScalerProxyDll winmm.dll

# 5. Generate an isolated launcher and preview child environment variables
New-CompatLauncher -GamePath "C:\Games\MyGame" -Env @{ DXVK_HUD = "fps,frametimes" } -NoLaunch
Start-CompatGame -GamePath "C:\Games\MyGame" -ShowEnv

# 6. Run an A/B performance benchmark with PresentMon
Measure-CompatPerformance -GamePath "C:\Games\MyGame" -Duration 60 -Mode compare

# 7. Uninstall layers and restore original files
Uninstall-CompatLayer -GamePath "C:\Games\MyGame" -Purge
```

## Core Safety Principles

1. **Per-game only (`-GamePath`)**: never writes to `System32`, `SysWOW64`, `Windows`, or `WinSxS`.
2. **No global side effects**: never alters system `PATH`, global `ExecutionPolicy`, or driver registry keys.
3. **Anti-cheat gate**: detects common anti-cheat files and requires explicit `-IAcceptBanRisk`.
4. **No third-party mirrors**: `dgVoodoo2` is downloaded directly from its developer's official GitHub release (`dege-diosg/dgVoodoo2`) and deployed strictly matching the game's `x32` or `x64` architecture; manual-only closed freeware tools (`nGlide`, `IndirectSound`) are never downloaded and must be supplied locally via `-LocalPackage`.

## Running Tests

```powershell
Import-Module Pester -MinimumVersion 5.0
$env:DXVKMANAGER_NO_MAXIMIZE = '1'
Invoke-Pester -Path .\Tests -Output Detailed
```

## License

MIT — Copyright (c) 2026 opydigital. See [LICENSE](LICENSE) and [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) for details.
