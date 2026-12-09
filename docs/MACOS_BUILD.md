# Building on macOS

**Status: Not possible yet.** The engine depends on Direct3D 12 and other
Windows APIs, so `cmake` does not configure a working Lumivo build on macOS.
See [MACOS_ROADMAP.md](MACOS_ROADMAP.md) for the plan.

## What does build today: the portable checks

On macOS, `cmake` configures `macos/CMakeLists.txt` instead of the player. It
builds the code that has no Windows dependency and runs it as tests: the HDR,
Dolby Vision and colour arithmetic, the performance-diagnostics analysis, and
the whole QML interface through Qt Quick Test (offscreen). The
`macOS portable checks` workflow runs this on every push. It does not produce a
player: there is nothing to install or upscale with yet.

```sh
cmake -S . -B out/mac -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH=<Qt 6.8.3 macos dir>
cmake --build out/mac
ctest --test-dir out/mac --output-on-failure
```

This page lists the toolchain the macOS port will target, so contributors can
prepare. Steps will be added here as each roadmap phase lands, and only after
they have been run on real hardware.

## Target toolchain

| Component | Version |
| --- | --- |
| Hardware | Apple Silicon (arm64). Intel Macs are not a target. |
| macOS | 14 Sonoma or later (ScreenCaptureKit and MetalFX) |
| Xcode | 16 or later, with the command-line tools |
| CMake | 3.24 or later, with the Ninja generator |
| Qt | 6.8.3 for macOS (same version as the Windows build) |
| FFmpeg | 9.0.2 with the patches in `scripts/ffmpeg/`, built with VideoToolbox |

## Rules for the port

- The Windows build must never require Apple SDKs, and the macOS build must
  never include Windows headers. Platform code lives behind the interfaces in
  the roadmap and is selected by CMake (`if(APPLE)` / `if(WIN32)`).
- No stub backends that pretend to work: a backend that is not implemented is
  not offered in the UI.
- Release artifacts are named `Lumivo-v<version>-macOS-arm64.dmg` and are
  signed and notarised.
