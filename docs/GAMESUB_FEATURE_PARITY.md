# GameSub feature parity between 2.2.2 and 2.2.3

Updated: 2026-12-05. This table describes the source implementation on the two maintenance branches; it does not mean the installers have been rebuilt or that users' machines have been updated.

| Maintenance version | Branch | Settings group |
| --- | --- | --- |
| 2.2.2 | `codex/bundle-subtitles-222` | Settings → Playback |
| 2.2.3 | `codex/lumivo-2.2.3-gamesub-r4` | Settings → Subtitles & Translation |

| Own feature | Implemented in both versions |
| --- | --- |
| Radio and podcasts | Offline fingerprint matching, Simplified/Traditional subtitle libraries, Chinese-first/original/bilingual, subtitle size/position/offset, primary language on top |
| Pedestrian dialogue | Low-false-positive/standard completion, completion of short same-scene replies, rebindable Shift+F8, rejection of expired and old revisions |
| Songs and lyrics | Separate lyric font size, top/bottom/left/right, current-line hierarchy, full neighbouring-line glyphs with bounded line spacing, neighbouring-line softening, sidebar song title/artist/four-bar volume animation, reduced motion |
| Song continuity | Queries start at 1.5 seconds with short windows preferred, timeline held for up to 5 seconds when masked or briefly unmatched, previous line kept between lines, two confirmations before a song switch, cleared on silence/expiry/RESET, trailing full stops on lyric lines stripped in the display layer only |
| Multi-source coexistence | Songs and announcements advance independently; an announcement at the same position temporarily covers lyrics; radio/songs suppress pedestrians, police radio is independent |
| Police radio recognition | Three police radio resource types, 2.35-second queries/250ms steps, overlap confirmation for short recordings, 750ms candidate hold with new-PCM verification, separate reading period |
| Police intelligence | Vehicle model and text colour, last position, per-body-part clothing for two people, separate time, short-lived roadblock/backup states, semantic and event metadata interface |
| Police radio display modes | Compact announcements/detailed information, dispatch/officers/air support, layered quick switching, centring on visible glyphs, bounded adaptive panel |
| Audio input | Player/capture audio, WASAPI speaker loopback, 48kHz raw 1–8 channels and the old 16kHz mono protocol, RESET/format-change isolation |
| Resources and runtime | Separate Python/UI code packages, examples for six resource types, version/revision checks and resource hot reload, full compact index, Opus DLL lookup next to embedded Python |
| Preferences and display constraints | Persisted GameSub toggle, NPC mode, separate subtitle and lyric settings, police radio display mode, aspect-preserving video scaling, native subtitle avoidance and mouse pass-through |

The shared Python matching/presentation modules, HUD components and resource examples have identical content; the host Main/Settings/Preferences only wire up the corresponding fields and keep each version's existing settings layout. The 2.2.2-only NVIDIA packaging helper scripts are kept; 2.2.3's AMD/NVIDIA VFG isolation, engine updates and release groundwork are kept, and the engine is not turned into the other version.

The resource examples cover radio, npc, music, police_dispatch, police_officers and police_radio_supplement; they only define the interface and deployment paths and do not replace a user's existing resources.json, databases or private data packs. Subtitle/audio libraries are still matched to the code version by resource_id/audio_revision.

Verification only covers what differed this time: song continuity, the display layer, the index, and the two host settings bindings. The existing audio input and the police radio/NPC core were already identical before syncing, so the full hardware and acoustic tests were not repeated. Windows preference persistence, capture devices, D3D12 and real installation remain part of the build acceptance for the two future versions; this round does not compile, install or publish binaries.


## Source sync verification for this round

All 41 shared GameSub implementation files (Python modules, HUD components, audio controller, resource examples and runtime assembler) have identical content. After filling the gaps in 2.2.2, 17 song continuity, lyric punctuation and full-index checks pass, and 117 real Qt lyric hierarchy/animation checks pass; the actual settings rows in each version both pass compact/detailed display switching. Both the flat and versioned-directory runtime layouts were verified for Numba/llvmlite, Opus next to Python and the original licence locations, and the assembler was confirmed to refuse to overwrite an existing GameSub directory. Assembly verification uses dedicated fixture files, does not run Windows binaries, and does not replace Windows loading/hardware acceptance.
