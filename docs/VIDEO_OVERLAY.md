# Qt Quick Subtitle and HUD Display Layer

Integrated into the local source tree on 2026-12-04. This records the reviewable implementation and local verification; it does not represent an installed Windows release package.

The current source no longer references the concrete subtitle/HUD components directly from Main.qml; they are now an optional display package. `VideoHudHost.qml` only handles loading and interface validation, and the actual entry point is `GameSub/ui/Hud.qml` in the portable root directory. Radio, podcast, NPC and police-channel captions continue to use the Qt Quick components described here. For the independent update method, HUD interface 1 and audio interface 1, see the [display package notes](../scripts/gamesub/HUD.md). The component examples below are for source development and previews; the production host connects through the `hudState` value snapshot.

Turn on "Include GameSub HUD in Recordings" under "Settings → Recording", and the next manual recording will overlay the enabled GameSub subtitles, lyrics and police-channel display onto the video frames of the MP4. It is off by default and does not affect the preview; instant replay stays unchanged. Recording reuses the same `Hud.qml`, laid out at the actual recording frame size, unaffected by preview window size, menus and the control bar. This feature ships with host updates; the HUD interface is still 1.

## Data and rendering

`GameSubController` continues to manage the recognition process, epoch, audio time and subtitle validity period. `channelCaptions()` keeps the channels from validated packets and does not change the recognition algorithm. `QmlPlayerBridge.gameSubCaption` outputs the original English, the finalized translation, the source, the audioId and optional channels; pause, disable, source switching and reset are still cleared by the existing playback contract.

`qml/Lumivo/overlay/VideoOverlayLayer.qml` is the shared display entry point. `GameSubCaption.qml` draws radio/podcast captions, `PoliceChannelOverlay.qml` draws police-channel captions and status, and future passive HUDs join through the `hudItems` default child slot. The coordinate origin for extra HUDs is the top-left corner of videoRect, and the parent size is the actual video content size.

```qml
VideoOverlayLayer {
    anchors.fill: parent
    videoRect: projectedVideoRect
    gameSubCaption: lumivo.gameSubCaption
    gameSubDisplayMode: lumivo.gameSubDisplayMode
    policeStatus: confirmedPoliceStatus // Finalized status from the external event aggregator
    Rectangle { x: 16; y: 16; width: 80; height: 24; color: "#AA18202B" }
}
```

The single-channel format of `gameSubCaption` is `{visible, original, translation, source, audioId}`. With multiple channels there may also be `channels: [{visible, original, translation, source, channel, audioId}]`. Sources use the `radio`, `podcast` and `police` values explicitly provided by the recognition process; they are never guessed from the audio ID. Police-channel captions use the top-left bar, and other subtitles stay in the GameSub area. Line-wrapped text from multiple entertainment channels is preserved; when several police resources produce candidates at the same time, the first police-channel caption is shown following the worker's existing priority order, without building a separate delay queue.

Police appearances use the complete `policeStatus.appearances` snapshot, where each item is `{subjectId, description, marking?, updatedAt, name?, identityConfirmed?}`. The stable `suspect_a` and `suspect_b` show "Suspect A/B", and names require explicit identity confirmation; unassigned entries show "Unassigned". The two people's clothing, markings and times are independent, and identity confirmation does not refresh the clothing time; when the aggregator updates one person it must keep the other. The UI does not infer assignment from gendered pronouns, array position or a list of protagonists. An empty array explicitly clears; the old single-object `appearance` is shown as an unassigned entry only when no array is provided. At every window size the title, independent timers and full markings are kept, and the whole police-channel HUD scales proportionally with the actual video content.

Mode numbers stay as 0 = translation first, 1 = original, 2 = bilingual. A missing translation falls back to the original; in original mode, a missing original hides the caption. Identical Chinese and English text is not repeated. In a small window, entertainment subtitles at the bottom first collapse the English secondary line and then reduce the number of main subtitle lines; if the reserved video area cannot fit even the smallest readable main line, the subtitle is hidden rather than covering the game's native dialogue. Text is escaped first, and controlled StyledText markup is added only for local source prefixes and provisional colors. StyledText supports real line limits and elision, and does not rely on maximumLineCount, which RichText ignores.

## Native video and transparent window

Lumivo video lives in a separate D3D12 child HWND, which would cover ordinary QML text in the main window. `Main.qml` adds a transparent Qt Quick auxiliary Window in the same process, using Tool, Frameless, TransparentForInput and DoesNotAcceptFocus, which follows the position, size and screen DPI of videoHost. It does not read back the video, does not move the video into QML, and does not switch the UI rendering backend chosen by the user.

`VideoOverlayLayout.h` reuses the existing PreviewView and GameSubBand to project zoom, pan, rotation, black bars, native pixels and adaptive widescreen in physical pixels, then converts the result to QML logical coordinates; control avoidance distances are converted with the same DPI. When there is no valid video or subtitle area it returns an empty rectangle.

`main.cpp::syncVideoCovers` clips this transparent window using the existing menu/dialog regions. When fully covered the window is hidden; full coverage cannot be expressed with an empty QWindow mask, because an empty mask restores no clipping. The window does not set an always-on-top, desktop-wide flag; page switches, minimizing, no content and the onboarding page hide it. GPU scene graph rebuilds are included in the existing recovery notifications.

`Subtitles.cpp` no longer hands GameSub to the old GDI overlay as a duplicate; ordinary external/embedded subtitles, ASS, PGS and the existing live translation keep using their dedicated paths. The game's native dialogue is already part of the video pixels, and position avoidance still reserves 76%–86% of the video height.

## Verification and remaining limits

Run from the source root:

```bash
clang++ -std=c++20 -Wall -Wextra -I include tests/unit/VideoOverlayLayoutTests.cpp -o /tmp/lumivo-overlay-layout-test
/tmp/lumivo-overlay-layout-test
uv run --with PySide6-Essentials python3 tests/qml/test_video_overlay.py --out-dir /tmp/lumivo-overlay-tests
PYTHONPATH=scripts/gamesub/python uv run --with numpy --with scipy python3 -m unittest discover -s scripts/gamesub/tests -p test_lumivo_worker.py -q
```

The geometry tests are also wired into CMake as `lumivo_video_overlay_layout_tests`. The QML tests use real Qt Quick and cover transparent pixels, the three subtitle modes, line limits for long sentences, multi-channel partitioning, narrow windows, extra HUD coordinates, and the transparent window lifecycle contract loaded directly from the production Main.qml. This round adds checks for independent clothing updates for two people, name confirmation, unknown assignment, marking assignment, single-person/future reports and explicit clearing. The police demo in the GTA6Sub root project covers the full status and both people's appearances; the current frames and acceptance JSON are in `qml/police/previews-people/`, and earlier acceptance frames are kept.

The local Qt version is 6.12.1; the Windows source baseline requires Qt >=6.8. Windows C++ compilation and native D3D12 compositing acceptance are not yet done; before release, the actual Windows package should be checked for click-through, menu layering, fullscreen/minimize, cross-screen DPI, both GPU/software UI settings, and recording output behavior. This round does not produce an installer or replace the user's running version.

Police-channel captions already have a display bridge; the structured HUD still gets `policeStatus` from the demo/caller. Aggregating and clearing audio-match events into the same incident and same target status is not part of this round's display-layer integration, and demo status must not be treated as production recognition results.

## 2026-12-04 review revisions and two-line reading

The police components now keep the last visual-contact graphic and status, merge loss-of-sight/search rows with the same time, unify location roles, and decouple the visual freshness of vehicles/locations from unrelated tracking signals. A lost tracker no longer shows "No New Location Reported"; old on-scene deployments keep their historical stage characteristics. Identity facts keep an independent time next to the appearance title, and risk is graded by certainty.

GameSubCaption applies `topObstacle` after the authoritative captionRect or the default layout, and VideoOverlayLayer provides the obstacle from the actual rectangle of the police card. Police-channel captions are paged in two lines, and every page keeps the source slice of the original and translation; page numbers belong only to the display layer. The police-channel HUD scales proportionally on a 1080p reference canvas, and shrinking does not change subtitle position, wrapping or paging.

`lumivo_worker._Stream` adds a reading hold of 4–60 seconds, computed from text length, only for explicit police sources. The deadline is fixed at first confirmation, and if the original audio ends later the original end time is kept; a newly confirmed sentence interrupts immediately, and RESET/GAP/offset clear it. `presentation_id` is built from the existing timeline revision, audioId and cue boundaries, and goes through the GameSubController channel map to the QML identity, where it distinguishes independent broadcasts with the same text without building a subtitle queue. Pause/source switching is still cleared by the existing playback gate. The source is based on explicit metadata source_kind or the police category, never guessed from file names.

The standalone transparent preview entry point is `qml/police/render_police_only.py` in the GTA6Sub root directory; the current previews are in `qml/police/previews-reviewed/`, and historical frames are kept. Windows compilation, real-device D3D12 acceptance and the production event aggregator are still not done in this round.

## 2026-12-04 alignment polish

Following the existing visual guidelines and impeccable/polish, the component grid is unified without changing the status model or source semantics. Fact label width, icon width, spacing and the shared age column width are defined in one place; person clothing reserves the same icon column, the left edges of vehicle/location/clothing content line up, and the right edges of the times on the main row, tracking row and each fact line up. Text of different font sizes and inline badges are aligned through baselineOffset + AlignBaseline; the page number column is centered, and status pills share a height derived from FontMetrics.

The pure UI renderer records 106 actual geometry deltas across three density levels, with a maximum of 0 logical pixels; the current images and JSON are in GTA6Sub/qml/police/previews-aligned/. The original regression of 19 frames/603 items and the 122 shared-layer checks pass, with no QML warnings. The dynamic check for automatic paging waits for a real pageIndexChanged signal with a bounded timeout, avoiding timing races in the tests. The existing unverified Windows/native D3D12 limits are unchanged.

## 2026-12-04 revisions from browser annotations

Added the optional caption.speakerRole: dispatcher/officer map to central dispatch/officer with different graphics, and unknown keeps the police channel. The role comes from explicit recording metadata and is never inferred from sentence patterns or wording. GameSubController keeps speaker_role (falling back to speaker) as speakerRole in the channel map; VideoOverlayLayer passes it to the police-channel caption. The backing plates of both roles are tightened to their content, the icon and name are centered as a group, and each side keeps 4px of padding; the plate's left edge, icon and body text start are fixed, and the plate's top edge aligns with the top of the glyphs on the first line of body text.

Removed the separate vehicle tracker bar and the status card that was propped up only by that field; the semantics of other location sources are unchanged. The status card's right padding is 10, implicit size stacking is removed, plate sizes are rounded, and a foreground stroke is added; dashes are 9 high with 5 spacing, symmetric at both ends. Location/person baselines, the top of the role badge, padding, dashes and bottom-edge pixels are verified; current results are in GTA6Sub/qml/police/previews-feedback/.


### GTA VI HUD skill style (2026-12-04)

The police-channel panel and captions use a 2px small corner radius, a 1px low-contrast border and neutral white-gray text; badges use a 1px small corner radius, and color carries only status or source meaning. Role boxes are tightened to content width and centered. The main plate is 87% and the caption plate 86%; quiet dimming applies only to content, and the plates do not fade with it. Metadata has a lower limit of 11px in 1080p design coordinates; enter is 150ms and exit 200ms, both 0 with reduced motion. All values are kept in the existing style section of PoliceChannelOverlay, with no new host dependencies or display interfaces. Qt Quick 6.12.1 style and display package verification pass; Windows Qt/D3D12 acceptance still awaits an actual build.


### Game frame aspect ratio (2026-12-04, confirmed by user)

The police-channel component uses a unified 1920×1080 design canvas, hudScale=min(videoRect.width/1920,videoRect.height/1080), and a single scale factor preserves the aspect ratio of geometry and fonts. Only the physical videoRect clipping layer uses display coordinates; the internal layout uses design coordinates, topInset/bottomInset are back-computed, and statusBounds is multiplied back by hudScale for shared subtitle avoidance. Shrinking the window does not switch information density, does not collapse timers/English, and does not move subtitles to the right; paging of the same sentence and the current page number stay stable. No module API or host dependencies were added.
