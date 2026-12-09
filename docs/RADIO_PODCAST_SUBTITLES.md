# Radio/podcast subtitles (optional)

Lumivo can use local audio fingerprints to recognise a known recording and show prepared subtitles from the matching playback position. This works with capture cards and local video, does not require reading game memory, and does not need online transcription or translation. It is off by default. If the runtime and subtitle library are not installed, the player still works normally.

## Installation and updates

On Windows, prepare Python 3.12 and uv, quit Lumivo, and run in the source directory:

```powershell
py -3.12 scripts/gamesub/stage_runtime.py --prepare --player-dir "D:\Lumivo" --cache "D:\Lumivo-deps\GameSub"
```

For portable installs launched via `Lumivo.exe`, both the `app/` and `versions/<ver>/` layouts are supported; pass the root directory containing `portable-package.txt` or the executable's directory. For regular builds, pass the directory containing `lumivo_qml_ui.exe`. The script only downloads the pinned Windows Python and dependencies the first time, creates a standalone `GameSub` folder, and does not overwrite existing content. Place a compatible database in that folder next to `engine.json`; the following file names are supported:

| File name | Subtitle library |
| --- | --- |
| `Radio_library_CHS.sqlite` | Simplified Chinese |
| `Radio_library_CHT.sqlite` | Traditional Chinese |
| `library.sqlite` | Legacy naming compatibility |

A Traditional Chinese UI prefers `Radio_library_CHT.sqlite`; other UIs prefer `Radio_library_CHS.sqlite`. If the preferred file does not exist, `library.sqlite` is tried first, then the other Chinese library; installing just one of these files is enough. If all three exist, only one is loaded; subtitles and fingerprints are not merged. Switching between Simplified and Traditional UI clears the old subtitles, restarts the recogniser and reselects the library without restarting Lumivo; the file name actually used is written to the log. The file name is only used to select the library: it does not convert subtitle text or change the database format. A corrupt or incompatible preferred library still reports an error and is not silently swapped for another one.

To update subtitles, close the player and replace the relevant database on its own; the file does not need to be renamed. Portable installs keep using the same library in the root directory when switching player versions.

This branch is based on official Lumivo 2.2.4 and keeps the multi-resource manifest, music lyrics, NPC, police radio HUD and recording overlay. When `resources.json` exists, the multi-resource configuration takes precedence; see [multi-resource deployment](../scripts/gamesub/MULTI_RESOURCES.md). User resources in the portable root's `GameSub/` take precedence; without user resources, the bundled resources in `app/GameSub/` can be used. The actual resource directory can be opened from "Settings → Game Subtitle Enhancement".

The official 2.2.4 packaging interface is also available: `--include-gtavi-db` downloads, verifies and assembles the pinned release of the Simplified and Traditional radio libraries, and `--in-dir` lets the release assembly script write directly into a given stage. The existing `--resources`, `--compact-resources` and Opus deployment options still work. The deployment script still refuses to overwrite an existing `GameSub`.

## Usage

Enable it in "Pro Mode → Subtitles" or "Settings → Game Subtitle Enhancement"; when the window is in the foreground you can also press **Shift+F7**. You can choose Chinese first, original only or bilingual, adjust font size and position, and fine-tune the sync offset (positive values show subtitles earlier). The display clock uses Lumivo's compensated audio playback time. While enabled, it takes over the display position of the built-in live translation without changing its settings; the original behaviour returns when it is turned off or fails to start. Regular subtitle tracks remain independent.

The recogniser repeatedly compares spectral peaks in the capture window against the index. Once locked, it tracks the expected playback position; when the station changes or audio is briefly unclear, the current line may play to its end, but the next line is not shown without new evidence. Pausing, stopping, seeking or switching sources clears the old line immediately. The optional OBS browser source is `http://127.0.0.1:8765/`; set `GAMESUB_OBS_PORT=0` to disable it. Recognition does not depend on the network or a GPU.

## Building a test library from your own material

Run the following commands in the player directory (the root directory for versioned portable installs). The first imports a recording you have the right to use and builds the library; the second imports the Chinese subtitles (SRT or VTT) for the same recording. The `demo` here only needs to match between the two commands. The source code and tests contain no game recordings, subtitles or fingerprint databases.

```powershell
.\GameSub\runtime\python.exe -m gamesub --db GameSub/library.sqlite --config GameSub/engine.json add example.wav --id demo --title Demo
.\GameSub\runtime\python.exe -m gamesub --db GameSub/library.sqlite --config GameSub/engine.json cues demo example.zh.srt --role translation
```

## Development verification

Run the backend tests and translation check from the source root:

```powershell
$env:PYTHONPATH = ((Resolve-Path scripts/gamesub/python).Path, (Resolve-Path scripts/gamesub).Path, (Resolve-Path .).Path) -join ";"
uv run --no-project --python 3.12 --with-requirements scripts/gamesub/requirements.txt python -m unittest discover -s scripts/gamesub/tests -v
py -3 -B scripts/i18n/extract.py --check
```

Build `lumivo_qml_ui`, `lumivo_gamesub_host_tests` and `lumivo_subtitle_overlay_tests` using the upstream Windows build process. Deploy the runtime into a flat player directory used only for testing and containing no user databases, run the two native tests first, then run:

```powershell
D:\test-player\GameSub\runtime\python.exe scripts/gamesub/ci_smoke.py --stage D:\test-player --work D:\new-smoke-output
```

The smoke test generates short audio and a temporary library, replays it in the real player, verifies subtitles, clearing on pause and the feature switching off when the library is missing, then removes the temporary library. It does not need the game, a network, a capture card or real user data.
