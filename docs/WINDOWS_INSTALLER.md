# Windows installer and portable package

Each Lumivo release for Windows has two downloads with the same content:

| File | Use |
|---|---|
| `Lumivo-v<version>-Windows-x64-Setup.exe` | Installer. Installs for the current user (no administrator rights) to `%LOCALAPPDATA%\Programs\Lumivo`, adds a Start menu entry, an optional desktop shortcut and an entry in Windows "Installed apps". |
| `Lumivo-v<version>-Windows-x64-Portable.zip` | Portable. Extract anywhere you can write to and start `Lumivo.exe`. |
| `SHA256SUMS.txt` | SHA-256 checksums of both files. |

Check a download before running it:

```powershell
Get-FileHash .\Lumivo-v0.1.0-alpha-Windows-x64-Setup.exe -Algorithm SHA256
```

The hash must match the line for that file in `SHA256SUMS.txt` from the same release.

## Layout

```
Lumivo\
  Lumivo.exe                  the launcher: always start Lumivo through this file
  portable-package.txt        package marker (LUMIVO_PORTABLE_V1, Universal)
  current-version.txt         active and previous version
  portable-update-trust.json  update verification key (empty in public builds, see below)
  LICENSE, NOTICE.md, THIRD_PARTY_NOTICES.md, README.md
  app\
    lumivo_qml_ui.exe         the application
    package-manifest.json     every file in app\ with its size and SHA-256
    qml\, shaders\, virtualcam\, Qt, FFmpeg and runtime DLLs
    licenses\                 licences of every bundled component
```

Settings, LUTs and other user files live under `runtime_local\` in the Lumivo folder or in
the user profile; uninstalling keeps `runtime_local\` and any file you placed in the folder
yourself.

## What the public packages contain

The packages are built by GitHub Actions from this repository. They contain Lumivo, Qt,
FFmpeg (LGPL build with dav1d), libass, libdovi, OpenSSL and the Microsoft VC++ runtime.
They do **not** contain proprietary GPU runtimes (NVIDIA DLSS / RTX Video / Video Effects,
Intel XeSS, AMD FidelityFX DLLs) or downloadable models. Features that need them are shown
as unavailable; see [FEATURE_STATUS.md](FEATURE_STATUS.md).

## Updates

At startup Lumivo asks GitHub Releases whether a newer version exists. Turn this off
under **Settings › About › Check for updates automatically**; the **Check** button still
works on demand. When a newer version exists Lumivo shows the version and opens the
release page; it never downloads and runs an installer by itself.

**Update channel** (same page): *Stable* offers final releases only. *Beta* also offers
pre-releases (`vX.Y.Z-alpha`, `-beta.N`, `-rc.N`). Versions are compared by SemVer
precedence, so `0.1.0-beta.2` is newer than `0.1.0-alpha` and older than `0.1.0`.

The signed in-app updater inherited from upstream only activates when a build is
configured with an Ed25519 release key (`LUMIVO_UPDATE_PUBLIC_KEY`) and a signed update
manifest is published. Public Lumivo builds have no key yet, so the in-app updater stays
off.

## Building the packages

See [BUILDING.md](BUILDING.md), step 4 (`scripts/release/package-windows.py`). The
installer script is [`scripts/installer/Lumivo.iss`](../scripts/installer/Lumivo.iss)
(Inno Setup 6.7+). Installers are not code-signed yet, so Windows SmartScreen may warn on
first run.

`scripts/package-windows-installer.py`, `scripts/package-qml-release.py` and
`scripts/package-portable-update.py` are the upstream packaging pipeline for the
per-vendor (NVIDIA / AMD) packages with proprietary runtimes. Lumivo's public releases do
not use them.
