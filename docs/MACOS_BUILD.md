# Lumivo on macOS (Apple Silicon)

**Status: early, CI-verified, not yet tested on a physical Mac.** Lumivo for
macOS is a native arm64 app (`Lumivo.app`, macOS 14 or later) that plays local
videos and UVC capture devices and upscales them in real time on the Mac's GPU.
It is built and tested by the `macOS portable checks` workflow on GitHub's
Apple Silicon runners. Those runners are virtual machines, so everything below
marked *untested* needs a physical Mac before it can be called working.

The Windows player (Direct3D 12, NVIDIA / AMD / Intel backends) is unchanged.
The two share the Qt Quick component library and theme (`qml/Lumivo`); the
Mac app has its own engine (`src/mac`) and window (`qml/LumivoMac`).

## What the Mac app does

| Area | How | Status |
| --- | --- | --- |
| Upscaling engine: MetalFX | `MTLFXSpatialScaler`, plus adaptive sharpening | Runs on CI (M1 VM); checked against Lanczos |
| Upscaling engine: Metal | Own compute kernels: Catmull-Rom (Performance), Lanczos-2 (Balanced), Lanczos-3 with anti-ringing (Quality), contrast-adaptive sharpening | Runs on CI; matches a CPU reference within 2/255 |
| Automatic | MetalFX when the GPU has it, else Metal; adaptive performance steps the preset down when the GPU needs more than 75% of a refresh or the Mac reports serious heat | Selection checked on CI; adaptive behaviour untested on hardware |
| Core ML AI | Not built yet, so not offered in the app | Planned |
| Local video | AVPlayer (hardware decode through VideoToolbox, audio clock keeps A/V in sync), `AVPlayerItemVideoOutput` frames pulled for the display time | End-to-end on CI: 720p60 → 1440p at 60 fps |
| Capture cards (PS5 / Xbox via HDMI capture, Elgato and other UVC devices) | `AVCaptureSession`, best format up to 4K preferring 60 fps, newest-frame-only queue, capture-card HDMI audio monitored (the microphone is never used instead) | **Untested**: CI runners have no capture devices |
| Zero copy | IOSurface-backed `CVPixelBuffer` → `CVMetalTextureCache` → Metal; output shared with Qt's Metal renderer | In the CI path |
| Output | Fit window, 1080p, 1440p, 4K, 1.5×/2×/3×/4× of the input, custom; aspect ratio kept (landscape and portrait) | In the CI path |
| Before/after | Split view: bilinear stretch vs. the selected engine, draggable divider | On CI (smoke test) |
| Performance overlay | Input/output resolution and fps, upscaled fps, GPU time per frame, pickup-to-GPU-done latency, dropped frames, engine, memory, thermal state. Measured values only | On CI (smoke test prints them) |
| OBS | "Clean output" hides every control so OBS window capture sees only the picture; fullscreen with F | Untested with OBS |
| Virtual camera | Not implemented on macOS (a CoreMediaIO camera extension needs Apple signing) | Not offered |
| Recording | Not implemented on macOS yet | Not offered |

## End-to-end on GitHub's Apple Silicon runner

Every CI run plays a 1280×720 60 fps H.264 clip (encoded on the runner with
VideoToolbox) in the real `Lumivo.app` window, upscaled to 2560×1440, and
fails unless the requested engine and size are what actually ran. Run of
2026-12-11 on Apple M1 (Virtual), macOS 15.8:

| Engine setting | Ran as | Upscaled fps | GPU ms / frame | Pickup → GPU done | Dropped in 5 s |
| --- | --- | --- | --- | --- | --- |
| Automatic | MetalFX spatial | 60.5 | 4.4 | 5.0 ms | 1 |
| MetalFX | MetalFX spatial | 59.9 | 4.9 | 5.6 ms | 6 |
| Metal (Balanced) | Lanczos-2 + sharpening | 60.1 | 8.8 | 9.3 ms | 0 |
| Before/after split | MetalFX + bilinear half | 54.1 | 6.6 | 7.2 ms | 0 |

The same run builds the DMG and starts the app from the mounted DMG. The
shared QML interface tests also run on macOS, report-only: 390–392 of 393
pass per run, the failures being timing-sensitive click/layout tests that
differ from run to run on the virtual machine (all 393 pass on Windows).

## Engine benchmark on GitHub's Apple Silicon runner

GPU time per frame from `lumivo_mac_upscale_bench` on **Apple M1 (Virtual),
"Apple Paravirtual device", macOS 26.7**, sharpening 35%. GPU work only:
decode, capture and display are not included. A virtual GPU is slower and
noisier than a real one, so treat this as a lower bound, not a promise.

| Input → output | Engine | GPU ms (median) | GPU ms (p95) |
| --- | --- | --- | --- |
| 720p → 1080p | MetalFX spatial | 2.71 | 5.72 |
| 720p → 1080p | Metal Catmull-Rom | 5.04 | 8.07 |
| 720p → 1080p | Metal Lanczos-2 | 5.45 | 6.98 |
| 720p → 1080p | Metal Lanczos-3 | 7.46 | 13.32 |
| 720p → 1440p | MetalFX spatial | 4.21 | 8.66 |
| 720p → 1440p | Metal Catmull-Rom | 5.30 | 6.98 |
| 720p → 1440p | Metal Lanczos-2 | 6.80 | 11.16 |
| 720p → 1440p | Metal Lanczos-3 | 13.05 | 18.80 |

Every workflow run repeats the full table (also 1080p → 1440p, 1080p → 4K,
1440p → 4K) in its job summary and in the `macos-engine-bench` artifact
(`bench.json`). Run it on your own Mac to get real numbers:

```sh
out/mac/macos/lumivo_mac_upscale_bench --json bench.json
```

## Needs a physical Mac before it can be called working

- Capture cards: device listing, 1080p60 / 4K30 format choice, HDMI audio, latency.
- 1080p60 → 1440p60 and 1080p60 → 4K60 sustained, per chip (M1 … M5, Pro/Max/Ultra).
- Fullscreen frame pacing on ProMotion and external displays.
- Thermal behaviour and adaptive performance over long sessions.
- Camera / microphone permission prompts in the signed, packaged app.
- OBS window capture of the clean output.

## Install (DMG)

Each workflow run uploads `Lumivo-v<version>-macOS-arm64.dmg` as the
`Lumivo-macOS-arm64` artifact. Open the DMG and drag Lumivo to Applications.
No Xcode, Python, Homebrew or Terminal is needed. Until the app is signed with
a Developer ID it is ad-hoc signed: the first time, right-click Lumivo and
choose Open.

## Build from source

| Component | Version |
| --- | --- |
| Hardware | Apple Silicon (arm64). Intel Macs and Rosetta are not supported. |
| macOS | 14 Sonoma or later |
| Xcode | 16 or later (command-line tools are enough) |
| CMake | 3.24 or later, with Ninja |
| Qt | 6.8.3 for macOS |

```sh
cmake -S . -B out/mac -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH=<Qt 6.8.3>/macos
cmake --build out/mac
ctest --test-dir out/mac --output-on-failure      # unit tests + QML interface tests
out/mac/macos/lumivo_mac_upscale_bench             # engine checks and benchmark
open out/mac/macos/Lumivo.app
scripts/release/package-macos.sh out/mac <Qt 6.8.3>/macos <version> dist   # DMG
```

Signing and notarisation are used when these are set (for example as GitHub
secrets): `MACOS_SIGN_IDENTITY` (a Developer ID Application identity in the
keychain), and `MACOS_NOTARY_APPLE_ID`, `MACOS_NOTARY_TEAM_ID`,
`MACOS_NOTARY_PASSWORD` for notarisation. Certificates never go in the
repository.

## Rules for the port

- The Windows build never needs Apple SDKs and the macOS build never includes
  Windows headers (`if(APPLE)` in the top-level `CMakeLists.txt`).
- No stub backends: an engine or setting that is not implemented is not
  shown in the app.
- Numbers in docs and in the app are measured, and say where they were measured.
