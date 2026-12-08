# Lumivo documentation

Start here:

- [Feature status](FEATURE_STATUS.md): what is available, experimental and planned, with the hardware matrix.
- [Building Lumivo](BUILDING.md): build the Windows app and its packages from source.
- [Windows installer and portable package](WINDOWS_INSTALLER.md): package layout, installer behaviour and updates.
- [macOS roadmap](MACOS_ROADMAP.md) and [macOS build notes](MACOS_BUILD.md): planned, not yet buildable.

## Technical notes

Some notes are still in Chinese, as written upstream. English versions are welcome (see [CONTRIBUTING.md](../CONTRIBUTING.md)).

| Topic | Document |
|---|---|
| UI code structure and responsibilities | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Command line and local IPC | [CLI_AND_IPC_PROTOCOL.md](CLI_AND_IPC_PROTOCOL.md) |
| Local recording and screenshot control | [LOCAL_CAPTURE_CONTROL.md](LOCAL_CAPTURE_CONTROL.md) |
| Controller mapping panel | [CONTROLLER_PANEL.md](CONTROLLER_PANEL.md) |
| HDR: Dolby Vision, HDR10+, HDR Vivid | [HDR_SUPPORT_EN.md](HDR_SUPPORT_EN.md), [DOLBY_VISION.md](DOLBY_VISION.md) |
| HDMI bitstream audio passthrough | [HDMI_BITSTREAM_PASSTHROUGH.md](HDMI_BITSTREAM_PASSTHROUGH.md) |
| Performance diagnostics | [PERF_DIAGNOSTICS.md](PERF_DIAGNOSTICS.md) |
| Private frame trace (developer) | [PRIVATE_FRAME_TRACE.md](PRIVATE_FRAME_TRACE.md) |
| RIFE frame generation (DirectML) | [RIFE_DIRECTML.md](RIFE_DIRECTML.md) |
| Smart SR | [SMART_SR_DEV.md](SMART_SR_DEV.md) |
| Subtitle and HUD overlay layer | [VIDEO_OVERLAY.md](VIDEO_OVERLAY.md) |
| Screen capture on virtual desktops | [VIRTUAL_DESKTOP_CAPTURE.md](VIRTUAL_DESKTOP_CAPTURE.md) |
| PS5 Remote Play: PSN account ID, remote streaming | [PSN_ACCOUNT_ID.md](PSN_ACCOUNT_ID.md), [PSN_REMOTE_STREAMING.md](PSN_REMOTE_STREAMING.md) |
| Xbox streaming transports and recovery | [XBOX_V2_TRANSPORT.md](XBOX_V2_TRANSPORT.md), [XBOX_STREAM_CORRUPTION_RECOVERY.md](XBOX_STREAM_CORRUPTION_RECOVERY.md) |
| Radio and podcast subtitles (optional) | [RADIO_PODCAST_SUBTITLES.md](RADIO_PODCAST_SUBTITLES.md), [POLICE_WAVEFORM_TEMPLATES.md](POLICE_WAVEFORM_TEMPLATES.md), [GAMESUB_FEATURE_PARITY.md](GAMESUB_FEATURE_PARITY.md) |
| Linux OBS filter module | [OBS_FILTER.md](OBS_FILTER.md) |

## History

Lumivo is based on [Veyra-NRVideo](https://github.com/Likely7/Veyra-NRVideo). Upstream release notes, plans and development logs up to Veyra 2.2.5 are in that repository and in this repository's Git history.
