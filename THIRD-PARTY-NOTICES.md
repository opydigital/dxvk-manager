# Third-Party Notices

This file lists the verified licenses and obligations for third-party components managed by **DXVKManager v0.0.3** (verified on `2026-11-29T04:38:00Z`). DXVKManager does **not** redistribute third-party binaries inside this repository; it downloads from official sources or uses local archives supplied by the user via `-LocalPackage`.

## Redistributable Open-Source Components

| Component | Official Repository / Source | Verified License | Obligations |
|---|---|---|---|
| **DXVK** & **DXVK Legacy (1.10.3)** | https://github.com/doitsujin/dxvk | Zlib | Retain copyright and Zlib license notice. |
| **d8vk** | https://github.com/AlpyneDreams/d8vk | Zlib | Retain copyright and Zlib license notice. |
| **DXWrapper** | https://github.com/elishacloud/dxwrapper | Zlib | Retain copyright and Zlib license notice. |
| **DXVK-NVAPI** | https://github.com/jp7677/dxvk-nvapi | MIT | Retain copyright and MIT license notice. |
| **DDrawCompat** | https://github.com/narzoul/DDrawCompat | 0BSD | Permissive 0BSD license. |
| **cnc-ddraw** | https://github.com/FunkyFr3sh/cnc-ddraw | MIT | Retain copyright and MIT license notice. |
| **DSOAL** | https://github.com/kcat/dsoal | LGPL-2.1 | **LGPL-2.1**: source code available at https://github.com/kcat/dsoal. |
| **OpenAL Soft** | https://github.com/kcat/openal-soft | LGPL-2.0-or-later | **LGPL-2.0+**: source code available at https://github.com/kcat/openal-soft. |
| **FAudio** | https://github.com/FNA-XNA/FAudio | Zlib | Retain copyright and Zlib license notice. |
| **dinputto8** | https://github.com/elishacloud/dinputto8 | Zlib | Retain copyright and Zlib license notice. |
| **ReShade** | https://github.com/crosire/reshade | BSD-3-Clause | Retain copyright and BSD-3-Clause license notice. |
| **Magpie** | https://github.com/Blinue/Magpie | GPL-3.0 | Retain GPL-3.0 license. |
| **OptiScaler** | https://github.com/OptiScaler/OptiScaler | MIT | Retain copyright and MIT license notice. |
| **Ultimate ASI Loader** | https://github.com/ThirteenAG/Ultimate-ASI-Loader | MIT | Detection only; never overwritten without confirmation. |
| **Intel PresentMon** | https://github.com/GameTechDev/PresentMon | MIT | Retain copyright and MIT license notice. |

## Closed-Source / Non-Redistributable Components

These components are **never** downloaded from mirrors. `dgVoodoo2` is downloaded directly from its developer's official GitHub release (`dege-diosg/dgVoodoo2`); `nGlide` and `IndirectSound` must be supplied locally via `-LocalPackage`:
- **dgVoodoo2**: https://github.com/dege-diosg/dgVoodoo2 (Official Freeware, direct GitHub release download)
- **nGlide**: https://www.zeus-software.com/downloads/nglide (Closed Freeware)
- **IndirectSound**: https://www.indirectsound.com/ (Closed Freeware)

## Unofficial Third-Party Builds

Require explicit confirmation before use:
- **WineD3D for Windows** (LGPL-2.1, third-party build): https://fdossena.com/?p=wined3d/index.frag
- **Mesa3D for Windows (`mesa-dist-win`)** (MIT, third-party build): https://github.com/pal1000/mesa-dist-win
- **DXVK-GPLAsync** (Zlib, unofficial fork): https://gitlab.com/Ph42oN/dxvk-gplasync
