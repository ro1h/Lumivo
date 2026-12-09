# UI Code and Responsibility Boundaries

This round is a behaviour-preserving structural cleanup. It does not replace any processing algorithms, configuration formats or public QML interfaces. The engine, pipeline, capture/decoding, audio, runtime libraries and shaders are unchanged.

## C++: a stable QML entry point with per-domain implementations

`include/lumivo/ui/QmlPlayerBridge.h` continues to define the existing properties, methods and signals. `src/ui/QmlPlayerBridge.cpp` keeps only startup, lifecycle and polling wiring (about 640 lines). `src/ui/QmlPlayerBridge_p.h` holds the existing private state, internal shared declarations and stateless text conversions in one place; it is not a new public API.

| Implementation file (src/ui/bridge) | Responsibility |
|---|---|
| Hardware.cpp | Adapters, capability detection and caching, available backend selection |
| Capture.cpp | Capture format/audio settings and asynchronous queries, screen capture and game mode wiring |
| RemotePlay.cpp | PS5/PC/Xbox streaming and controller entry points |
| Playback.cpp | File/network playback, source opening and playback commands |
| Enhancement.cpp | Parameter mapping and validation for NR/SR/AA/beauty and other enhancements |
| FrameGeneration.cpp | Frame generation backend, multiplier, optical flow, display sync/VRR selection |
| Colour.cpp | Colour grading parameter tables, curves, LUTs and colour looks |
| Subtitles.cpp | Subtitle loading/styling and audio sync; GDI+ initialisation still has a single instance |
| Recording.cpp | UI control and status publishing for live recording |
| Export.cpp | Image/video export settings, jobs and status |
| Chain.cpp | Processing chain/node editing and preset operations |
| Preferences.cpp | Preferences, shortcuts, component info, and UI entry points for extended history/export rows |
| Status.cpp | GPU/stage timings, load and runtime status |
| View.cpp | Safe areas, comparison and picture layout selection |

Each file is a separate compilation unit and is included in the build through an explicit CMake list. The stateful hardware cache, GDI+ initialisation and lifecycle ownership were not duplicated into headers; the layout of shared state and the method bodies are unchanged. When changing a feature later, first find the matching domain file, then decide whether private state/services need to be split further. Do not pile implementation back into the startup file.

## QML: standalone dialogs, pages reuse small components

- `DialogHost.qml` (about 134 lines) only handles routing, the scrim and the shared host. `DialogLayer.qml` keeps the existing sizing, animation and native video occlusion contract.
- The network/capture/PS5/PC/Xbox/screen entry points each live in a named SourceDialog; subtitles, audio, save and manage presets each have their own component. They depend on the shared host through an explicit `dialogHost`, and on the capture page's `legacyPicker`, without changing dialog actions or control names.
- `DialogSection/Group/Note/TextField` are shared presentational components; the `DialogHost.VTextField` compatibility name is kept.
- `ProPage.qml` went from 3213 lines down to about 2144. The audio and display panels are now `ProAudioPanel` and `ProDisplayPanel`, and HDR override observation is still gated by page/tab/card visibility.
- The status bar, performance orbs, presentation selection and add-layer buttons each have a reusable Pro-prefixed component. The old `ProPage.PerfOrb/PerfOrbs/StatusSummary/PresentationRows` and similar entry points remain as compatibility wrappers, and the node page continues to reuse them.

## Translation and verification

The translation extractor covers the `src/ui` subdirectories and the bridge private state header; the 2681 translations and their content in all three languages remain consistent. The structural migration check compared all 681 bridge method bodies before and after the move, method by method, and the multisets of QML strings and objectNames are preserved.

Structural equivalence is no substitute for runtime verification. This round also ran a product build, 16 groups of contract/unit checks, 117 QtQuick tests, four real renderer/preferences launches, and dialog, Pro tab, preset restore and playback checks in both software and GPU modes. See the execution log for actual results and how failures were handled.
