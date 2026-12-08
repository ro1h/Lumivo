# Lumivo feature status

Last reviewed: 2026-12-08. Applies to the current `main` source tree.

This page is the reference inventory for what Lumivo can and cannot do today. The README and issue templates should link here rather than repeat claims. When a feature changes status, update this page in the same pull request.

## Read this first

- **Lumivo is based on [Veyra-NRVideo](https://github.com/Likely7/Veyra-NRVideo)** by Likely7 and the Veyra contributors and is developed independently from it. The code comes from Veyra 2.2.x. Upstream release notes and development logs live in the upstream repository; links below marked *(upstream)* point there.
- **No Lumivo release has been published yet.** "Available" below means the feature is implemented in this tree **and** was included in the upstream Veyra 2.2.x release packages. It does not mean a Lumivo build has been validated on your hardware.
- **Lumivo's version numbering restarts at 0.1.0** (`CMakeLists.txt`, `project(lumivo VERSION 0.1.0 ...)`); the code base corresponds to upstream Veyra 2.2.5.
- **Windows only.** No macOS, Metal, Core ML, VideoToolbox or Apple Silicon code exists in the tree; a search of `src/`, `include/` and `apps/` finds none. On non-Windows systems the root `CMakeLists.txt` builds only the Linux OBS filter (`linux/obs`) and returns.
- Performance numbers in upstream release notes were measured by upstream developers, mostly on a single RTX 5070 system. This page deliberately quotes none of them.

### Status definitions

| Status | Meaning |
|---|---|
| **Available** | Implemented in this tree and included in the upstream Veyra 2.2.x release packages without an "experimental" label. |
| **Experimental** | Implemented, but labelled experimental in the UI or notices, behind an experimental build flag, dependent on community-modified or not-bundled runtimes, or only built when an optional component is enabled. Expect rough edges. |
| **Planned** | Not implemented. No code exists in this tree. |
| **Not shipped** | Code or prototypes exist on upstream branches or locally, but they were never part of a release and are not planned for Lumivo now. |

### Sources used

Each row names the file its claim comes from. Abbreviations:

- **CML**: `CMakeLists.txt`
- **CI**: `.github/workflows/windows-build.yml` and `scripts/ci/fetch-sdks.ps1`
- **ES**: `include/lumivo/engine/EnhancementSettings.h`
- **EA**: `include/lumivo/ui/EffectAvailability.h`
- **HW**: `src/ui/bridge/Hardware.cpp` (`scanEffectCapabilities`)
- **FG**: `src/ui/bridge/FrameGeneration.cpp` (`fgBackendChoices`, `fgProviderText`)
- **PREF**: `src/ui/bridge/Preferences.cpp` (`readComponentList`)
- **TPN**: `THIRD_PARTY_NOTICES.md`
- **README**: [README.md](https://github.com/Likely7/Veyra-NRVideo/blob/main/README.md) *(upstream)*
- **RN224 / RN225**: [RELEASE_NOTES_2.2.4.md](https://github.com/Likely7/Veyra-NRVideo/blob/main/docs/RELEASE_NOTES_2.2.4.md) / [RELEASE_NOTES_2.2.5.md](https://github.com/Likely7/Veyra-NRVideo/blob/main/docs/RELEASE_NOTES_2.2.5.md) *(upstream)*
- **STATUS**: [CURRENT_STATUS.md](https://github.com/Likely7/Veyra-NRVideo/blob/main/docs/CURRENT_STATUS.md) *(upstream)*
- **AGENTS**: [AGENTS.md](https://github.com/Likely7/Veyra-NRVideo/blob/main/AGENTS.md) *(upstream)*

---

## System requirements

| Requirement | Detail | Source |
|---|---|---|
| Operating system | Windows 11 x64. Some upstream code paths check Windows 11 specifically (for example FSR 4 frame generation needs Windows 11 unless the opt-in Windows 10 unlock is enabled). Windows 10 is not a supported target. | README ("Windows 11 x64 and DirectX 12 are required"), EA (`win11`, `fsr4Win10Unlocked`) |
| Graphics API | Direct3D 12. The video pipeline renders with native D3D12; the UI is Qt Quick. | README, AGENTS ("Windows x64, C++20, D3D12, Qt/QML") |
| GPU | A DirectX 12 GPU. Which effects you get depends on vendor and generation; see the [hardware matrix](#hardware-matrix). | EA, HW |
| Drivers | Installed separately by the user. AMD NR needs the HIP 7 driver runtime (`amdhip64_7.dll`). AMD FRC and AMD VideoSR use the AMF runtime that ships with the AMD driver. | README, HW, PREF |
| UI toolkit | Qt 6.8.3 (bundled with packages). | CI (`QT_VERSION: '6.8.3'`), AGENTS |
| macOS / Apple Silicon | Not supported. Planned; see below. | No Apple code in tree |
| Linux | Only the OBS filter module (`linux/obs`). The desktop app does not build on Linux. | CML, `docs/OBS_FILTER.md` |

---

## Available

Implemented and included in upstream Veyra 2.2.x releases.

### Sources and inputs

| Feature | Notes | Source |
|---|---|---|
| Local video and image playback | FFmpeg 9.0.2 (patched) with dav1d for AV1. Files can be dropped onto the window. Playback speed 1x–3x for files. | README, CI, `src/source/MediaFileSource.cpp` |
| Network playback | Direct links and network streams (RTP/UDP multicast listed in upstream notes). | STATUS (2.2.0 section), `qml/Lumivo/NetworkSourceDialog.qml` |
| Capture cards (DirectShow/WASAPI) | Device, resolution, frame rate, pixel format and audio input selection; colour range and transfer must match the signal. Built-in capture-format guide. | README, `src/source/CaptureCardSource.cpp` |
| Magewell Pro Capture low-latency path | Needs the Magewell MWCapture SDK at build time (`LUMIVO_MAGEWELL_SDK_DIR`); the runtime DLL ships in packages. **Not compiled in the CI build.** | CML, TPN ("Magewell MWCapture SDK") |
| Elgato HDR control, GC573 HDMI LPCM 5.1/7.1 | Vendor-specific capture controls. | TPN ("Elgato MK.2 capture control"), RN224 |
| Screen and window capture | Windows Graphics Capture. Do not capture Lumivo itself. | README, TPN ("Win32CaptureSample"), `src/source/ScreenCaptureSource.cpp` |
| PS5 / PS4 Remote Play | Local pairing, saved consoles, PSN remote streaming, controller features. **Optional build component** (`LUMIVO_ENABLE_REMOTEPLAY`, default OFF; combined binary also subject to AGPL-3.0 via chiaki-ng). Included in upstream releases; **not compiled in the CI build.** | CML, README, TPN ("PS5 Remote Play / chiaki-ng"), `docs/PSN_REMOTE_STREAMING.md` |
| PC streaming (Moonlight protocol to a Sunshine host) | Users install Sunshine themselves; it is not bundled. **Optional build component** (`LUMIVO_ENABLE_MOONLIGHT`, default OFF); **not compiled in the CI build.** | CML, README, TPN ("Moonlight / GameStream streaming core") |

### Enhancement

| Feature | Hardware | Source |
|---|---|---|
| RTX Video Super Resolution (standard, high-bitrate, deblur 1:1) | NVIDIA RTX. Streaming family needs RTX 30 or newer. | ES (`VideoSrFamily`), HW (`sr1`–`sr23`) |
| RTX Video HDR (SDR to HDR) | NVIDIA RTX. | README, TPN ("RTX Video HDR") |
| DLSS Super Resolution and DLAA | NVIDIA RTX (`nvngx_dlss.dll`). DLSS 4 / 4.5 transformer models selectable. | ES (`kDlssSrModelCount`), HW (`sr0`) |
| NVIDIA Image Scaling (NIS) | Any DirectX 12 GPU; shaders built from source. | ES (`kVideoSrNis`), HW, TPN ("NVIDIA Image Scaling") |
| AMD VideoSR (AMF) | AMD GPUs, uses the AMF runtime from the AMD driver. | ES (`kVideoSrAmf10`), HW, TPN ("AMD VideoSR") |
| Dual SR and Smart SR | Two SR passes; Smart SR applies standard RTX VSR on live SDR sources. | ES (`dualSrEnabled`, `smartSr`) |
| Spatial anti-aliasing (FXAA, SMAA, MLAA) | Any DirectX 12 GPU. | README, TPN ("Spatial anti-aliasing") |
| Colour tools | Basic adjustments, curves, mixer, wheels, `.cube` LUTs, colour presets. | README, `src/engine/ColorLut.cpp` |
| Deinterlacing | Optional LGPL FFmpeg module, ON by default. | CML (`LUMIVO_ENABLE_DEINTERLACE`) |
| HDR handling and Dolby Vision | Explicit PQ/HLG/709 handling, HDR10/scRGB output, Dolby Vision RPU parsing via libdovi (ON by default; included in CI). | CML (`LUMIVO_ENABLE_LIBDOVI`), ES (`HdrOutputMode`), `docs/DOLBY_VISION.md` |
| List mode and Node mode | Ordered effect list and an executable node-chain editor sharing one engine. Node mode cannot export offline. | README, `docs/ARCHITECTURE.md` |
| NR/HUD protection regions | Exclude regions (HUD, subtitles) from NR or frame generation. | README, ES (`ExclusionContent`, `HudProtectMode`) |

### Frame generation

| Backend | Hardware | Source |
|---|---|---|
| DLSS Frame Generation | NVIDIA RTX 40 / 50 with the NVIDIA runtime (`nvngx_dlssg.dll`). RTX 30 and RTX 40 multi-frame rely on community unlocks; see Experimental. | FG, HW (`dlss`), TPN |
| AMD FRC (AMF, 2X) | AMD GPUs; runtime comes with the AMD driver, never shipped by Lumivo. | FG, PREF, EA (`AmdFrc`) |

VFG, FSR, XeSS, RIFE and ANR frame generation are listed under Experimental because upstream labels them experimental in the UI or notices.

### Output, recording and integration

| Feature | Notes | Source |
|---|---|---|
| Native D3D12 presentation and frame pacing | Fixed-refresh pacing (`DisplayLockedPacing`), VRR option, DXGI scanout telemetry (submitted FPS, scanout FPS, 1% low). Submitted FPS is not physical display FPS or end-to-end latency. | AGENTS, RN224, `include/lumivo/engine/DisplayLockedPacing.h` |
| Offline video export (List mode only) | Queue, trimming, MP4/MKV, multiple audio and subtitle tracks; NVENC, or Media Foundation hardware encoders. | README, `src/sink/NvencD3D12Encoder.cpp`, `src/sink/MfVideoEncoder.cpp` |
| Live recording and instant replay | Manual recording and replay buffer of the processed picture. | STATUS, RN225, `src/sink/NvencLiveEncoder.cpp` |
| Screenshots and image export | SDR and HDR. | README, RN224, `src/sink/ImageExportSink.cpp` |
| Virtual camera (DirectShow) | Outputs the processed picture to OBS and other apps; SDR NV12 only (HDR is converted to SDR at that boundary); video only, no audio. Installing the system component requires a Windows administrator prompt. Built in CI. | STATUS ("虚拟摄像机"), CI, `src/virtualcam/` |
| OBS Game Capture compatibility mode | Setting that switches the UI to a capture-friendly renderer. | README |
| Subtitles | SRT/ASS (libass)/PGS, embedded tracks, styling; composited after enhancement and frame generation. | README, RN225, CI (libass) |
| Audio | WASAPI output, capture audio monitoring, HDMI bitstream passthrough (Dolby/DTS). | `src/sink/`, `docs/HDMI_BITSTREAM_PASSTHROUGH.md` |
| CLI arguments and local IPC | Media arguments, single-instance forwarding, local NDJSON IPC. | RN224, `docs/CLI_AND_IPC_PROTOCOL.md` |
| Portable ZIP updater | Verifies an Ed25519-signed manifest before updating. Lumivo's update endpoint points to `ro1h/Lumivo`; no Lumivo update manifest has been published yet. | STATUS, TPN ("Portable ZIP updates") |
| Localisation | 11 UI languages (Simplified and Traditional Chinese, English, Japanese, Korean, Spanish, French, German, Brazilian Portuguese, Russian, Turkish). | RN224, `i18n/catalog.json` |
| Performance diagnostics | GPU stage timing, load, diagnostic report. | README, `docs/PERF_DIAGNOSTICS.md` |

---

## Experimental

### Enhancement

| Feature | Why experimental | Hardware | Source |
|---|---|---|---|
| NR neural enhancement (NVIDIA, "DLSS NR") | Built only with `LUMIVO_ENABLE_EXPERIMENTAL_DLSSNR` (enabled in CI and upstream releases). Uses **community-modified** NVIDIA runtimes (ShortFuse SF 310.9.16 for RTX 20–50) or the NVIDIA original (RTX 50 only). Not endorsed by NVIDIA. The UI labels the NR section "experimental". | NVIDIA RTX 20–50 (SF runtime); RTX 50 (NVIDIA original) | CML, HW (`nr2`, `nr3`), TPN ("DLSS NR ..."), `qml/Lumivo/ProPage.qml`, `qml/Lumivo/SettingsPage.qml` |
| AMD NR | Labelled "experimental" in the UI. Needs the HIP 7 driver runtime. Inference is capped at an internal 1080p pixel budget. | AMD RX 7000 / RX 9000 | README, HW (`nr4`), `qml/Lumivo/NrLayerEditor.qml` |
| FSR upscaling (FSR 3.1 / FSR 4) | Notices call the FSR backends experimental; needs AMD's signed FidelityFX DLLs in `runtime_local/amd/fidelityfx/`. | Any DirectX 12 GPU (FSR 3.1); FSR 4 depends on the provider | HW (`sr5`), TPN ("AMD FidelityFX FSR SDK") |
| FSR 4 ML upscaling on Intel Arc | Needs a user-supplied `amdxcffx64.dll`; Lumivo never redistributes it. | Intel Arc only | ES (`kVideoSrFsr4`), HW |
| XeSS super resolution | File playback only (not live sources or stills). Needs Intel XeSS runtime DLLs. | Any DirectX 12 GPU | ES (`videoSrAvailableForSource`), HW |
| Beauty (face restore, skin smoothing) | Labelled "experimental" in the UI. | Not documented per vendor | `qml/Lumivo/ProPage.qml`, TPN ("Beauty node") |
| Dynamic HUD detection, NR picture style, auto mask, UI-text correction | Each labelled experimental, default off. | - | `qml/Lumivo/DynamicHudRow.qml`, `qml/Lumivo/NrLayerEditor.qml` |
| GPU DIS optical flow | Notices section titled "experimental". | Any DirectX 12 GPU | TPN ("GPU DIS optical flow"), ES (`OpticalFlowBackend::GpuDis`) |
| Dolby Vision Profile 7 enhancement-layer merge | Labelled experimental in the UI. | - | `qml/Lumivo/ProDisplayPanel.qml` |

### Frame generation

| Backend | Why experimental | Hardware | Source |
|---|---|---|---|
| VFG, native CUDA (NVIDIA Video Effects SDK) | Listed as experimental in the component list. Needs NVIDIA's Video Effects runtime and CUDA driver headers at build time. 2X–8X. | NVIDIA RTX 30 / 40 / 50 | EA (`Vfg`), PREF, TPN ("NVIDIA Video Frame Generation"), CI (CUDA headers) |
| VFG "performance optimized" (DirectML + HLSL) | Listed as experimental in the component list. Default on since upstream 2.2.4; mandatory on AMD, optional on NVIDIA. **Still needs NVIDIA's `nvVFXVideoFrameGeneration.dll` model DLL** plus ONNX Runtime/DirectML at run time. | AMD GPUs; NVIDIA RTX 30 / 40 / 50 | EA (`AmdVfg`), FG, PREF, `src/pipeline/VfgAmdDmlBackend.cpp`, RN224 |
| FSR 3.1 frame generation (2X) | Experimental per notices. | NVIDIA, AMD, Intel | FG, TPN |
| FSR 4 ML frame generation (2X) | Experimental per notices; falls back to FSR 3.1 when the driver lacks support. Windows 11, or Windows 10 with an opt-in experimental unlock. | AMD RX 9000 | EA (`Fsr4`), FG, `qml/Lumivo/SettingsPage.qml` |
| Intel XeSS frame generation | Labelled "Intel XeSS (experimental)" in the menu. 2X native; 3X/4X through an unlock are themselves experimental. | Intel native; cross-vendor 2X | FG, TPN ("Intel XeSS / XeLL") |
| RIFE (ONNX Runtime DirectML, 2X/3X) | Labelled experimental; runtime and models are not bundled (on-demand download of about 250 MB, or manual install to `runtime/rife`). | Any DirectML GPU | FG, PREF, `docs/RIFE_DIRECTML.md` |
| ANR FG (2X–6X) | Labelled "experimental, lower quality". Third-party runtime downloaded on demand from Apex Compute; its core licence is unclear and it is not redistributed. | Any DirectX 12 GPU | FG, PREF, [ANR_FG_EXPERIMENT_2026-11-12.md](https://github.com/Likely7/Veyra-NRVideo/blob/main/docs/ANR_FG_EXPERIMENT_2026-11-12.md) *(upstream)* |
| DLSS Frame Generation on RTX 30 | Community "Ampere unlock" port. | NVIDIA RTX 30 | TPN ("RTX 30 (sm_86) Ampere path"), CML |
| DLSS multi-frame generation on RTX 40 | Community multi-frame unlock port. | NVIDIA RTX 40 | TPN ("RTX 40 series DLSS multi-frame unlock") |

### Sources and integrations

| Feature | Why experimental | Source |
|---|---|---|
| Xbox home streaming | Unofficial, not affiliated with Microsoft; labelled "experimental" in the UI. Optional build component (`LUMIVO_ENABLE_XBOX`, default OFF); not compiled in the CI build. | CML, README, TPN ("Xbox home streaming (unofficial)"), `qml/Lumivo/CineBar.qml` |
| Blackmagic DeckLink native capture | Only built when `LUMIVO_DECKLINK_SDK_DIR` points to the external DeckLink SDK; not set in CI. | CML |
| GameSub audio-fingerprint subtitles (radio, podcasts, lyrics, game HUDs) | Optional data packages; absent from the CI build. | RN224, RN225, CI (`CI-BUILD.txt`: "optional audio packages are absent") |
| Live subtitle translation | Local speech recognition; models and CPU runtimes downloaded on demand. | STATUS (2.2.0), TPN ("Live subtitle translation") |
| Linux OBS filter | Separate module, small feature set: 3D LUT, colour grade, FXAA, sharpen. Not the desktop app. | `docs/OBS_FILTER.md`, `.github/workflows/obs-filter-checks.yml` |

---

## Planned

Nothing in this section has any code in the tree. Dates are not promised; see [ROADMAP.md](../ROADMAP.md).

| Item | Notes |
|---|---|
| Native macOS app for Apple Silicon | The renderer, capture, effects and UI integration are Windows/D3D12-specific today, so this is a port, not a recompile. |
| Metal rendering backend | Prerequisite for macOS. |
| Core ML inference | Candidate path for ML-based upscaling, denoising and frame generation on Apple Silicon. |
| VideoToolbox decode/encode | Hardware decode and export on macOS. |
| macOS capture (AVFoundation / ScreenCaptureKit) | Capture cards and screen capture on macOS. |
| Syphon output | macOS equivalent of the Windows virtual camera for OBS and similar apps. |

NVIDIA-only features (DLSS, RTX Video SR/HDR, NVIDIA NR, CUDA VFG) and the AMD AMF/HIP features cannot be ported to macOS. A macOS build would offer a different, smaller effect set.

## Not shipped

| Item | Source |
|---|---|
| Lecram NR runtime lines, AverMedia diagnostics, native audio-driver prototype, legacy 1080i work | AGENTS, STATUS, RN224 ("remain on isolated branches") |
| NVIDIA FRUC | Removed; nothing built or packaged. TPN ("NVIDIA FRUC") |

---

## Hardware matrix

Derived from `include/lumivo/ui/EffectAvailability.h` and `src/ui/bridge/Hardware.cpp`. "Runtime" means a DLL that must be present in the package or the driver. GPU generation is detected partly from the adapter name (`Hardware.cpp`), so unusual adapter names may be misdetected.

| Feature | NVIDIA RTX 20 | NVIDIA RTX 30 | NVIDIA RTX 40 | NVIDIA RTX 50 | AMD RX 7000 | AMD RX 9000 | Other AMD (DX12) | Intel Arc |
|---|---|---|---|---|---|---|---|---|
| RTX Video SR (standard, high bitrate, deblur) | Yes | Yes | Yes | Yes | – | – | – | – |
| RTX Video SR streaming family | – | Yes | Yes | Yes | – | – | – | – |
| RTX Video HDR | Yes | Yes | Yes | Yes | – | – | – | – |
| DLSS SR / DLAA | Yes | Yes | Yes | Yes | – | – | – | – |
| NVIDIA NR (community SF runtime) | Exp. | Exp. | Exp. | Exp. | – | – | – | – |
| NVIDIA NR (NVIDIA original runtime) | – | – | – | Exp. | – | – | – | – |
| AMD NR (needs HIP 7) | – | – | – | – | Exp. | Exp. | – | – |
| NIS | Yes | Yes | Yes | Yes | Yes | Yes | Yes | Yes |
| AMD VideoSR (AMF) | – | – | – | – | Yes | Yes | Yes | – |
| FSR 3.1 SR / FG | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. |
| FSR 4 FG | – | – | – | – | – | Exp. | – | – |
| FSR 4 SR (user-supplied DLL) | – | – | – | – | – | – | – | Exp. |
| XeSS SR (files only) / XeSS FG | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. |
| DLSS Frame Generation | – | Exp. (unlock) | Yes (multi-frame: Exp.) | Yes | – | – | – | – |
| VFG native CUDA | – | Exp. | Exp. | Exp. | – | – | – | – |
| VFG DirectML + HLSL | – | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. | – |
| AMD FRC (AMF) | – | – | – | – | Yes | Yes | Yes | – |
| RIFE (DirectML) | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. |
| ANR FG | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. | Exp. |

Notes:

- "Yes" means available in upstream releases. It is not a statement that the combination was tested by Lumivo; upstream testing was mostly on an RTX 5070, with AMD discrete GPUs (RX 7000/9000) validated mainly through community reports (RN225, "Known limits").
- `AGENTS.md` contains an older rule saying the DirectML VFG backend is AMD-only. The code (`EffectAvailability.h`, `FrameGeneration.cpp`) and upstream 2.2.4 notes allow it on NVIDIA RTX 30/40/50 as well. This page follows the code.
- Intel GPUs fall under the "cross-vendor" gate (vendor `0x8086`) and get NIS, FSR, XeSS, RIFE and ANR. No Intel-specific NR or frame-generation backend exists.
- The upstream release packages were split into NVIDIA and AMD builds (RN224).
- Encoding uses NVENC on NVIDIA and Media Foundation hardware encoders otherwise (`src/sink/VideoEncoderFactory.cpp`); per-vendor encoder coverage is not documented upstream, so it is not listed in the matrix.

---

## Proprietary runtimes and what the CI build lacks

Source Git contains **no** proprietary SDK binaries, runtimes or models (README, AGENTS). The CI workflow fetches **headers and import libraries only** for the DLSS SDK, XeSS SDK, FidelityFX SDK, AMF SDK, nv-codec-headers and Optical Flow SDK (CI, `fetch-sdks.ps1`), and produces a portable ZIP named `*-win64-ci-no-gpu-runtimes`. Its `CI-BUILD.txt` states that DLSS, XeSS and other proprietary GPU runtimes, RIFE models and optional audio packages are absent.

| Feature | Runtime needed | In CI artifact? | Where it comes from |
|---|---|---|---|
| DLSS SR / DLAA / DLSS FG | `nvngx_dlss.dll`, `nvngx_dlssg.dll` | No | NVIDIA runtime; packaged separately |
| RTX Video SR / RTX Video HDR | `nvngx_vsr.dll`, `nvngx_truehdr.dll`, Video Effects runtime | No | NVIDIA RTX Video SDK runtime |
| NVIDIA NR | `nvngx_dlssnr.dll` (community-modified or NVIDIA original) | No | Community or NVIDIA runtime; not NVIDIA-endorsed in the community case |
| VFG (CUDA and DirectML variants) | `nvVFXVideoFrameGeneration.dll`, NVIDIA Video Effects runtime; ONNX Runtime + DirectML for the DirectML variant | No | NVIDIA Video Effects SDK runtime |
| XeSS SR / FG | `libxess*.dll`, `libxess_fg.dll`, `libxell.dll` | No | Intel XeSS SDK (redistributable under Intel's licence) |
| FSR SR / FG | Signed FidelityFX loader and provider DLLs | No | AMD FidelityFX SDK |
| FSR 4 SR on Intel Arc | `amdxcffx64.dll` | No | User-supplied; never redistributed |
| AMD NR | AMD NR provider runtime + driver HIP 7 | No | Provider runtime packaged separately; HIP from the AMD driver |
| AMD FRC, AMD VideoSR | AMF runtime (`amfrt64.dll`) | n/a | Ships with the AMD driver |
| RIFE | ONNX Runtime DirectML, DirectML, RIFE ONNX models | No | On-demand download (about 250 MB) or manual install |
| ANR FG | ANR runtime | No | On-demand download from Apex Compute |
| Magewell low-latency capture | `LibMWCapture.dll` + SDK at build time | Not compiled | Magewell SDK |
| PS5, PC (Moonlight), Xbox streaming | Not runtimes; optional build components | Not compiled | Enable `LUMIVO_ENABLE_REMOTEPLAY`, `LUMIVO_ENABLE_MOONLIGHT`, `LUMIVO_ENABLE_XBOX` |
| GameSub subtitle databases | Data packages | No | Separate download |

What does work in the CI build without extra runtimes: playback (FFmpeg, dav1d, libass, libdovi), capture cards through DirectShow, screen capture, colour tools and LUTs, anti-aliasing, NIS, deinterlacing, HDR and Dolby Vision handling, export and recording through the GPU driver's encoders, the virtual camera, and the AMF-based AMD features (driver runtime).

Licensing of runtimes is described in [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md) and [NOTICE.md](../NOTICE.md). Lumivo's own code is GPL-3.0-only with the Section 7 SDK linking permissions in `NOTICE.md`.

## Known limitations (from upstream)

- Windowed mode under heavy GPU load can drop frames during DWM composition; fullscreen independent flip is not affected (RN224, RN225).
- Real-console Xbox long runs, console/VRR capture, RTX 30/40 community NR/FG paths, FSR 4 ML hardware coverage and some NR TDR/VRAM-growth reports remain unverified or unresolved (README "Limitations").
- Node mode does not support offline export (README).
- Capture cards deliver only final pixels. Estimated optical flow is not equivalent to a game's native motion vectors, and frame interpolation must wait for the next real frame, which adds latency (AGENTS).
