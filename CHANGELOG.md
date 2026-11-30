# Changelog

## [0.0.3] - 2026-11-29

### Added
- Full **OptiScaler** (`OptiScaler/OptiScaler` v0.9.5+) integration with official `OptiScaler.ini` parser/writer preserving existing comments and unrelated sections.
- Guided 3-step **OptiScaler** UX in the WPF GUI: curated GPU presets (**RX 580**, **RDNA2** FSR4+AMD FG / FSR4+XeSS FG / FSR3.1+AMD FG, **RDNA3** with FSR4, **RDNA4**, **Intel Arc 1st/2nd/3rd Gen**, Intel UHD/Xe, NVIDIA DLSS), monitor refresh targets (`60Hz`–`165Hz`), and collapsible advanced controls.
- Combined **DXVK + OptiScaler** mode for 64-bit DX11 games: proxy DLL coexistence (`winmm.dll` / `version.dll`), `dxvk-optiscaler-combo` preset, automatic DX11 config sanitization (`ConvertTo-OptiScalerDxvkConfig`), `x32` architecture guard (exit `23`), and GUI controls/notices.
- Expanded Pester test suite to 54 tests across 13 suites (`OptiScaler.Tests.ps1`, `Gui.Tests.ps1`, `MenuAndI18n.Tests.ps1`, and `Quality.Tests.ps1`) and updated `README.md` and project metadata.
- Full Spanish (`es-es`) localization across the WPF GUI, interactive console menu, and OptiScaler preset descriptions (`Data/i18n/es-es.json`).

- **DXWrapper** (`elishacloud/dxwrapper`) support for legacy DirectX 1–7 titles (`ddraw.dll`, `dxwrapper.dll`, and preconfigured `dxwrapper.ini`).
- Official **dgVoodoo2** (`dege-diosg/dgVoodoo2`) GitHub release integration with `x32`/`x64` PE-aware deployment (excluding ARM64 CHPE/Napalm duplicates) and `dgVoodoo.conf`.
- Expanded Quick Setup component help panel and descriptions across all three languages (`en-us`, `pt-br`, `es-es`).
- Removed experimental `vkd3d-proton` (D3D12-to-Vulkan) layer and combinations in favor of native Windows D3D12 + standalone `optiscaler`.

## [0.0.2] - 2026-11-29

### Added
- Native dark-theme WPF GUI (`Show-CompatGui`, `Start-DXVKManager-GUI.cmd`) with sidebar navigation, guided 3-step Quick Setup, collapsible log panel, and `en-us` / `pt-br` i18n.
- Dedicated **DXVK Optimizations** page for **Intel**, **AMD**, and **NVIDIA** with GPU auto-detection, live `dxvk.conf` preview, and one-click apply with backup.
- `bootstrap.ps1` now launches the official GUI automatically (`Show-CompatGui -Detached`) after installing via `irm ... | iex`.

### Fixed
- Eliminated ConPTY `PseudoConsoleWindow` mouse-capture lock on Windows 11 / Windows Terminal and fixed `wt.exe` semicolon parsing in `Start-DXVKManager.cmd`.
- Replaced recursive asset-heavy directory scans with pruned `[System.IO.Directory]` enumeration (reducing scan time on Unity titles from ~100s to <1s).

## [0.0.1] - 2026-11-29

### Added
- Complete per-game Compat Stack Manager ("Proton-like") architecture for native Windows (PowerShell 5.1 and 7+).
- Multilingual interactive menu (`en-us` default, `pt-br` optional) with startup language selector, short descriptions for every option, and maximized PowerShell console startup (`Start-DXVKManager.cmd` / `Set-CompatConsoleMaximized`).
- Safe target discovery (`Find-CompatGameTarget`) with binary PE/COFF header + import table parsing, scoring, and `DllAnchored` / `ExeInferred` / `Ambiguous` modes.
- Mandatory Capability Probe (`Get-CompatCapability`) using `Win32_VideoController`, `Data/gpu-db.json`, and native P/Invoke on `vulkan-1.dll` (`vkDestroyInstance` guaranteed in `finally`).
- Strict Vulkan gate and non-Vulkan fallback track (`wined3d-win`, `dgvoodoo2`, `ddrawcompat`, `cnc-ddraw`, `nglide`).
- DLL slot conflict resolution (`Resolve-CompatSlot`) and protected mod loader detection (Ultimate ASI Loader).
- Atomic install/uninstall with backup, SHA256 verification, `install.json` v2 manifest, and automatic rollback.
- VKD3D-Proton support (`.tar.zst`, `d3d12`/`d3d12core`, Agility SDK detection) and isolated child-process launcher via `ProcessStartInfo`.
- Declarative game quirks (`Data/quirks/`), PresentMon A/B benchmarking (`Measure-CompatPerformance`), `bootstrap.ps1`, and SHA256-verified self-update (`Update-DXVKManager`).
