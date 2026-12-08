# Changelog

All notable changes to Lumivo are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and Lumivo uses
[Semantic Versioning](https://semver.org/). Pre-releases are tagged
`vX.Y.Z-alpha`, `vX.Y.Z-beta.N` or `vX.Y.Z-rc.N` and appear on the Beta update channel.

## [Unreleased]

## [0.1.0-alpha]

First Lumivo release. Lumivo is based on
[Veyra-NRVideo](https://github.com/Likely7/Veyra-NRVideo) by Likely7 and the
Veyra contributors and is developed independently. This release carries over the
upstream feature set; see [docs/FEATURE_STATUS.md](docs/FEATURE_STATUS.md).

### Added

- Lumivo name, logo, icons and the "Midnight" blue–violet theme (now the default palette).
- Update channels: **Stable** (final releases only) and **Beta** (also pre-releases).
  Versions are compared with SemVer precedence, so `0.1.0-alpha` is offered `0.1.0`.
- Setting to turn off the automatic update check at startup. Update checks only
  open the release page; nothing is downloaded or run automatically.
- The copied diagnostic info now starts with the Lumivo, Qt, Windows and GPU
  versions, and masks the user profile folder and account name.
- Windows packaging script producing `Lumivo-v<version>-Windows-x64-Setup.exe`,
  `Lumivo-v<version>-Windows-x64-Portable.zip` and `SHA256SUMS.txt`.
- GitHub Actions release workflow: a `v*` tag builds the packages and creates a
  draft release (pre-release for tags with a suffix).
- Issue forms for bug reports, hardware reports and feature requests.

### Changed

- Version numbering restarts at 0.1.0.
- The About page credits the upstream project instead of the upstream author's
  sponsor and community links.
- The update checker and links point to `ro1h/Lumivo`.

### Known limitations

- Proprietary GPU runtimes (NVIDIA DLSS / RTX Video / VFX, Intel XeSS, AMD FSR
  frame generation) are not bundled. Features that need them are unavailable
  until their runtimes are installed separately.
- The in-place portable updater is disabled because no update-signing key has
  been configured yet; updates are installed manually from the release page.
- macOS is not supported.

[Unreleased]: https://github.com/ro1h/Lumivo/compare/v0.1.0-alpha...HEAD
[0.1.0-alpha]: https://github.com/ro1h/Lumivo/releases/tag/v0.1.0-alpha
