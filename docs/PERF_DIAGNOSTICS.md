# Performance diagnostics

Go to "Settings → About → Performance diagnostics", choose 3, 5 or 10 minutes, then play or capture as usual. Press Ctrl+Alt+M whenever you see a stutter. You can stop early; the analyzer processes whatever has been recorded so far. When it finishes, the report folder and ZIP appear under "Diagnostics" in the recording directory.

The report contains input and present frame times, settings changes, system load, manual marks and the logs relevant to that session. Actual screen refresh and end-to-end latency must be measured separately. Lumivo saves the diagnostic package on this machine, and the analyzer runs locally.

- `report.html` shows when stutters happened, the frame intervals and the causes the software can confirm.
- `SUMMARY.md` and `report.json` provide a readable summary and structured metrics.
- `frames.csv` and `raw/` keep the per-frame data and raw diagnostic information.

The bundled `lumivo_frame_analyzer.exe` can re-analyze a diagnostic folder, a ZIP, a legacy per-frame CSV or a playback log. The command-line examples use files in the current directory.

```powershell
.\lumivo_frame_analyzer.exe analyze .\Lumivo-diagnostics.zip --out .\analysis
.\lumivo_frame_analyzer.exe compare .\baseline.zip .\candidate.zip --out .\comparison
```

When comparing versions, use the same content, capture format, interpolation tier and display sync settings. Look at the warm-up phase at the start of playback separately from the frame times during steady running.

## Files in the package

| File | Contents |
|---|---|
| `raw/trace.csv` | Per-frame records in the same format as the [private frame trace](PRIVATE_FRAME_TRACE.md) (`lumivo-frame-trace/1`), written to disk while recording by a streaming writer, plus user marks `Mark`. The header additionally contains `writer=lumivo-diagnostic-stream/2`, `started_utc_ms` (for aligning with log timestamps) and `finalized`. |
| `raw/telemetry.csv` | One row per second: system and Lumivo CPU, Lumivo memory, per-engine GPU usage (Windows "GPU Engine" counters, split into Lumivo and other processes, also noting the name of the busiest other process), dedicated GPU memory, NVIDIA clocks/power/temperature/throttle reasons (via the driver's own `nvml.dll`; left empty if unavailable), the longest UI thread gap, and the engine's per-second statistics (submitted frame rate, 1% low, capture frame rate, P95 and so on). |
| `raw/snapshot.json` | The environment at the start: OS version, CPU, memory, each GPU and its driver, HAGS (the actual state reported by the kernel driver), displays (resolution, refresh rate, connection, HDR), Game Mode and "Optimizations for windowed games", power plan and power mode, whether running on battery, known modules injected into Lumivo, known overlay and screen recording software that is running, the number of other Lumivo instances; the Lumivo version, the settings shown in the UI and some playback preferences. |
| `raw/events.json` | Marks, UI settings changes during recording (name, old and new value, time), how recording ended, the record count and the drop count. |
| `raw/lumivo-log.txt`, `raw/lumivo-log-head.txt` | The log written during recording, and the beginning of the log for this launch. |

## Analysis method

- **Timeline**: all events use the same monotonic clock (100 ns), and logs are converted onto the same timeline using `started_utc_ms`.
- **Steady segments**: the 2 seconds after each playback start and each rebuild are excluded from statistics, but still appear in the per-frame table and charts.
- **Expected interval**: the median present interval is taken separately for each settings version; if the multiplier or tier changed mid-recording, each segment uses its own expected value, and the report adds a separate "By settings version" table.
- **Stutter**: a single present interval longer than 1.5 times the expected interval and at least 4 ms over it. Adjacent stutters within 1 second are merged into one event, and sustained stutter is split into segments every 2 seconds.
- **Attribution**: for the frame, compare how much extra time each stage of "arrival → processing start → GPU ready → present call" took versus normal; the stage with the most extra time, accounting for more than 30% of the total extra time, is the cause. A nearby rebuild is recorded as "Rebuild", and if that batch of interpolated frames was skipped before evaluation (budget rejection or lowered multiplier) it is recorded as "Generated frames skipped or dropped". For GPU causes, the GPU stage with the largest timing deviation at the same moment is also identified. Waits in the engine loop (`controlAndSchedule`, `ReadyWait`, `DeadlineWait`) do not count as CPU overhead.
- **1% low**: both "converted from the 99th percentile frame interval" (how the UI and RTSS read it) and "average of the slowest 1% of frames" are given, and both are computed per second over a 10-second window.
- **Display side**: only DXGI frame statistics are available (`display-latency` and `display-stats` in the log), which are approximate; actual screen refresh requires external tools.
- **GPU timeline**: every second the recorder writes one `GpuClock` for the processing queue and one for the present queue (a GPU timestamp from `GetClockCalibration` together with the recording clock at the same moment). The analyzer uses these to map GPU timestamps onto the recording timeline, giving "present call → ready for display" (the present scaling for that frame is done on the GPU; reported separately for real and generated frames), "processing start → GPU start", and the GPU idle time between processing of two adjacent frames (which needs no calibration). For older recordings without `GpuClock`, only the idle time is given.
- **Video window and priority**: from the log, counts the seconds in which the video window had no region, a rectangular region or a cut-out region, as well as the number of GPU priority switches and overload guard triggers.

Automated recording (`--diagnostic-trace`) is a quiet mode: the timer pill and hints are not shown, so they do not cover the video and change the present path. In manual recording, the pill also stays off the video when in full screen with the control bar hidden.

## Rules

| ID | Finding | Main evidence |
|---|---|---|
| R1 | NVIDIA Smooth Motion is acting on Lumivo | `NvPresent64.dll` is loaded in the process (the evidence includes Present calls per second and the DXGI count; when it is on, the latter is about twice the former) |
| R2 | RTSS or GamePP injection | `RTSSHooks64.dll`, `GPP64.dll` or similar are loaded; raised to severe when the extra stutter time is mostly in the present call |
| R3 | The driver may be forcing VSync off | With a fixed refresh rate, the median present-to-display time is below 1 ms |
| R4 | The display's variable refresh is following Lumivo | Variable refresh is active for more than half the seconds while Lumivo's variable refresh toggle is off |
| R5 | Stutters occur at a fixed period (beat frequency) | Intervals between stutter starts are stable (dispersion below 25%), and stutters are mainly pacing, present or unattributed |
| R6 | The capture card delivers frames unevenly | Arrival interval standard deviation above 1 ms and P99 above 1.3 times the median |
| R7 | Capture card clock drift | "Arrival minus timestamp" changes by more than 300 ppm between the first and last tenth of the recording (only computed when timestamps are continuous) |
| R8 | Unstable deduplication | Inputs dropped by deduplication are in the 5%–42% range |
| R9 | Interpolation exceeds the GPU budget | More than 5% of generated frames dropped or skipped before evaluation, or more than 5% of interpolation pairs rejected, or interpolation GPU P95 close to the source interval; periodic retries are written into the evidence |
| R10 | Another program is using the GPU heavily | Other processes' GPU usage P90 above 30% |
| R11 | The GPU is clock-limited | On battery or power-saving mode, or a high share of seconds in which NVIDIA reports power/thermal throttling |
| R12 | Not enough CPU, or the engine thread is being held up | System CPU P90 above 90%, many engine stall records, or stutters mainly in engine queuing |
| R13 | Frequent settings changes or seeks | More than one rebuild per minute, and at least 3 in total |
| R14 | The video is composed by the system (windowed mode) | Composition mode is composed for more than 80% of seconds |
| R15 | Startup or first-time effect compilation took a long time | Creation or compilation at the start of the log took more than 5 seconds |
| R16 | Video memory is tight | Lumivo video memory above 90% of the budget |
| R17 | The "1% low" reading jumps in steps | The P99 reading over 10-second windows fluctuates widely, while the slowest-1% average changes by less than half as much |
| R18 | Stutters mainly happen in GPU processing | The interpolation budget is not exceeded, but more than half of the extra stutter time is in GPU stages |
| R19 | Long intervals come from the source's own timestamps (variable frame rate source) | A file source's timestamps jump by ≥ 1.5 times the median at the long intervals; these stutters are classed as "Source timestamp discontinuity" and are excluded from the R5 period check |
| R20 | UI elements keep covering the video, so it goes through system composition | The log shows the video window cut out by the UI (regionType=3) for more than half the time |
| G0/G1/G2 | Smooth overall / incomplete recording / main stage explained when no rule matched | - |

The UI shows only the top three, with titles and suggestions in the UI language; `id`, `evidence` and `params` in `report.json` are for developer troubleshooting.

## Privacy

- User names in paths are replaced with `%USERNAME%`; no video frames, screenshots or recordings are included.
- Only toggles, numbers and short text are taken from UI settings, and items whose names contain account, host address, PIN, token, password and the like are not recorded; only a few playback preferences related to playback and rendering are kept, with no playback history, download URLs or paths.
- For other processes, only the name of the one with the highest GPU usage is recorded, plus whether known overlay and screen recording software is running.

## Automation

`--diagnostic-trace <directory> --diagnostic-seconds <30–1800>` starts a recording at launch, then analyzes and packages it the same way when it ends, for automated testing and version comparison. Older versions that do not recognize this argument will open the following directory as a source, so do not pass it to older versions.
