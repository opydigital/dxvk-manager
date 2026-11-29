# Changelog

## [2.0.0-alpha.1] - 2026-11-29 (Pre-release)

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
