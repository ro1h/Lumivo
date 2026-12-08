<p align="center">
  <img src="assets/brand/lumivo-mark-1024.png" width="112" alt="Lumivo logo">
</p>

<h1 align="center">Lumivo</h1>

<p align="center"><strong>Beyond native resolution.</strong></p>

<p align="center">
  Free and open-source real-time video upscaling, AI frame generation and GPU-accelerated video enhancement.
</p>

<p align="center">
  <a href="https://github.com/ro1h/Lumivo/releases"><img src="https://img.shields.io/github/v/release/ro1h/Lumivo?include_prereleases&label=download&style=for-the-badge&color=5B8CFF" alt="Download Lumivo"></a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--only-8B6CFF" alt="License: GPL-3.0-only"></a>
  <img src="https://img.shields.io/badge/platform-Windows%2011%20x64-5B8CFF" alt="Platform: Windows 11 x64">
  <a href="https://github.com/ro1h/Lumivo/actions/workflows/windows-build.yml"><img src="https://github.com/ro1h/Lumivo/actions/workflows/windows-build.yml/badge.svg" alt="Windows build"></a>
</p>

<p align="center">
  <img src="assets/screenshots/home.png" width="860" alt="Lumivo home screen">
</p>

> [!IMPORTANT]
> Lumivo is in **alpha**. It is based on [Veyra-NRVideo](https://github.com/Likely7/Veyra-NRVideo) by Likely7 and the Veyra contributors and is developed independently. Expect rough edges, and please [report what you find](#reporting-bugs).

## What Lumivo does

Lumivo takes video from a file, a capture card, your screen or a stream, enhances it on the GPU in real time and shows the result in a low-latency Direct3D 12 player. It can upscale, reduce noise, generate extra frames, correct colour, convert SDR to HDR and export or record the result.

<p align="center">
  <img src="assets/screenshots/enhance.png" width="860" alt="Lumivo enhancement settings">
</p>

## Features

The full, sourced inventory is in [docs/FEATURE_STATUS.md](docs/FEATURE_STATUS.md). In short:

### Working

- **Sources:** local video and images (FFmpeg with AV1 via dav1d), network streams, capture cards (DirectShow/WASAPI), screen and window capture.
- **Upscaling:** NVIDIA RTX Video Super Resolution and DLSS/DLAA (with NVIDIA's runtimes), NVIDIA Image Scaling on any DirectX 12 GPU, AMD VideoSR.
- **Picture:** spatial anti-aliasing (FXAA, SMAA, MLAA), colour tools with curves, wheels and `.cube` LUTs, deinterlacing, RTX Video HDR.
- **HDR:** PQ/HLG handling, HDR10 and scRGB output, Dolby Vision RPU parsing.
- **Frame generation:** DLSS Frame Generation (RTX 40/50) and AMD FRC.
- **Output:** frame-paced D3D12 presentation with VRR support, offline export (NVENC or Media Foundation), live recording and instant replay, screenshots, a virtual camera for OBS and other apps, subtitles (SRT, ASS, PGS).
- **App:** 11 UI languages, performance diagnostics, update checks you can turn off.

### Experimental

- Neural noise reduction on NVIDIA (community-modified runtime) and AMD (HIP).
- Frame generation with NVIDIA Video Frame Generation, FSR, XeSS, RIFE (DirectML) and ANR.
- FSR 3.1 / FSR 4 and XeSS upscaling, beauty filters, dynamic HUD detection.
- PS5 Remote Play, Moonlight/Sunshine and Xbox streaming (optional build components, not in the default build).

### Future

- macOS on Apple Silicon (Metal, MetalFX, Core ML, VideoToolbox, ScreenCaptureKit). Not started; see the [macOS roadmap](docs/MACOS_ROADMAP.md).
- Signed in-app updates.
- A hardware dashboard showing what your GPU supports.

## Supported hardware

| GPU | What you get |
| --- | --- |
| NVIDIA RTX 20 – 50 | Most features. RTX Video SR, DLSS and DLSS Frame Generation need NVIDIA's runtimes; frame generation needs RTX 40/50. |
| AMD Radeon (DirectX 12) | AMD VideoSR and AMD FRC via the AMD driver; NIS, anti-aliasing, colour tools. Neural NR on RX 7000/9000 with HIP 7. |
| Intel Arc and other DirectX 12 GPUs | NIS, anti-aliasing, colour tools, playback, capture and export. XeSS with Intel's runtime. |

Lumivo has so far been tested on very few systems. [Hardware reports](https://github.com/ro1h/Lumivo/issues/new?template=hardware_report.yml) are very welcome.

## Requirements

- Windows 11 x64
- A Direct3D 12 GPU with a current driver
- Optional: NVIDIA, Intel or AMD runtimes for the features that need them (see [Known limitations](#known-limitations))

## Install

Download from the [Releases page](https://github.com/ro1h/Lumivo/releases):

| File | Use |
| --- | --- |
| `Lumivo-v<version>-Windows-x64-Setup.exe` | Installer (per-user, no administrator rights needed) |
| `Lumivo-v<version>-Windows-x64-Portable.zip` | Portable: unzip anywhere and run `Lumivo.exe` |
| `SHA256SUMS.txt` | Checksums to verify your download |

Verify a download in PowerShell:

```powershell
Get-FileHash .\Lumivo-v0.1.0-alpha-Windows-x64-Setup.exe -Algorithm SHA256
```

Compare the hash with the line in `SHA256SUMS.txt`. Releases are built by [GitHub Actions](.github/workflows/windows-build.yml) and carry a build-provenance attestation (`gh attestation verify <file> -R ro1h/Lumivo`).

The installer and the executables are not code-signed yet, so Windows SmartScreen may warn on first start. Details: [docs/WINDOWS_INSTALLER.md](docs/WINDOWS_INSTALLER.md).

**Updates.** Lumivo checks GitHub Releases at startup and tells you when a newer version exists. It never downloads or runs anything by itself. Turn the check off, or switch between the **Stable** and **Beta** channels, under *Settings › About*.

## Build from source

Lumivo builds with MSVC 2022, CMake, Ninja, Qt 6.8.3 and vcpkg. See [docs/BUILDING.md](docs/BUILDING.md). The CI workflow [`.github/workflows/windows-build.yml`](.github/workflows/windows-build.yml) is the authoritative recipe.

## Known limitations

- **Proprietary runtimes are not bundled.** NVIDIA DLSS, RTX Video and Video Effects, Intel XeSS and AMD FidelityFX runtimes cannot be redistributed by this project (or have not been cleared for it yet). Features that need them stay unavailable until the runtime is present.
- **Windows only.** macOS and Linux desktop builds do not exist yet.
- **Not code-signed.** Expect a SmartScreen prompt.
- **No in-place updater yet.** The signed updater is disabled until a release-signing key is set up; install updates manually.
- Some technical notes in `docs/` are still in Chinese, as written upstream.
- Performance depends heavily on GPU, driver and source. Submitted FPS is not the same as display FPS or end-to-end latency.

## Roadmap

| Version | Focus |
| --- | --- |
| 0.1.0-alpha | First Lumivo build: new identity, installer and portable package, update channels. |
| 0.1.0-beta | Fixes from alpha feedback, wider hardware testing, English documentation. |
| 0.1.0 | First stable release. |
| 0.2.0 | Hardware dashboard, signed in-app updates, start of the macOS platform layer. |
| 1.0.0 | Stable feature set across NVIDIA, AMD and Intel. |

## Reporting bugs

1. Check the [existing issues](https://github.com/ro1h/Lumivo/issues).
2. In Lumivo, open *Settings › About › Diagnostic info* and click **Copy**. The text contains your Lumivo, Windows and GPU versions and engine statistics; your user folder and account name are masked. Lumivo collects no telemetry.
3. Open a [bug report](https://github.com/ro1h/Lumivo/issues/new?template=bug_report.yml) and paste it.

Security issues: please report privately, see [SECURITY.md](SECURITY.md).

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md) first.

## Credits

- **[Veyra-NRVideo](https://github.com/Likely7/Veyra-NRVideo)** by Likely7 and the Veyra contributors. Lumivo is based on their work and most of the code comes from it.
- FFmpeg, dav1d, libass, libdovi, Qt, OpenSSL, and the other projects listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- NVIDIA, AMD and Intel for their SDKs; their runtimes remain under their own licences.

## License

Lumivo is free software under the [GNU General Public License v3.0 only](LICENSE), with the additional permissions described in [NOTICE.md](NOTICE.md). Third-party components keep their own licences; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

NVIDIA, RTX, DLSS, AMD, FidelityFX, Intel, XeSS, Windows and other names are trademarks of their respective owners. Lumivo is not affiliated with or endorsed by them.
