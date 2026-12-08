# Building Lumivo

Lumivo builds on **Windows x64**. The reference recipe is the CI workflow
[`.github/workflows/windows-build.yml`](../.github/workflows/windows-build.yml): it builds
from pinned sources on a clean GitHub runner. If this page and the workflow disagree, the
workflow is right.

## Prerequisites

| Tool | Version |
|---|---|
| Visual Studio 2022 Build Tools | "Desktop development with C++" (MSVC 14.4x, Windows SDK 10.0.22621 or newer) |
| CMake and Ninja | CMake 3.24+ (the copies bundled with Visual Studio work) |
| Qt | 6.8.3, `msvc2022_64` (for example `pip install aqtinstall` then `python -m aqt install-qt windows desktop 6.8.3 win64_msvc2022_64 -O C:\Qt`) |
| Python | 3.11+ with Pillow (`pip install pillow`) for packaging |
| Rust | stable, with `cargo-c` 0.10.26 (builds libdovi) |
| vcpkg | the commit in `vcpkg.json` → `builtin-baseline` |
| Inno Setup | 6.7+ (only for the installer) |

## 1. Fetch the SDK headers

Public headers and import libraries (DLSS, XeSS, FidelityFX, AMF, nv-codec-headers,
Optical Flow) are fetched at pinned commits into the git-ignored `third_party_local/`.
No runtime DLLs are copied.

```powershell
scripts/ci/fetch-sdks.ps1 -LumivoRoot . -WorkRoot C:\sdk-src -ManifestOut C:\sdk-manifest.json
```

## 2. Build the dependencies

From a "x64 Native Tools Command Prompt for VS 2022" (or after running `vcvars64.bat`):

```powershell
# libdovi (Dolby Vision RPU parser), from the dovi_tool checkout fetched in step 1
cargo install cargo-c --version 0.10.26 --locked
cd C:\sdk-src\dovi_tool\dolby_vision
cargo cinstall --release --locked --prefix C:\dovi --library-type cdylib
copy C:\dovi\lib\dovi.dll.lib C:\dovi\lib\dovi.lib

# CUDA driver headers (only headers; enables the native VFG and VFX SR backends)
python -m pip install --no-deps --only-binary=:all: --target C:\cuda-hdr nvidia-cuda-runtime-cu12==12.8.90

# FFmpeg 9.0.2 with Lumivo's patches, dav1d, zlib, libass and OpenSSL
git clone https://github.com/microsoft/vcpkg C:\v
git -C C:\v checkout <builtin-baseline from vcpkg.json>
C:\v\bootstrap-vcpkg.bat -disableMetrics
python scripts/ci/make-ffmpeg-overlay.py C:\v . C:\vcpkg-overlay
C:\v\vcpkg.exe install --classic --overlay-ports=C:\vcpkg-overlay `
  "ffmpeg[core,avcodec,avformat,avfilter,swresample,swscale,dav1d,zlib]:x64-windows" `
  libass:x64-windows-static openssl:x64-windows
```

The FFmpeg build takes a while the first time.

## 3. Configure and build

```powershell
cmake --preset x64-release -B build `
  -DLUMIVO_BUILD_QML_UI=ON `
  -DLUMIVO_ENABLE_EXPERIMENTAL_DLSSNR=ON `
  -DLUMIVO_DLSS_SDK_ROOT=third_party_local/nvidia/DLSS_SDK_310.9.16 `
  -DLUMIVO_FFMPEG_ROOT=C:/v/installed/x64-windows `
  -DLUMIVO_LIBASS_ROOT=C:/v/installed/x64-windows-static `
  -DLUMIVO_LIBDOVI_ROOT=C:/dovi `
  -DLUMIVO_CUDA_DRIVER_INCLUDE_DIR=C:/cuda-hdr/nvidia/cuda_runtime/include `
  -DOPENSSL_ROOT_DIR=C:/v/installed/x64-windows `
  -DCMAKE_PREFIX_PATH=C:/Qt/6.8.3/msvc2022_64

cmake --build build --parallel --target lumivo_qml_ui lumivo_virtualcam_components lumivo_portable_launcher lumivo_update_worker
```

Shaders are separate targets named `lumivo_shader_*`; build them all with
`ninja -C build -t targets all` (see the workflow for the exact loop).

Optional components are off by default: `LUMIVO_ENABLE_REMOTEPLAY` (PS5 Remote Play,
adds AGPL-3.0 obligations), `LUMIVO_ENABLE_MOONLIGHT`, `LUMIVO_ENABLE_XBOX`, plus the
Magewell (`LUMIVO_MAGEWELL_SDK_DIR`) and DeckLink (`LUMIVO_DECKLINK_SDK_DIR`) SDKs.

## 4. Package

```powershell
python scripts/release/package-windows.py --build build --version 0.1.0 --label 0.1.0-alpha `
  --ffmpeg-root C:\v\installed\x64-windows --dovi-root C:\dovi `
  --dovi-license C:\sdk-src\dovi_tool\LICENSE `
  --qt-root C:\Qt\6.8.3\msvc2022_64 `
  --iscc "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe" --output dist
```

This writes `Lumivo-v<version>-Windows-x64-Portable.zip`, `Lumivo-v<version>-Windows-x64-Setup.exe`
and `SHA256SUMS.txt`. See [WINDOWS_INSTALLER.md](WINDOWS_INSTALLER.md) for the layout.

## 5. Test

```powershell
ctest --test-dir build --output-on-failure
```

Frame pacing changes also need `ctest -R lumivo_live_timing` and
`scripts/acceptance/frame-pacing-60hz-gate.py`; see [CONTRIBUTING.md](../CONTRIBUTING.md).

## Brand assets

Icons, the logo and the in-app brand images are generated, not drawn:

```powershell
python tools/branding/make-lumivo-brand.py
python tools/qt_probe/make-backdrop-dusk.py
python tools/qt_probe/make-intro-dusk.py
python tools/qt_probe/make-intro-classic-light.py
```
