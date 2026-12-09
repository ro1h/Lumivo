# Screen capture: Windows virtual desktop (multiple desktops) support

## Goal

Across Windows virtual desktops (Win+Ctrl+D to create, Win+Ctrl+←/→ to switch, Task View with Win+Tab):

- A program (game, player) sits on **Desktop 2** and Lumivo on **Desktop 1** showing the enhanced picture; the window can be selected and captured without switching over to it.
- Once capture has started, the capture session persists no matter which desktop the user switches to, or if the source window is moved to another desktop: it is not interrupted or reopened.

Multiple monitors were already supported (the "Display" type lists each screen individually) and are not affected by this change.

## Cause

The shell applies DWM cloaking to windows that are not on the current desktop (`DWMWA_CLOAKED == DWM_CLOAKED_SHELL`).
The old window enumeration filtered out all cloaked windows, so windows on other desktops did not appear in the list.
Windows Graphics Capture (WGC) still composites cloaked windows and delivers frames, so it is enough to let these windows into the list.

## Implementation

| Location | Change |
|---|---|
| `include/lumivo/source/VirtualDesktop.h`, `src/source/VirtualDesktop.cpp` | New module. Uses the public `IVirtualDesktopManager` (`IsWindowOnCurrentVirtualDesktop`, `GetWindowDesktopId`) to determine whether a window is on another desktop; reads (read-only) the Task View order (desktop number) and user-defined desktop names from Explorer's `HKCU\...\Explorer\VirtualDesktops`. If the registry layout is not recognized, the number/name is unknown but the feature still works. |
| `ScreenCaptureSource::targets()` | Among cloaked windows, a window is listed only if **shell cloak + the manager confirms it is not on the current desktop + the desktop GUID is in the Task View list**; other cloaked windows (suspended Store app frames, shell UI such as the Start menu) are still excluded. Current-desktop windows stay first in Z order (the default selection is unchanged), and other desktops follow in Task View order. |
| `ScreenCaptureTarget` | Adds `otherDesktop`, `desktopNumber`, `desktopName`. |
| `ScreenCaptureSource::open()/read()` | No COM calls on the engine thread; only `DwmGetWindowAttribute` is used, once per second, to check whether the source window is on a hidden desktop, and switches are logged. When the source window is on a hidden desktop and there has been no new frame for 2 seconds, the status shows "Some programs (such as Chrome and Edge) pause drawing when their desktop is not shown"; it clears when a new frame arrives or the window returns to the current desktop. The session itself is not rebuilt. |
| `src/ui/bridge/Capture.cpp`, `qml/Lumivo/ScreenSourceDialog.qml` | The target list shows `[Desktop 2] Title` (a renamed desktop shows `[Desktop 2 · Name]`); a hint is shown when a window on another desktop is selected. |
| Game mode | Game mode hands the foreground to the source window, and activating a window on another desktop makes Windows switch desktops and leave the Lumivo view, so when the source window is on another desktop, game mode refuses to turn on and prompts to move the window or turn off game mode (checked live before starting). |
| `apps/lumivo/ui/ScreenCapturePanel.cpp` | The old Win32 panel shows the desktop marker as well. |
| `i18n/catalog.json` | Traditional Chinese/English/Japanese translations for 6 new strings. |

## Known limitations

- **Programs that stop drawing themselves**: WGC can capture windows on hidden desktops, but some programs pause rendering while not visible. The typical case is Chromium-based browsers (Chrome, Edge and apps built on them), whose window occlusion detection treats windows on other desktops as occluded; the picture then freezes on the last frame. Move the browser back to the current desktop, or turn off occlusion calculation with its launch flag (`--disable-features=CalculateNativeWinOcclusion`). Most games and players are not affected.
- **Minimized windows** still cannot be captured (same as before; it returns "Window Minimized, Waiting for Restore").
- **Display capture** can only capture what the display currently shows, that is, the current desktop; Windows has no public API to output the full picture of a specific virtual desktop. To capture content on a hidden desktop, use window capture.
- **Game mode** requires the source window and Lumivo to be on the same desktop (see above).

## Verification

- `VirtualDesktop.cpp` was compiled and linked on Linux with MinGW-w64 (g++ 13, `-Wall -Wextra -Wpedantic`) with no warnings.
- The remaining changes depend on MSVC, Qt, C++/WinRT and FFmpeg and **have not yet been built or run on Windows**; the build and the tests below must be completed on Windows.
- `lumivo_screen_capture_tests` (`tests/integration/ScreenCaptureTests.cpp`) adds virtual desktop cases: when the system has at least 2 virtual desktops, the test pattern window moves itself to another desktop (Windows only allows a process to move its own windows) and checks that
  1. the window is shell cloaked;
  2. `targets()` still lists it, with a desktop number;
  3. after WGC opens, real red/green/blue stripe pixels are read;
  4. frames keep arriving within 1 second while hidden (>20 frames);
  5. after moving back to the original desktop it is no longer cloaked.

  With only one desktop it prints `SCREEN virtual desktop cases skipped` and skips. Before running, press Win+Ctrl+D to create a desktop, then switch back to the original desktop and run the tests.
- Suggested manual check: on Desktop 2 open a continuously changing window (a game or a local player), on Desktop 1 open Lumivo → Screen Capture → Window, confirm the list shows `[Desktop 2] …` and that the picture keeps updating after capture starts; then switch to Desktop 2 and move the window to Desktop 3, and confirm capture is not interrupted.
