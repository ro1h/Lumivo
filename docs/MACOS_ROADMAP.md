# macOS and Apple Silicon roadmap

**Status: Planned. Nothing in this document is implemented, built or tested yet.**
Lumivo currently runs on Windows x64 only. This page describes the gap and the
plan to close it. It will be updated as work lands; a feature is only listed as
available on macOS after it has run on real Apple Silicon hardware.

## Where the code base stands

Lumivo inherits a Windows-only engine from Veyra-NRVideo. A scan of `src/`
(files that include Direct3D 12, DXGI or `windows.h`) shows how deep the
coupling goes:

| Area | Windows-coupled files | Notes |
| --- | --- | --- |
| `src/gfx` | 19 of 20 | D3D12 device, swap chain, present, vendor SR/FG backends |
| `src/pipeline` | 29 of 36 | Enhancement graph and passes, HLSL compute shaders |
| `src/engine` | 24 of 33 | Engine controller, frame pacing, display handling |
| `src/ngx` | 16 of 28 | NVIDIA NGX (DLSS, RTX Video); no macOS equivalent |
| `src/source` | 14 of 20 | Media Foundation / DirectShow capture, D3D12VA decode |
| `src/sink` | 5 of 14 | WASAPI audio, recording |
| `src/ui` | 21 of 73 | Mostly Win32 integration around the Qt Quick UI |
| `src/core`, `src/parity` | 0 | Portable today |

The Qt Quick UI (`qml/`), the preset model and most of the settings code are
portable. The renderer, every upscaler and frame-generation backend, capture
and audio output are not. All shaders are HLSL compiled to DXIL.

Proprietary Windows runtimes (DLSS, RTX Video, XeSS, FSR, AMF) have no macOS
builds. On macOS, Lumivo would use Apple's own frameworks instead.

## Target architecture

The engine gets platform interfaces. Each interface has a Windows
implementation (moved from today's code, behaviour unchanged) and later a macOS
implementation. The Windows build never includes or links Apple SDKs, and the
macOS build never includes Windows headers.

| Interface | Windows implementation | macOS implementation (planned) |
| --- | --- | --- |
| `IRenderBackend` (device, textures, compute, present) | D3D12 | Metal |
| `IUpscaleBackend` | NVIDIA, Intel, AMD SR backends, NIS | MetalFX Spatial / Temporal, Core ML models |
| `IFrameGenBackend` | VFG, FSR FG, XeSS FG, RIFE (DirectML) | VideoToolbox frame interpolation (where the OS offers it), Core ML |
| `IVideoEnhanceBackend` | RTX Video / VFX | VideoToolbox super resolution (where the OS offers it) |
| `ICaptureSource` | Media Foundation, DirectShow, Windows Graphics Capture | AVFoundation (capture cards, cameras), ScreenCaptureKit (screen, window) |
| `IVideoDecoder` | FFmpeg + D3D12VA | FFmpeg + VideoToolbox |
| `IAudioOutput` | WASAPI | Core Audio |
| `IFrameOutput` | Virtual camera, OBS filter | Syphon, OBS plugin |
| `IHardwareInfo` | DXGI / vendor APIs | Metal device and IOKit queries |

Shaders: HLSL stays the source of truth. A build step converts the compute
shaders for Metal (for example DXC to SPIR-V, then SPIRV-Cross to MSL), and each
converted shader gets an image-comparison test against the D3D12 output.

## Presets

The preset names Native, Performance, Balanced, Quality, Ultra, Custom and Auto
are platform-neutral. On macOS each preset maps to the Apple backends above;
Auto picks a preset from measured GPU headroom on the running Mac, not from a
lookup table of assumed performance.

## Hardware dashboard

A dashboard shows what the running machine supports and what is active: GPU,
unified memory, supported backends, the active preset and measured frame times.
On Windows it reads the existing GPU and engine diagnostics. On macOS it would
read Metal device properties. It shows measured values only; no estimated or
benchmark numbers.

## Phases

| Phase | Scope | Status |
| --- | --- | --- |
| 0 | This analysis; build docs ([MACOS_BUILD.md](MACOS_BUILD.md)) | Completed |
| 1 | Introduce the interfaces on Windows; move the D3D12 code behind them with no behaviour change; CI proves Windows output is unchanged | Planned |
| 2 | CMake builds the portable core, UI and FFmpeg playback on macOS arm64 (software output) | Planned |
| 3 | Metal render backend and shader conversion; playback with MetalFX Spatial | Planned |
| 4 | AVFoundation and ScreenCaptureKit capture; Core Audio output | Planned |
| 5 | MetalFX Temporal, VideoToolbox and Core ML enhancement backends; presets and Auto | Planned |
| 6 | Syphon output, OBS plugin, signed and notarised `Lumivo.app` and `.dmg` | Planned |

Each phase needs testing on real Apple Silicon hardware before it is marked
completed. A `Lumivo-v<version>-macOS-arm64.dmg` is only published once phase 3
works on such hardware.

## What will not come to macOS

- NVIDIA DLSS, RTX Video and NVIDIA VFX, Intel XeSS, AMD FSR and AMF: no macOS runtimes.
- Windows-specific integrations: the DirectShow virtual camera, NVIDIA VRR
  profiles, HDMI bitstream passthrough via WASAPI.
