# Dolby Vision Support · Complete Technical Record

> ⚠️ **The "current status" in this document is out of date, but the technical content is still valid**
>
> - Part 1 is a **snapshot from 2026-10-17**; at the time it said "not pushed", but **it has since been raised as PR #13 / #56**
> - What this document preserves is **why things were done this way and how they were verified technically**; that part does not go out of date

**Merged from**: `DOVI_WORK_HANDOFF.md` (370 lines) + `DOVI_P5_VERIFICATION.md` (230 lines) + `DOLBY_BL_EL_COMPOSITING.md` (250 lines)
**Compiled on**: 2026-10-25
**Note**: The content of the three documents has been reorganised by topic; **not a single technical detail has been removed**.

---

> **Document map** (my own 3 technical documents; the original author's 600+ documents in `docs/` are left untouched)
>
> | File | One-line summary | When to read it |
> |---|---|---|
> | **docs/DOLBY_VISION.md** | Dolby Vision P5/P7/L1 technical record | When changing Dolby Vision related code |
> | **docs/BILIBILI_MODULE_HISTORY.md** | Bilibili module development history + unresolved issues | When Bilibili features break |
> | **docs/HISTORY.md** | Technical investigation trails for 13 topics | When hitting a specific technical obstacle (AMD optical flow, capture cards...) |
>
> Working notes (build/deploy/rollback, what has been done) are not in this repository.

## Contents

| What you want to find | Where to look |
|---|---|
| Technical facts and implementation details already established | Part 1. Work handoff (**status out of date, technical content valid**) |
| Why P5 shows green and how it was fixed | Part 2. P5 verification |
| The math behind the P7 enhancement layer | Part 3. P7 compositing algorithm |
| Where the relevant source code lives | Part 4. Code location index |
| How HDR10+ metadata is read, the three bugs | Part 5. HDR10+ |
| HDR Vivid detection and P8.4 | Part 6. HDR Vivid |

---


## Part 1. Work Handoff and Current Status (originally DOVI_WORK_HANDOFF.md)

> ⚠️ **This part was written on 2026-10-17; its "current status" is now out of date.**
>
> - At the time it said "everything is only on the local custom branch, not pushed", but **it has since been raised as PR #13 / #56**
> - The commit hashes listed then (`e1d39c93` etc.) are historical points; see `git log` for the latest state
>
> **The latest PR and merge status** is recorded in local working notes, not in this repository.
> What this part preserves is **why things were done this way and how they were verified technically**; that part does not go out of date.

New sessions should start reading here instead of rediscovering everything from scratch. Every conclusion has been verified by measurement or compilation.

### 1. Current status (2026-10-17 snapshot, out of date)

> This section is kept only as a historical record: the commit chain, the presets and conclusions of the time all stop at 2026-10-17.
> **For the latest status see the local working notes** (not in this repository); for HDR see Parts 5 and 6 of this document.

Committed (**all only on the local custom branch, not pushed**; the user asked to push only after acceptance):

- Commits after P3-2 / P3-3 are at the top of `git log --oneline` (this file is committed together with the follow-up changes)
- e1d39c93 feat(dovi): let level-1 brightness drive the present curve (P3-2a..d)
- 6628626e feat(dovi): map level-1 brightness onto the static curve (first half of P3, pure functions)
- d1f462d8 feat(ui): add a dedicated Dolby Vision card (P2b, accepted by the user)
- d05b2a7c feat(dovi): expose profile/RPU through the source snapshot (P2a)
- P1 series: 9e2514dc / 9ea7961e / 34683d4e / e2c4134c

Completion:

| Step | Status | Notes |
|---|---|---|
| P3-2a..d | ✅ | VideoPresenter holds the current frame's L1 and, when the setting is on, sends the effective curve into the blit |
| P3-3 | ✅ | Real setting: a "Follow dynamic metadata" toggle in the Dolby Vision card; preference + per-title/per-display memory; i18n in four languages |
| P3-3 fix | ✅ | 4f24d9bd: following **only changes the highlight start, not the peak cap** (the cap is the anchor of the mid-grey gamma; changing it darkens the whole picture) |
| P3-4 | ✅ (strategy side-by-side comparison) | Side-by-side comparison with mpv v0.41 / libplacebo v7.376: when the panel is capable enough, the professional implementations **do not compress** either; we are at -0.62%, consistent; the visual impression is up to the user |
| P4 | ✅ (conclusion: no change) | Metadata is already "reported according to the curve's actual output" (`clampMetadataToCurve`); the 6.8% deviation from following is at noise level; per-frame reporting would introduce a flicker risk. See below |

#### P3-4 side-by-side comparison evidence (2026-10-17)
Commands and artifacts: `D:\DSH\.dsh-tmp\dovi-follow\mpv\dbg.log`

- mpv detection: `Dolby Vision - version 1.0, profile 8, level 6, RPU 1, EL 0`;
  decoded format `yuv420p10 dolbyvision/bt.2020/pq`
- Output: `\\.\DISPLAY2, 3840x2160 @ 10 bits, RGB_FULL_G2084_NONE_P2020`,
  `swapchain format R10G10B10A2_UNORM`, flip-model: the same path as our HDR10 passthrough
- Mapping: libplacebo's shader has `#define tone_map(x) (a*x+b)`, and a full-text search finds **none of**
  `bt2390 / hermite / spline / mobius / reinhard / hable` → when the content peak of 336 nit is far below
  the panel's capability it **does no non-linear compression** and sends PQ through unchanged
- Our same frame: -0.62% at 336 nit, 0.00% for 1~320 nit (locked by contract tests)
  → Conclusion: our "0.85 factor + closing at the content peak" is **not an aggressive approach** for HDR passthrough,
  and matches the professional reference behaviour; real compression is left to the user's static curve (which scales with displayPeakNits)

#### An open pre-existing issue (within P4 scope)
The display peak reported by DXGI on this machine is in the 10000 nit range, so `resolveHdrTuning` scales the preset's
start 450 / cap 1200 up to the clamp limits 2000 / 4000, and for 336 nit content **the whole curve idles**
(the user will feel that "choosing a preset does nothing"). The user can work around it by manually entering "Display peak" in the UI; whether to give
this automatic value a sanity cap needs a P4 decision; do not change existing behaviour on your own.

#### P4 conclusion: HDR10 metadata **needs no code change** (verified 2026-10-17)
Checked `VideoPresenter::applyHdrMetadata` and `engine::clampMetadataToCurve`:

- It already "describes the output rather than the source": when the curve is enabled and `peakCapNits` is valid,
  `cll = min(sourceCLL, cap)`, `fall = min(fall, cll)`, with 2-second throttling and no resend when the value is unchanged.
- Measured data (p8_30s.mkv): source `maxCLL=359 / maxFALL=348`, the user cap is scaled to 4000,
  so the actual report is 359; following brings that frame's maximum output down to 336, a 6.8% deviation, which is at measurement-noise level
  and not enough to make the display do a wrong second mapping.
- Changing it to "report MaxCLL per frame peak when following is on" would mean changing metadata every 2 seconds or even faster,
  and the display might repeatedly restart its own tone mapping (flicker); the gain (359→336) is far smaller than the risk.
  → **Keep as is.** Only revisit if a strong compression mode appears in future where "following cuts highlights by more than 30%".

#### The one item truly worth product follow-up (outside DV scope, user informed)
The automatic `displayPeakNits` value comes from DXGI's `MaxLuminance`; this machine reports around 10000, and `resolveHdrTuning`
uses it to scale the preset proportionally up to the clamp limits → the static curve idles for 336 nit content.
Feasible low-risk fixes (not implemented): give the automatic value a reasonable cap, or mark in the UI that "the system-reported value is suspicious,
please enter the real peak manually". The user can currently work around it by entering it manually.

Package status (current deployment directory `D:\Program\Lumivo-2.1.1-NVIDIA-win64-portable`;
the old path `D:\Projects\Lumivo-NV\...` is obsolete):

Active exe = .p5 = see the hash at the end of this reply (includes P1+P2+P3)
.orig author version = 7ADD56B9651D6B62... (never touched)
Both qml\Lumivo and qml.p5\Lumivo already contain the Dolby Vision card (with the new toggle)

### 2. Key facts measured (including additions from this round)

- FFmpeg's AV_FRAME_DATA_DOVI_METADATA does reach the frame; with `LUMIVO_DOVI_TRACE` the log shows dovi-probe present=1
- L1 extraction is correct: p8_30s.mkv → maxPq=0.6339 (dovi_tool gold standard 2596/4095)
- PQ→nit: 0.6339 PQ = 336 nit; 0.85×336 = 286, measured highlightStartNits=286
- **The curve must be turned on** for any visible effect: with `hdrCurve.enabled=0` the blit's curveFlag=0 and dimensions are not used
- **`describeStages()` is the single source of truth**: in `EnhanceGraph::initialize()`, `desc_=desc` overwrites the whole description,
  so any "newly added live field" must be written into `describeStages` in `include/lumivo/engine/GraphDescription.h`,
  otherwise it only lives briefly during applySettings and is lost as soon as the graph is rebuilt (opening a file, backend recovery). The curve's hdrCurve is here.
- **Do not** use the tuning block of the session/preset library to persist this kind of toggle: the bridge's `revalidate()` rewrites pending settings from the runtime configuration,
  and values in the block get reset to defaults (hdrCurve only survived back then because `commitHdrTuning()` rewrote it afterwards).
  This round we tried putting doviFollow into ChainGlobalSettings and bumping library→v14 / session→v9; in practice the session was rejected
  (`[ERROR] [ui-session] mode session is corrupted, unreadable or of an unsupported version`), so everything was rolled back and preference persistence was used instead.
- Usable persistence channels (verified in practice): `doviFollow` in `qml-preferences.v1.json` (global fallback)
  + `hdrTitles[].doviFollow` / `hdrProfiles[].doviFollow` (per title/per display, the same memory as the curve)
- Hand-written chain-session.v1 files are unreliable as fixtures: a v1 session has only 9 fields/configs, adding a field requires converting the whole file to a new version,
  and if it is wrong it is rejected and **the original file is kept, not overwritten**; the symptom is "the setting did not take effect but the file did not change"
- **`peakCapNits` is also the anchor of the mid-grey gamma** (`hdrCurveLuminance`: g=log(mid/peak)/log(203/peak)),
  so following **must never** change it. Measured with a real preset (mid 175 / start 450 / cap 1200): changing cap to follow
  the frame peak 304 makes 1 nit drop 78%, 100 nit drop 18%, and 1000 nit get hard-clamped down by 61%; the whole picture darkens,
  and per-frame cap fluctuation makes the picture "breathe". The current implementation only changes `highlightStartNits`, and **only adjusts it downward**
  (when the user's start is below the frame peak it is kept, so compression the user has set is not weakened).
- The roll-off range (dims[12]) closes at "the content's own peak" when following, but `dims[13]` (the hard cap) is still the user value:
  otherwise a high display peak (e.g. a system-reported 10000 nit) would make the slope extremely gentle, which is the same as no compression.
- Measurement basis (local log): p8_30s.mkv content peak 336 nit, user preset after display-peak scaling
  start=2000 / cap=4000; after following takes effect start=286 (n=0), 273 (n=200, frame peak 321), cap stays at 4000

### 2.5 Established implementation facts for P5 (P7 dual layer) (2026-10-17)

Measured with `D:\share\Dolby Vision\[Dolby] ... Full Enhancement Layer Test` (Dolby's official FEL test clip):

- Container: `profile 7, level 6, RPU 1, EL 1, BL 1`; dovi_tool demuxes BL 67.2 MB / EL 44.7 MB
  (EL = 66% of BL → FEL, not MEL)
- **FFmpeg cannot see the EL at all**: `demuxer: opened streams=1`, NALs with `layer=0` in packets,
  `sideDataElems=0`. So `AV_FRAME_DATA_DOVI_METADATA` only has the RPU, no EL.
- **But the EL has been in the packets we receive all along**, interleaved with the BL as **NAL type 63** (Dolby private, unspecified type):
  ```
  7e 01 + complete standard NAL        ← this is the wrapping rule
  7e01 4001… = inner type 32 (VPS)
  7e01 4201… = inner type 33 (SPS)
  7e01 4401… = inner type 34 (PPS)
  7e01 4e01… = inner type 39 (SEI)
  7e01 2601… = inner type 19 (IDR slice)
  7e01 0001… = inner type 0  (TRAIL_N)
  ```
  The RPU is **type 62** (`7c 01` wrapping, one per AU, about 376 bytes).
- **The EL's parameter sets are not in hvcC**, but in the TrackEntry's `0x41E4 BlockAdditionMapping`:
  `0x41E7`=name ("hvcE" / "dvcC"), `0x41ED`=data. hvcE is in hvcC format (795 bytes, contains VPS/SPS/PPS).
- After stripping `7e 01` the EL can be decoded directly: **1920x1080 yuv420p10 pq** (the BL is 3840x2160).
- Decoding the EL alone reports reference-frame warnings (`Could not find ref with POC n` / `First slice in a frame missing`),
  but it **produces frames continuously**; using the EL.hevc split out by dovi_tool as a control, the error count is **exactly the same (12060)**,
  proving our extraction is equivalent to it and these warnings are inherent to the residual layer.
- Extractor prototypes: `D:\DSH\.dsh-tmp\dovi-follow\{make_el_test,extract_el_full,probe_el_subtype,naldump}.py`
- Corroboration from mpv: it has a `Dolby Vision Profile 7 splitter` + `enhancement_pair`, but in practice on the same file
  pairing fails (`el_newer; el head 1.752000`) and it only ever sends the BL → **even mpv does not really use the EL**;
  the comments in libplacebo's dolbyvision.c also state explicitly that P7 only uses L1 metadata.

Remaining work (P5.3/P5.4):
1. In MediaFileSource, extract type 63 on demand (strip `7e01`) + split out hvcE as the EL decoder's extradata,
   and build a second decode path (1080p → needs 2× upsampling to align with the BL)
2. GPU merge: use the RPU's reshaping parameters (FFmpeg's `AVDOVIRpuDataHeader` already parses them:
   `coef_log2_denom` / `bl_video_full_range_flag` / `el_bit_depth` / piece-wise curves / MMR)
   to do inverse reshape + add the EL residual → 12bit
3. If any step fails or performance is insufficient, fall back to the existing BL+RPU path, and verify with both the FEL Test/Control clips


### 2.6 Final state of P5 (wrap-up on 2026-10-17)

The P7 dual-layer enhancement layer **has been implemented and runs end to end**; it is off by default, and the UI toggle is at
Pro page → Dolby Vision settings → "Merge enhancement layer (Profile 7 dual layer)".

| Sub-item | Status | Evidence |
|---|---|---|
| P5.1 Where the EL is / how it is wrapped | ✅ | The EL is in NAL type 63, `7E 01` + standard NAL; parameter sets are in the TrackEntry's `hvcE` (not in hvcC) |
| P5.2 Independent EL decoding | ✅ | 1920×1080 yuv420p10le; 1200 frames / 1238 packets; 0.07 ms/packet; measured residual −13…+17 |
| P5.3 GPU merge | ✅ | With the toggle on, the picture changes by 0.23~0.29 per frame (1.2% overall); with it off it is **bit-identical** |
| P5.4 Fallback | ✅ | Profile 8 / Control clip: `bound=0`, zero EL activity, normal playback |

#### Implementation locations

- `src/source/MediaFileSource.cpp`: `extractEnhancementNals` + `feedEnhancementLayer`
  (a second software decoder, in error-tolerant mode), `out.doviEl` / `out.doviP7`
- `include/lumivo/pipeline/DolbyVisionP7.h` + `DoviP7Constants.h`: parameters are packed into
  `dv0..dv6` (`dv6.w=2` means reconstruct, `=3` means reconstruct and draw the residual as greyscale)
- `include/lumivo/engine/DoviBlElCompose.h`: CPU reference implementation (locked by 7 unit tests)
- `shaders/YuvToLinearRgb.hlsl`: `ReconstructLumaP7` (t12 = EL luma, R16_UINT)
- `src/pipeline/EnhanceGraph.cpp`: `uploadElLuma` + binding slot 12 + writing parameters

#### Three pitfalls that fooled us (all disguised as "the feature has no effect")

1. **`dv6.w` was written as `params[24]`** (that is dv6.x). The shader always read 0, so compositing never ran;
   and the unit test asserted the same wrong slot, so it stayed green. **Lesson: write assertions against the semantics, not against the implementation.**
2. **The shader was never deployed**: only the exe was copied, the `.dxil` was still the old one (20596 vs 21808 bytes).
   **Lesson: the deployment checklist must include `shaders/*.dxil`.**
3. **Playback position memory**: the second run resumed from the previous position, so the two runs' pictures were completely out of sync and the comparison was meaningless.
   **Lesson: automated comparisons must use a fresh data-dir (clear `positions`).**


#### Final conclusion on P5 (wrap-up on 2026-10-17)

The pairing mechanism **is working end to end and verified**: `read()` holds back up to 3 base frames and waits until their respective enhancement layer frames
arrive by timestamp, then delivers them together; if paired, they are composited, otherwise it falls back to the base layer. Log evidence:

```
PAIRED held pts=542 el=1
[dovi-el-gpu] bound=1 frames=3 ready=1 el=1
```

**But the pairing rate is capped by the enhancement layer's frame output rate.** The timestamps the decoder actually emits jump:

```
83 → 250 → 292 → 334 → 501 → 542 …      missing 125, 167, 209, 375, 417, 459
```

The base layer has every frame, but only some of the enhancement layer frames can be decoded (measured at under 20%), and enlarging the buffer/wait window
(8→32, 3→8) **did not improve the pairing rate at all**: the missing frames are simply not there.

From this we can conclude:

| Approach | Does it solve it |
|---|---|
| Enlarge the pairing window | ❌ Measured to be ineffective |
| B′ (packet queue + read-ahead) | ❌ It changes the packet feeding rhythm, not the dropped frames |
| B (independent decode thread) | ❌ Same as above |

The root cause of the dropped frames is in the decoding of the enhancement layer stream itself (the reference frame chain is broken, FFmpeg skips whole frames with incomplete reference structures),
not in the stream-fetching architecture. **Unless the decode path is changed, this is the ceiling of the image quality gain.**

Therefore: the feature is kept (mechanism, code and documentation all complete), **with the toggle off by default**. If FFmpeg's EL decoding
improves in future, this pairing mechanism can benefit directly without being redone.

This round also fixed two bugs that disguised the feature as "not taking effect", both worth remembering:

1. **The preference restore for `doviP7Compose` was nested inside the `doviFollow` conditional branch**: when the preferences file had no
   `doviFollow`, this toggle always read back as false. Every test directory was broken because of this.
2. **Parameter packing depended on the condition "this frame has an EL"**: after pairing moved to the upper layer, the packet at packing time never had
   an EL, so `ready` was always 0 and nothing was composited even when paired.


#### 2026-10-28 fix: crash root cause and pairing rate (P0 + P1)

The 2026-10-17 conclusion was "the pairing rate is capped by the EL output frame rate". That judgement **was wrong**. There are two real causes,
both in our own code.

**P0: the d3d11va surface pool was exhausted by leaked paired frames (crash, `code=-12`)**

To wait for the EL, `read()` ran `av_frame_clone` on the base frame and put it into `baseWaiting_`; on delivery it handed the raw pointer to
the caller but **never freed it**. Each clone holds a ref on a d3d11va surface, and this decoder's surface array is
**fixed-size** (measured in the log as `array=20`), while Lumivo had never set `extra_hw_frames`:

```
[media] decoder: d3d11va decoded surface 3840x2176 ... array=20 slice=19
[engine-stall] frame=12 ...
[media] decoder: send_packet failed code=-12 text=Cannot allocate memory
```

Of the 20 surfaces, the DPB permanently holds about 8, leaving 12 to cycle, exactly the 12 frames before the crash. Upstream mpv, in
`video/decode/vd_lavc.c`, states this very plainly ("every frame ... pins a surface from
the fixed pool") and reserves 6+8 surfaces for the BL decoder; we did not.

Fix: the clone handed to the caller is freed at **the entry of the next `read()`** (the caller only borrows it until the next read anyway,
and `EngineController::retainCandidate()` makes its own copy first); seek, hardware-to-software fallback and close
also clean up; when P7 is enabled, 10 extra surfaces are reserved for hardware decoding (measured: the pool went from `array=20` to `array=30`).

**P1: pairing was always one frame short, and the staleness check used the wrong reference**

By design the EL decoder is **one frame behind** the base decoder (sending packet N yields the frame for N-1):

```
attempt base_pts=42  cached=[0]      ← BL 42 is waiting, the cache only has EL 0
attempt base_pts=83  cached=[42]
attempt base_pts=125 cached=[]       ← both 0 and 42 were deleted as "stale"
```

The newly added "drop stale EL" logic used **the BL frame currently being probed** as its reference, so it deleted **the frame still needed by
an older BL frame in the queue**, and nothing could pair. It now judges against `baseWaiting_.front()` (the oldest waiting frame),
and the pairing tolerance was changed from exact equality to 2 ticks.

**P1: switched to FFmpeg's built-in `dovi_split` for stream splitting**

The hand-written walk only works when "the parameter sets happen to appear in the stream", and cannot recover after a seek. FFmpeg 9.0's
`dovi_split` BSF does the same thing and additionally: takes the EL parameter sets from the container's `hvcE` record
(Matroska BlockAdditionMapping → `AV_PKT_DATA_HEVC_CONF`, which libavformat already attaches for us),
computes the EL size by halving according to the profile, and returns `EAGAIN` for AUs without EL. If the container has no hvcE it automatically falls back to the hand-written walk.
Also: when the RPU's `disable_residual_flag` is 1 for 24 consecutive frames, the stream is judged to be MEL and EL decoding is turned off.

**Measured (4K P7 FEL test clip, 120.036 seconds)**

| Item | Before fix | After fix |
|---|---|---|
| Playback | `-12` crash after 12 frames | Whole clip plays, 0 `-12`, 0 fallbacks |
| EL splitting | Hand-written NAL walk | `dovi_split filter ready mode=el EL 1920x1080 extradata=795 bytes` |
| Pairing | Most frames fail to pair | `PAIRED held pts=…` normal, `bound=1 frames=800` |
| seek | Not verified | 8 precise seeks, each re-paired within 2 frames |

Still not done: FEL reconstruction is luma-only (upstream libplacebo does three channels + pivot polynomials + 12bit);
the CPU reference implementation in `DoviBlElCompose.h` has full MMR but has not yet been ported to HLSL.


#### 2026-10-28 P2: three-channel residual and MMR inverse mapping

After P0/P1 playback works, but compositing only adds the **luma** residual and passes chroma through unchanged. Capturing one frame's RPU makes it clear this does not hold:

```
curve 0 (Y) : numPivots=9  mapping=poly(1)  coef=(0, 1<<23, 0)   → identity
curve 1 (Cb): numPivots=2  mapping=MMR     mmrOrder=3
curve 2 (Cr): numPivots=2  mapping=MMR     mmrOrder=3
nlq: offset=512 slope=2048 threshold=0 inMax=1048576 (identical for all three components)
```

Two facts:
1. **Each of the three components has its own LINEAR_DZ quantizer**, so the residual must be dequantized per component;
2. **The chroma inverse mapping is an MMR polynomial**, not identity. Taking Cb as an example, the weights are
   `0.762·c + 0.381·c² + 0.1905·c³` (after normalizing by `coef_log2_denom = 23`),
   almost unchanged near 0.5 and deviating further from identity the farther from the center.

Implementation:
- The parameter layout is now one NLQ set per component (`dv0..dv2`), `dv3` holds bit depth/denominator, `dv4/dv5/dv6` hold the MMR constants,
  modes and orders;
- The MMR weights do not fit in the constant pool (all 60 are used), so they go into an **18×1 RGBA32F coefficient texture (t14)**,
  uploading 288 bytes per frame;
- The chroma planes are uploaded to **t13 (R16G16, 960×540)**, bilinearly upsampled the same way as luma sampling, then rounded;
- The pass's extra SRV range was extended from `t8..t12` to **`t8..t14`** (missing this change causes
  `CreateComputePipelineState failed constants=60 extra=5`, because the shader references registers outside the range).

`ReconstructP7` is now: per-component NLQ dequantization → per-component inverse mapping (identity or MMR) →
sum of the three → 12bit quantization. It is structurally equivalent to libplacebo's `sh_dovi_compose_nlq` + `sh_dovi_reshape`,
the only difference being that we require "single-piece MMR" or "identity"; other curves still fall back to BL.

**Measured**: `reconstruction parameters packed nlqOffset=512 slope=2048 coefDenom=23 modes=0/1/1 mmrOrders=0/3/3`
matches the RPU exactly; the residual image (`LUMIVO_DOVI_P7_DUMP=1`) shows the high-frequency detail of the night city scene,
not a fully blown-out screen, which shows the NLQ magnitude is correct.

Still not done: multi-piece curves (more than 2 pivots per component with differing pieces) and sources with `ext_mapping_idc != 0` still fall back to BL.

#### 2026-10-28 re-check: packed correctly, read incorrectly

Half of P2's "measured and passing" was overturned by our own review. Re-checking the 1013 changed lines turned up two defects.

**Defect 1: the Cb MMR inverse mapping was never executed**

The shader used **the luma mode flag** to decide whether to process Cb, and then wrote the result into the Cb slot:

```hlsl
// wrong
if (dv5.y > 0.5) base.y = MmrEvaluate(1, sig, dv4.z, int(dv6.y + 0.5));
if (dv5.z > 0.5) base.z = MmrEvaluate(2, sig, dv4.w, int(dv6.z + 0.5));
```

`dv5.y` is mode[0] (Y's). In this source Y uses an identity mapping → `dv5.y == 0` → **the whole branch is never entered**,
so Cb was always treated as identity; Cr did enter its branch, but took Cb's constant. The correct version has each component read its own triple:

| Component | mode | constant | order |
|---|---|---|---|
| Y | `dv5.y` | `dv4.z` | `dv6.x` |
| Cb | `dv5.z` | `dv4.w` | `dv6.y` |
| Cr | `dv5.w` | `dv5.x` | `dv6.z` |

**Why it was not caught at the time**: the log printed `modes=0/1/1 mmrOrders=0/3/3`, so **the packing side was completely correct**;
and with the consumer side misaligned the picture still looked normal, because
(a) in this source the `mmr_constant` of all three components is 0,
(b) Cb's mapping `0.762c + 0.381c² + 0.1905c³` is approximately identity near 0.5 and only deviates at the extremes.

**Lesson: parameter logs can only prove "packed correctly", not "consumed correctly".** To prove the latter, the parameters have to sit
where an error would become visible, for example comparing against a frame away from mid-grey with non-zero constants on all three channels.

**Defect 2: the engine cached a borrowed EL frame**

`out.doviEl = elFrame_` is a borrowed pointer, and `elFrame_` gets `av_frame_free`d at the next pairing, when MEL shuts EL off, or on a decode failure.
Yet the engine's `retainCandidate()` stored the whole `pkt` (including that pointer) in
`cachedPacket`, and later passed it to `graph->process(...)` on replay → possible read of freed memory.

The trigger window is narrow (it requires `initialFileFramePending`, and P7 content is usually HDR, which does not reach
the `pausedEligible` replay path), but it does exist. Fix: null out `doviEl` when caching, so the replayed frame
falls back to the base layer; visually it affects a single frame.

**Lesson: once a borrowed pointer is cached by an upper layer, its lifetime is no longer controlled by the lender.** Either narrow it at the hand-off
(here, by nulling it), or truly transfer ownership.

#### Multi-piece curves: measured, then decided not to implement (2026-10-28)

P2 only supports "identity" and "single-piece MMR" inverse mappings; all multi-piece curves fall back to the base layer. The judgement at the time was
"we have no multi-piece sources at hand, so even if implemented it could not be verified". Later, per-frame statistics (`P7 mapping frames`) were added;
results for three sources:

| Source | Type | Refused frames | Ratio |
|---|---|---|---|
| `FEL TEST ST DL P7 CMV4.0 4000nits V4` | Test clip | 0 / 600 | **0.0%** |
| `FEL RPU_EL test` | Test clip | 4 / 300 | **1.3%** |
| `Despicable Me 2010` UHD remux | **Real movie** | 9 / 600 | **1.5%** |

**Test clips and the real disc agree: multi-piece frames are about 1.5%, i.e. one frame every 60-70 frames, roughly once every 3 seconds.**
Not compositing 1.5% of frames shows up visually as an extremely slight jump, and does not amount to "an inconsistent picture".

So: **no multi-piece support** (cost 300-400 lines, benefit 1.5% of frames). This is not laziness; it is a trade-off made after
measuring. If we later meet a source that uses multi-piece curves throughout (a high `refused` ratio), the counter will expose it immediately,
and we can do it then, with ready-made verification material.

Correcting a misjudgement along the way: the log showing `identity ↔ multi-piece` flipping back and forth looked like "whole stretches alternating",
but that is because **it only prints on state changes**. The actual count is only 1-2%; "looks like half" is an illusion caused by the shape of the log.

#### L5 active area: found it, but leaving it alone (2026-10-28)

The DV L5 extension block describes the "active picture rectangle"; mpv exposes it via `dovi-level5-mode` (`mask` paints black /
`crop` cuts away). Measured on two sources:

| Source | L5 active area | Active picture |
|---|---|---|
| `[Dolby] FEL Test` | top=275 bottom=276 | 3840×1609 (2.39:1) |
| `Despicable Me 2010` | top=42 bottom=42 | 3840×2076 (1.85:1, almost no black bars) |

Conclusions:
- **`mask` brings no benefit**: Lumivo outputs HDR/PQ, black bars are 0 in the PQ domain and already display as pure black,
  unlike SDR mapping where they can be lifted to grey.
- **`crop` is only a display preference**: cropping a 2.39:1 picture to fill the window changes the framing, and most players do not crop by default.
  If we really did it, it would be ~50 lines (pass L5 to the presenter, compute `videoRect` from the active-area proportions), off by default.

So for now it is only logged, not applied. The data stays in the log; revisit when needed.

#### Profile 5 measured (2026-10-29)

P5 had always been the only main path in this project with code review but no real data. Once a source was found, this was filled in:

Source `Wednesday S02E01 2022 2160p NF WEB-DL DDP5.1 Atmos DV H.265` (Netflix, 8.2 GB).

```
[source-dovi] profile=5 level=6 compatibility=0 bl=true el=false rpuDeclared=true route=2
[source-dovi] base layer pinned to PQ for profile 5
[source-dovi] profile 5 base layer converted as IPT-PQ-C2: RPU reshaping (per-frame,
              projected on {1,sqrt(x),x}) -> RPU ycc_to_rgb -> PQ EOTF
              -> RPU rgb_to_lms x fixed HPE LMS->BT.2020 -> PQ OETF
[source-dovi] profile 5 constants ycc_to_rgb=[1.000, 0.0975, 0.2052 | ...]
              lms_to_rgb=[3.2388, -2.3256, 0.0867 | ...]
```

Colors look correct (a wrong IPT-PQ-C2 mapping would show an obvious green or purple screen), and the log has 0 errors.

Two logging defects were fixed along the way:

| Problem | Consequence |
|---|---|
| Unconditionally printed "8.1 is PQ" when pinning the base | The profile 5 log talked about 8.1 |
| profile 5 also printed the P7 curve diagnostic "supported" | The packer was short-circuited and the report held default-constructed values, effectively asserting "curves usable" for a stream with no enhancement layer |

How to construct a fake P5 (edit the container's DoVi configuration record; this verifies P5's gating logic, not the conversion):
change the `DOVIDecoderConfigurationRecord` starting 7 bytes after `dvcC` in the MKV to
`profile=5, el=0, bl=1, compatibility=0`. Lumivo then enters the P5 path and, because
the RPU is still a P7 one without the color block, correctly refuses it, which is exactly what verifies the "do not force a conversion" defensive logic.

#### Profile 8's base type is determined by the compatibility ID, not the profile number (2026-10-29)

A common mix-up is swapping 8.2 and 8.4. Per Table 2 of Dolby's bitstream profiles document:

| CCID | Label | Base |
|---|---|---|
| 0 | Dolby Vision proprietary | P5 |
| 1 | HDR10 | P8.1 |
| 2 | **SDR** (BT.1886 / BT.709) | **P8.2** |
| 4 | **HLG** | **P8.4** |
| 6 | Blu-ray | P7 |

So:

- **Dolby Vision recorded on an iPhone has an HLG base, i.e. Profile 8.4**
- **The SDR-compatible base is Profile 8.2**

The code decides by CCID rather than by profile number (`route()` in `source/DolbyVision.h`), and
pins the color tags accordingly: `matches()` requires HLG to be `transfer==HLG && BT2020` and SDR to be
`!isHdrPath() && BT709`.

Confirmed by measurement: the Galaxy video from Bilibili is `profile=8 compatibility=4`, and the log shows
`base layer pinned to HLG`.

One detail: the official Table 1 only lists CCID "1 or 4" for Profile 8; officially CCID 2 corresponds to
Profile 9 (AVC 8-bit). But in practice files with `profile=8 compatibility=2` do exist
(Jellyfin also accepts 1/2/4), so "P8.2" is a practical name. Deciding by CCID handles both cases
correctly.

**Forgery method for verifying routing** (when no P8.2 source is at hand): in any DV file, change the `DOVIDecoderConfigurationRecord` in `dvcC`
to `profile=8, el=0, bl=1, compatibility=2`,
and Lumivo will take the SDR branch. The verdict depends on just two log lines:

```
[source-dovi] profile=8 ... compatibility=2 ... route=3     ← 3 = DolbyBaseLayer::Sdr
(and there is no "base layer pinned to" line: an SDR base is not pinned with an HDR tag)
```

The picture will be wrong, because the forged file's base is actually PQ but is interpreted as BT.709. So this can only verify routing and
color pinning; it **cannot** verify the real value of P8.2, where its RPU **lifts** the SDR base to HDR.

**This part is not implemented.** P8.2 is currently positioned as "compatibility playback": the SDR base is shown the way a non-DV device would show it,
without applying the RPU. It is the same kind of trade-off as P8.1, just with a bigger loss (P8.1's base is itself close to the DV
result, while P8.2's base is only SDR). Doing the lift would need an SDR→HDR reshaping pipeline, comparable in scale to P7's
three-channel reconstruction, and likewise with no source to verify against.

#### Profile 10 (Dolby Vision in AV1): plays, but FFmpeg is still missing two pieces (2026-10-29)

P10 is Dolby Vision carried in AV1 (`dav1.10.xx`); the metadata lives in **AV1 T.35/EMDF OBUs**,
not HEVC NALs. The sample entry in MP4 is `dav1`, and the internal structure is `av1C` + `dvvC`.

**Test material**: the P10 test stream from Dolby's official online delivery kit (AV1 10-bit, 47 seconds, 25fps,
four tiers 480p/720p/1080p/4K, directly reachable from mainland China, no DRM):

```
https://ott.dolby.com/OnDelKits/Dolby_Vision_Online_Delivery_Kit/v1/test_signals/clear/P10_25/master.m3u8
```

### Bug fixed: CCID 0 was treated as "unsupported"

This test stream has `dv_bl_signal_compatibility_id = 0` (defined by Dolby as "Dolby Vision
proprietary"), while the routing at the time only mapped 1/2/4, so it fell into the default branch and playback was refused outright.

But Dolby's Table 2 gives the VUI for Profile 10 with CCID 0 as `1, 9, 16, 15, 1`:
**16 = PQ, 9 = BT.2020**, i.e. a PQ base that simply does not declare compatibility. It is now routed to HDR10
and pinned to PQ.

### Two upstream FFmpeg gaps

| Gap | Symptom | Status |
|---|---|---|
| The `dav1` sample entry is not mapped by `isom_tags` | The demuxer reports `codecId=0`, completely undecodable | **Work around by remuxing**: change `dav1` in the init segment to `av01` and it plays immediately (the payload is av01 + dvvC to begin with) |

**There is only this one gap.** P10 in an `av01` wrapper is fully usable: the `dvvC` configuration is readable,
**and the RPU in the AV1 OBUs is readable too** (measured `extension blocks=5 levels=[6,1,2,4,5]`,
i.e. L1/L2/L4/L5/L6 are all present), and L1 following also works (`source=DV10`).

> Correction: earlier, from a 480p file whose fourcc had been rewritten, we only saw the configuration and no RPU, and on that basis wrote
> "FFmpeg does not parse DV RPU in AV1", which was wrong. Retesting with the original 1080p `av01` file,
> the RPU is fully readable.

### Measured

```
opened 854x480 dur=47.36s avgFps=25.000 codec=av1 pixelFmt=yuv420p10le transfer=5
decoder: d3d12va decoder opened codec=libdav1d
[source-dovi] profile=10 level=1 compatibility=0 bl=true el=false rpuDeclared=true route=2
[source-dovi] base layer pinned to PQ for profile 10
```

The 1080p `av01` version is more complete: `extension blocks=5 levels=[6,1,2,4,5]`,
`decoded RPU observed`, and the following log shows `source=DV10`.

So the actual state of P10 is: **the `av01` wrapper is fully usable; the `dav1` wrapper has to wait for FFmpeg to add
that one `isom_tags` mapping.** The latter can be worked around by remuxing yourself, with no change to this project's code.

The test stream's nominal L1 value is close to 10000 nits (`maxPq=0.9995`), so it is stopped by the following logic's
"suspicious metadata" clamp (no following above 4000 nits); this is expected behavior, not a P10 problem.

#### Log pitfall: the P7 diagnostic counter is only meaningful for profile 7 (2026-10-29)

The `P7 mapping frames supported=/refused=` counter measures "how many frames have P7 reconstruction
curves that can be computed". It originally had no profile guard, so Bilibili's Dolby Vision tier (P8.4) would print:

```
[source-dovi-el] P7 mapping frames supported=0 refused=300 (100.0% base-layer-only)
```

**P8 has no enhancement layer, so there is no such thing as "refused"**: playback is completely normal, and it is this log line that is lying.

Fixed: it is only counted and printed when `profile == 7`. After verification the line is gone, and P8.4's
`route=4` (HLG) and `hdr-route input=HLG` output are unchanged.

**Same lesson as the EMA bug**: when you see a "100% failure" number, first confirm it applies to the current
format, then judge whether something is really broken.

#### L2 / L8 trim metadata: the data is there, but nobody uses it, and we should not guess (2026-10-29)

Researched once; the conclusion is not to do it. Recorded here to avoid researching it again later.

First, correcting a common misconception: **L2 is not "local tone mapping"**. In Dolby's metadata levels, L2 is a
**trim pass**: tone curves and gamut adjustments pre-made for different target displays (100 / 600 / 1000 nits, etc.),
a per-scene global adjustment, not spatially partitioned mapping. L8 is the CM 4.0 version of trim,
a superset of L2 with extra fields such as `target_mid_contrast`, `clip_trim` and `style_id`.

Measured sources do carry this data (`2` and `8` are visible in the `extension blocks` levels list):

| Source | L2 | L8 |
|---|---|---|
| "Wednesday" S02E01 (Netflix P5) | 3 | 1 |
| `FEL TEST ST DL P7 CMV4.0` | 1 | 1 |

But **not a single** open-source implementation reads them:

| Project | Status |
|---|---|
| libplacebo | Only does reshaping + `st2094` tone mapping driven by L1 |
| mpv | Follows libplacebo |
| dovi_tool | RPU processing tool (info / convert / export), does not render |

**The root cause is not difficulty, it is that the target device is unknown.** Each L2/L8 trim is bound to a
`target_display_index` ("for a 600-nit TV"). In TV-led mode the TV knows which tier it
belongs to; a player-led player can only guess the display peak from EDID, and **guessing the wrong tier makes the picture worse
than doing nothing**.

The order to follow if we really do it: L2 first (few parameters, clear tier semantics), L8 once CM 4.0 sources become more common.
The precondition is having a way to verify first: there is currently no Dolby reference player for frame-by-frame comparison, so even if implemented we could not prove
it is "correct".

#### "Full application of dynamic metadata" is not a to-do item, it is a capability boundary (2026-10-29)

This item is often listed as "not done", but it is not something that can be "finished".

Dolby calls its per-frame display management Display Management (DM). It is licensed technology with no public specification.
All the open-source world can achieve is an approximation:

| Implementation | What it actually does |
|---|---|
| libplacebo / mpv | Reads L1 `max_pq` / `avg_pq`, computes a knee following the ST 2094 approach, and applies it to its own tone mapping |
| Lumivo | Reads L1 and only moves the roll-off start point (compresses earlier than the user curve, never raises it); off by default |

Both are "use the L1 signal to drive a generic mapping"; neither is DM. The only difference is how L1 is used.

To be "complete", three things are missing, and none of them is a matter of engineering effort:

| What is missing | Why we cannot get it |
|---|---|
| The DM mapping algorithm | Dolby does not publish it; a licence is required |
| L2/L8 target-device binding | The player does not know which tier the display belongs to (see the previous section) |
| A means of verification | There is no Dolby reference player to compare against frame by frame, so even if we built it we could not prove it is "right" |

Even the "Dolby Vision support" of commercial players (PowerDVD, JRiver) goes TV-Led: they pass the RPU
unchanged to a supporting display device and do not compute DM themselves.

So when evaluating this item, the right question is not "when do we do it" but "do we want to push the approximation harder":

- Make L1 following thorough (not only compressing downwards, but having the whole curve follow): about 200 lines, and it will move the picture more often
- Add L2 trim (tier selection + application): about 150-200 lines, with tier selection based on guessing

Both are nice-to-haves, and neither can be proven to be more "right" than what we have now.

#### Retrospective (2026-10-17): fixed 4 defects

A full read-through of the whole Dolby Vision path found 3 defects in the P7 part and 1 out-of-bounds access in the reference implementation:

| # | Location | Problem | Consequence |
|---|---|---|---|
| 1 | `takeElForPts` | After the frame is taken out of the timestamp table it is handed to a local pointer, and no member owns it | Each successfully paired frame leaks about 3MB (1080p AVFrame) |
| 2 | seek path | Only the base layer decoder was flushed | After a seek the enhancement layer keeps the old reference chain, and the first frame may be garbage |
| 3 | `feedEnhancementLayer` | A leftover `elFrame_` allocation that is never filled | Dead code |
| 4 | `doviInverseMap` | `pivots[num_pivots - 1]` does not check `num_pivots` | Reads `pivots[-1]` when RPU parsing fails |

Items 1 and 2 are the most worth remembering: neither makes the feature "look broken"; they just silently eat memory, or produce an occasional odd frame after a seek.

#### Still unverified: MMR (chroma inverse mapping)

`doviMmrMapping` in `include/lumivo/engine/DoviBlElCompose.h` (5.4.2.3.3, third-order MMR feature expansion)
**has never run on real data**. The reason is that the chroma curves of this batch of sources take the same path as the other components; the only branch actually in effect
is the luma polynomial one.

- Structurally it is written to the spec (21 features in `tt[]` + per-order coefficient accumulation), but **no sample can prove it computes correctly**
- If we ever meet a Profile 7 source that genuinely needs MMR, this code must be verified on its own first, before talking about picture quality
- Verification method: find an RPU with `mapping_idc == 1`, split the stream with ffmpeg's `dovi_split`, and reconcile item by item against
  the spec; or export the parameters with `LUMIVO_DOVI_MAPPING_DUMP` and confirm that `mappingIdc` actually takes the value 1

Also worth noting, a useful tool discovery: `deps/ffmpeg/bin/ffmpeg.exe` exists and ships with the `dovi_split` bitstream
filter (`-mode bl|bl_rpu|el|el_rpu`). Any "is my implementation right" question can use it as an independent reference:
this time it was used to prove that "manual extraction matches the official split exactly (both decode only 87/2877 frames)".


### 2.7 HDR curve diluted by a fake peak (fixed 2026-10-17)

**Symptom**: adjusting the HDR curve (highlight protection, overall look) seemed to have no effect.

**Root cause**: `DisplayPeakInfo::plausible` was a copy of `valid`. The check described in the comment, "10000 nit paired with
0.000 black is the EDID ceiling, not a measurement", **was never written**. So:

```
DXGI reports 10000 nit  ->  plausible is still true  ->  presenter injects 10000
                   ->  resolveHdrTuning scales the curve by 10000/1000
                   ->  the user's 450/1200 actually becomes 2000/4000
                   ->  content peaks at only a few hundred nit, so the curve never triggers
```

**Fix**:
- `PresentSink`: `plausible = valid && !(peakNits >= 4000 && minNits < 0.01)`
- `VideoPresenter`: only inject `displayPeakNits` when `valid && plausible`
- When judged untrustworthy, do not scale (`displayPeakNits` stays 0), and the curve takes effect with the user's original values
- The UI states clearly "this value is the display's declared ceiling, not a measurement, so the curve was not scaled by it"

**Measured on this machine**: `dxgi output: peak=10000 black=0.0000 valid=1 plausible=0`,
`curveDisplayPeakNits=0` (previously 10000).

#### UI improvements made along the way

- Dolby Vision card summary: `Profile 7 · RPU present` → `Profile 7 (dual layer) · peak 1000 nit`
- Added a "Recommendation for the current source" row inside the card (reusing the curve card's `applyRecommendedHdrTuning`),
  with a gate: **not clickable for non-Dolby Vision sources** (HDR10 also carries luminance metadata; this check was missed at first)
- The 5 film memories in the user profile were unified to one generic baseline: reference white 203 (BT.2408), highlight start 450,
  cap and display peak 800, roll-off 110, strength 100; the original file has been backed up

#### One item evaluated and decided against

"Following effect feedback" (showing in the UI how many nit the current frame's following has compressed to). It is observability, not functionality;
it would need to span four layers (presenter / snapshot / bridge), and a value that changes every frame cannot be pushed straight to QML.
It has no value for normal use; toggling on and off for comparison is more intuitive.


#### Enhancement layer coverage ceiling: measured verification (2026-10-17)

The "about 3%" recorded earlier was computed with the base layer's 2877 frames as the denominator: **the denominator was wrong**. After doing
NAL statistics on the EL stream itself (extracting the raw stream with `ffmpeg -f hevc` + parsing the Annex B nal_unit_type):

| Metric | Value |
|---|---|
| Total EL stream access units (frames) | **1472** |
| IRAP (independently decodable I-frames) | **85** (IDR 30 + CRA 55) |
| Actually decoded | **87** |
| Slices per frame | 8 |

- **8 slices per frame**. Counting NALs gives 240 "IDR" and 440 "CRA"; those are **slice counts**,
  which divided by 8 give 30 and 55 frames. Early on, slices were mistaken for frames, which led to the wrong belief in a "theoretical ceiling of 240 frames".
- Counted against the EL's own 1472 frames, I-frames make up **5.8%**; the 87 frames actually decoded ≈ the 85 I-frames (the extra 2 frames are
  occasional CRA successes), i.e. **100% of the I-frames were decoded**.
- The remaining 1387 frames are P/B and need reference frames from the base layer, which a single-stream decoder physically cannot provide.

**Conclusion: 5.9% is the ceiling, not an implementation defect.** This also directly answers the question "why do only a few extra frames
show up".

#### A failed performance optimisation (do not redo)

Motivation: 94% of EL frames are doomed to fail decoding, yet they are still fed to the decoder, wasting CPU.

Approach: in `extractEnhancementNals`, keep only IRAP slices (16–21), parameter sets (32–35)
and SEI (39/40), and drop P/B (0–9).

Result: **the decoder reported `decoded=0`, not a single frame came out**, and the pair count dropped from 8 to 1. The guess is that parameter set ordering
or inter-slice context was disrupted (one PPS per frame, 1556 in total). Reverting restored normal behaviour immediately.

**Do not try this direction again**: the benefit is "saving CPU", not "more frames", and full verification would require parsing the
slice header, at a cost far exceeding the benefit.

#### Two items still unresolved (do not treat them as done)

- **EL coverage contradiction**: offline mkv block statistics give 51% (`111000` cadence), while at runtime
  `decoded/packets` ≈ 97%. Most likely the original block statistics missed BlockGroup,
  but this was not recounted to confirm. The current implementation decides by "whether this packet decoded an EL frame".
- **Picture direction**: the CPU prototype predicted +6% brighter, but one measured segment was −1.2% darker. The residuals are symmetric around zero
  (−13…+17) and the direction differs between segments, which makes sense in principle, but **there is no second independent implementation for cross-validation**.

#### Diagnostic switches (all off by default)

```
LUMIVO_DOVI_P7_DUMP=1   shader draws the EL residual as greyscale (black = no residual for that frame)
LUMIVO_DOVI_TRACE=1     per-frame RPU + compositing binding counts
UI switch               Pro page → Dolby Vision settings → Merge enhancement layer
```

### 3. Next steps (in order; each step must be compiled + run to verify)

#### P3-4 Side-by-side comparison with mpv (gpu-next) on the same clip
    D:\DSH\.dsh-tmp\dovi-test\tools\mpv (v0.41.0 / libplacebo v7.376)
    Suggestion: compare screenshots of the same clip and segment for highlight transitions; on the Lumivo side use p8_30s.mkv + HDR curve on + following on

#### P4 HDR10 metadata consistency
    applyHdrMetadata still clamps with the static hdrCurve (deliberately, to avoid changing display-side metadata every frame);
    P4 must decide: when following DV, should display-side metadata be reported per segment / per title peak instead

### 4. Pitfalls never to step in again (every one of them actually happened)

1. Do not delete code by "finding the closing brace as the end of the block": this once deleted 23 lines of DV parsing code by mistake. Always edit/delete with complete multi-line exact matches, and check git diff afterwards.
2. PowerShell's Out-File -Encoding utf8 writes a BOM: a BOM inserted mid-file becomes an illegal token and the whole QML component fails to load. Write files with Python / WriteAllText(UTF8Encoding(false)).
3. 0 qmllint errors does not mean it will load: the only reliable gate is a startup exit code of 0, with no Unexpected token / no root object / Type unavailable in the log.
4. The hdr_tuning and preset_library tests leave state behind: side files in %TEMP%\pr19-hdr-persistence and %TEMP%\lumivo-preset-library-tests
   are not cleaned up, so the second run fails spuriously. Before running, **move** these two directories away (do not delete them outright; by convention send them to the Recycle Bin or put them elsewhere):
   after moving them, 100% pass; this was confirmed this round for both hdr_tuning and preset_library.
5. `auto& dv=info_.dolbyVision;` appears twice in MediaFileSource.cpp: locating it requires a unique multi-line anchor.
6. **`out.dovi = doviFrameInfo;` used to be written before the extraction**, so each frame carried the previous frame's L1 (the curve lagged one frame and the first frame had no value).
   This round it was moved after the extraction; when changing ordering like this, note that the P5 branch also recomputes the same member (same value, no side effects).
7. Before acceptance, the exe (exe + .p5) must be deployed together with qml/qml.p5.
8. Never push on your own initiative.
9. **Following must never change `peakCapNits`** (it is the anchor of the mid-grey gamma). The first version changed it, and the user spotted at a glance
   that "the whole picture is shifting"; computed with his real preset, the shadows dropped 78%. Now 3 contract tests lock this down:
   the cap is kept unchanged, output for 1~203 nit is completely identical, and a start point the user set lower is not weakened.
10. The roll-off decision happens **after** the mid-grey gamma (order lift → mid → rolloff → cap). The user's mid=175 first compresses
   336 nit content to ~297, so "following" on his preset can only achieve something on the order of -0.6%: this is not it failing to take effect,
   it is dictated by the existing shape of the curve; to verify "only the highlights move", check that shadows/midtones do not budge at all, and do not expect large highlight changes.
11. This machine's system reports the display peak at the 10000 nit level, so the preset's start 450 / cap 1200 get scaled by `resolveHdrTuning`
   to the clamp ceiling (2000 / 4000), and the static curve already idles on 336 nit content: when investigating "following has no effect", first look at
   `(user=…)` in the log, and do not take the raw values stored in the profile as the runtime values.

Noise confirmed unrelated to this work, but which shows up in the logs:
- `[ERROR] [qml] DialogHost.qml:767 / 1219 Unable to assign [undefined] to bool`: present before the changes (already in the 04:59 log)
- `lumivo_settings_transaction_tests` (requires a directory argument) failed entirely on 8 rounds of HDR comparison on this machine (`SETTINGS_RESULT passed=0`);
  retested with `git stash` on a baseline **without** the DV changes, also passed=0 → unrelated to DV, not a regression from this feature

### 5. User preferences

- All output in Chinese
- Conclusions must have evidence (logs/hashes/comparison tables); do not judge from memory
- Deletions always go to the Recycle Bin; temporary artefacts go in D:\DSH\.dsh-tmp\
- Deploy fully before acceptance (exe + qml + shaders) and report the hashes
- Push nothing until acceptance passes



---


## Part 2. Profile 5 verification record (formerly DOVI_P5_VERIFICATION.md)

This file is the evidence behind the profile-5 base-layer conversion: what was
run, against which sample and reference decoder, and what came out. It exists so
the reported comparison can be re-checked without re-deriving the method.

Everything below was produced with `tools/dovi_p5_probe`, which runs the
**shipped** `YuvToLinearRgb.dxil` over a decoded frame with the same root
constants `EnhanceGraph::convertInput` packs, plus its `--scan` / `--history`
modes, which report the RPU-derived conversion parameters without touching the
GPU.

### Reproduce

This repository has no CI configuration, so every number below is a local run.
They are reproducible with the committed tooling, the probe, the comparison
helper and the test target:

```
cmake --build <build> --target lumivo_dovi_p5_probe lumivo_repair_contract_tests
<build>/lumivo_repair_contract_tests.exe                                 # 249 checks, 0 failures

PROBE=<build>/lumivo_dovi_p5_probe.exe
SAMPLE="<the profile-5 file, see below>"
$PROBE --input "$SAMPLE" --time 0   --scan 1500 --sequential            # 1.
$PROBE --input "$SAMPLE" --time 0.5 --later 600  --history              # 2.
$PROBE --input "$SAMPLE" --time 95  --later 1200 --history
$PROBE --input "$SAMPLE" --time 95  --out p5-on.raw                     # 3.
$PROBE --input "$SAMPLE" --time 95  --out p5-off.raw --no-dovi
ffmpeg -ss 95 -i "$SAMPLE" -frames:v 1 \
  -vf "libplacebo=apply_dolbyvision=1:color_trc=smpte2084:format=rgb48" \
  -f rawvideo -pix_fmt rgb48le ref95.raw
python tools/dovi_p5_probe/compare_raw.py pq p5-on.raw  ref95.raw       # conversion
python tools/dovi_p5_probe/compare_raw.py pq p5-off.raw ref95.raw       # control
$PROBE --input "$SAMPLE" --time 95 --out p5-sdr-on.raw  --sdr           # 4.
$PROBE --input "$SAMPLE" --time 95 --out p5-sdr-off.raw --sdr --no-dovi
$PROBE --input "<HDR10-only file>" --time 95 --out hdr10-new.raw        # 5.
$PROBE --input "<HDR10-only file>" --time 95 --out hdr10-old.raw --shader <pre-change shader dir>
python tools/dovi_p5_probe/compare_raw.py f2 hdr10-new.raw hdr10-old.raw
```

`compare_raw.py`'s `pq` mode does the domain conversion the comparison needs: it
takes the probe's linear scRGB output (1.0 = 80 nits), goes back to BT.2020 with
the player's matrix and re-encodes PQ, so both sides live in one domain.

### Tests

| suite | result |
| --- | --- |
| `lumivo_repair_contract_tests` | **249 checks, 0 failures** |
| `lumivo_preset_library_tests` | 236 checks, 0 failures (untouched by this PR) |
| `lumivo_effect_chain_tests` | 204 checks, 0 failures (untouched by this PR) |

The profile-5 checks this PR adds or updates:

```
PASS DV P5 base layer is pinned to the routed HDR10 container so the RPU conversion can run
PASS DV P5 does not report an RPU conversion before its parameters are actually in effect
PASS DV P5 reports the IPT-PQ-C2 conversion once the RPU parameters are in effect
PASS DV P5 conversion uses the RPU matrices and the per-frame reshaping curve
PASS DV P5 refuses an RPU whose colour block is empty
PASS DV P5 refuses a reshaping method it cannot reproduce instead of converting with the identity
PASS DV P5 flat mappings convert to the identity regardless of playback history
```

The first of those replaces the assertion that expected profile 5 to stay
`Unsupported`, which the new route made false.



### Sample

| | |
| --- | --- |
| File | `Wednesday S02E01 2022 2160p NF WEB-DL DDP5 1 Atmos DV H 265-HHWEB.mkv` (7.66 GiB) |
| Video | HEVC Main10, 3840x2160, yuv420p10le, full range, 23.976 fps |
| Dolby Vision | profile 5, level 6, `bl=1 el=0 rpuDeclared=1 compatibility=0` (no HDR10/SDR base layer) |
| Colour tags | matrix/transfer/primaries carry no usable VUI colour; the file is routed to the PQ/BT.2020 container and the colour comes from the RPU |

Second sample used for the non-P5 regression: `Spider-Man No Way Home.2021.2160p.BluRay.Remux.HEVC.HDR10…mkv`
(HEVC Main10 HDR10, **no** Dolby Vision metadata at all).

### Reference decoder

```
ffmpeg version n9.0.1-11-ge47273f4d9-20260831 (deps/ffmpeg/ffmpeg-n9.0.1-11-ge47273f4d9-win64-lgpl-shared-9.0)
libplacebo filter present; the reference command is
  ffmpeg -ss <t> -i <file> -frames:v 1 \
    -vf "libplacebo=apply_dolbyvision=1:color_trc=smpte2084:format=rgb48" \
    -f rawvideo -pix_fmt rgb48le ref.raw
```

`--no-dovi` on the probe is the control: it clears the enable flag in the
constant block, so the shader takes the ordinary BT.2020 YCbCr path, the
"play it as HDR10" behaviour that renders profile 5 green.

### 1. Every frame carries usable parameters

```
lumivo_dovi_p5_probe --input <file> --time 0 --scan 1500 --sequential
```

```
scan summary frames=1500 usable=1500 noSideData=0 missingColour=0 unsupported=0 placeholder=119
```

* 1500 consecutive frames (about 62 s), **no frame without parameters, none
  unusable**, so the new refusal path never fires on this stream.
* 119 frames carry a *flat* (placeholder) reshaping: 0.0–1.0 s (the fade-in),
  9.3–12.3 s, 43.3–44.0 s and 48.3–48.4 s (genuinely black stretches). Those are
  converted with the identity for the affected components rather than with a
  mapping that would blank the frame.

### 2. The conversion does not depend on playback history

`--history` reaches the same frame three ways, a fresh seek, sequential
decoding from the start, and a backward seek after playing a later part, and
compares every matrix and curve value:

```
lumivo_dovi_p5_probe --input <file> --time 0.5  --later 600  --history
lumivo_dovi_p5_probe --input <file> --time 95   --later 1200 --history
```

```
# a flat frame
fresh-seek  pts=0.500 side=1 usable=1 active=1 placeholder=1 curve0=[0.000000,0.000000,1.000000] curve1=[0.000000,0.000000,1.000000] curve2=[0.000000,0.000000,1.000000]
sequential  pts=0.500 side=1 usable=1 active=1 placeholder=1 curve0=[0.000000,0.000000,1.000000] curve1=[0.000000,0.000000,1.000000] curve2=[0.000000,0.000000,1.000000]
seek-back   pts=0.500 side=1 usable=1 active=1 placeholder=1 curve0=[0.000000,0.000000,1.000000] curve1=[0.000000,0.000000,1.000000] curve2=[0.000000,0.000000,1.000000]
history independent=1 target=0.500 later=600.000

# a shaped frame
fresh-seek  pts=95.012 curve0=[0.015062,0.088975,0.534110] curve1=[-0.137397,-0.000000,1.291761] curve2=[-0.092896,-0.000000,1.293561]
sequential  pts=95.012 curve0=[0.015062,0.088975,0.534110] curve1=[-0.137397,-0.000000,1.291761] curve2=[-0.092896,-0.000000,1.293561]
seek-back   pts=95.012 curve0=[0.015062,0.088975,0.534110] curve1=[-0.137397,-0.000000,1.291761] curve2=[-0.092896,-0.000000,1.293561]
history independent=1 target=95.000 later=1200.000
```

The playback state is now cleared per frame (and on `open`/`seek`), so a
backward seek into the opening produces exactly what a fresh open produces.
`RepairContractTests` asserts the same property at the builder level
(`DV P5 flat mappings convert to the identity regardless of playback history`).

### 3. HDR10 output vs the reference decode

```
lumivo_dovi_p5_probe --input <file> --time 95 --out p5-95-on.raw
lumivo_dovi_p5_probe --input <file> --time 95 --out p5-95-off.raw --no-dovi
ffmpeg -ss 95 -i <file> -frames:v 1 -vf "libplacebo=apply_dolbyvision=1:color_trc=smpte2084:format=rgb48" \
       -f rawvideo -pix_fmt rgb48le ref95.raw
```

The probe writes RGBA16F linear BT.709 scRGB (1.0 = 80 nits); the comparison
multiplies by 80, goes to BT.2020 with the player's own inverse matrix and
re-encodes PQ, then compares against the reference's 16-bit PQ values:

| run | mean abs | p50 | p95 | bright-area PQ RGB (probe / reference) |
| --- | --- | --- | --- | --- |
| conversion **on** | **0.00354** | 0.00255 | 0.01501 | 0.5210/0.5322/0.5308 vs 0.5210/0.5324/0.5311 |
| control (`--no-dovi`) | 0.05410 | 0.03779 | 0.15231 | 0.7482/0.8377/0.7822 vs 0.5210/0.5324/0.5311 |

The control is 15x worse and its bright area is the washed-out green picture,
so the comparison is measuring the conversion and not noise. The residual 0.0035
is the difference between libplacebo's exact piecewise reshaping polynomials and
the three-term `{1, sqrt(x), x}` projection the shader can afford (the exact
curves score 0.0007 on the same metric, applying no reshaping at all scores
0.041, and skipping the matrices entirely, the control above, 0.054).

### 4. SDR output route

The same conversion feeds the pre-existing BT.2390 SDR tone map when the display
is SDR (`--sdr` clears the scRGB bit):

| run | mean | max | clipped at 1.0 | near black |
| --- | --- | --- | --- | --- |
| conversion on | 0.0209 | 0.9893 | **0.000 %** | 26.6 % |
| control | 0.0630 | 1.0000 | 0.81 % | 40.8 % |

Mean absolute difference between the two: 0.0339. So the conversion is applied on
that route as well, and the tone-mapped output stays inside range where the
control clips. (This is a range/consistency check; the colour accuracy claim
above is the PQ-domain reference comparison, which is where the two decoders can
be compared in the same domain.)

### 5. Non-P5 regression

An HDR10-only file (no Dolby Vision metadata, so the profile-5 block stays
disabled) decoded at t=95 with the shipped shader and with the shader from
before this change:

```
lumivo_dovi_p5_probe --input <HDR10 file> --time 95 --out hdr10-new.raw
lumivo_dovi_p5_probe --input <HDR10 file> --time 95 --out hdr10-old.raw --shader <pre-change shader dir>
```

```
samples=33177600 meanAbs=2.151e-09 max=4.883e-04 frac_equal=0.999972 frac_le_1step=1.000000
```

99.9972 % of samples are bit-identical and every sample is within one FP16 step
(max 4.9e-04, mean 2.2e-09): the added constant block and branch do not disturb
any path that is not profile 5.

### 6. Hardware versus software decoding

`lumivo_dovi_p5_probe` decodes in software on purpose: the comparison needs the
frame in system memory next to an independent reference decode. The hardware
(D3D11VA) path was verified in the player itself, on the same file, with the
same shader:

```
[source-dovi] profile=5 level=6 compatibility=0 bl=true el=false rpuDeclared=true route=2 nativeOutput=0 rpuApplied=0
[source-dovi] profile 5 base layer converted as IPT-PQ-C2: RPU reshaping (per-frame, projected on {1,sqrt(x),x}) -> …
[source-dovi] profile 5 constants ycc_to_rgb=[1.000000,0.097534,0.205200|1.000000,-0.113892,0.133179|1.000000,0.032593,-0.676880] lms_to_rgb=[3.238759,-2.325560,0.086741|…]
[source-dovi] profile 5 RPU carries a flat (placeholder) reshaping on this frame; the affected components use the identity
[resolution]  source=3840x2160 base=3840x2160 nr=1920x1080 flow=1920x1080 fg=3840x2160 output=3840x2160
```

The matrices the player packed on the hardware path are the same values the
probe reports for the same frame, playback ran for the full 20 s window with no
refusal message, and frames were presented throughout.

### What this record does not establish

* The exact-piecewise-polynomial accuracy (0.0007) is not what ships: the shader
  uses the three-term projection described above.
* Non-polynomial (MMR) reshaping is not implemented; such a frame is now refused
  instead of being converted with the identity.
* The probe has no hardware-decode mode, and the libplacebo comparison is a
  software-decode comparison.



---


## Part 3. P7 dual-layer compositing algorithm (formerly DOLBY_BL_EL_COMPOSITING.md)

Source: **ETSI GS CCM 001 V1.1.1 (2017-02)** section 5.4 (public specification, local copy
`D:\DSH\.dsh-tmp\dovi-follow\etsi\gs_ccm001.pdf`, extracted text `etsi\alg.txt`).
FFmpeg's `AVDOVIRpuDataHeader` / `AVDOVIDataMapping` already parse the RPU into these parameters
(`coef_data_type` comment: "lavc always converts to fixed").

### 0. Inputs

- BL: base layer image, three components `S0` (luma) / `S1`,`S2` (chroma), `BL_bit_depth` bits
- EL: enhancement layer image, also three components, `EL_bit_depth` bits; EL resolution is usually half of BL both horizontally and vertically
- RPU parameters (per frame): `curves[3]` (piece-wise), `nlq[3]`, `coef_log2_denom`,
  `bl_video_full_range_flag`, `disable_residual_flag`, `ext_mapping_idc_0_4`

### 1. BL inverse mapping (5.4.2)

#### 1.1 Pivot index (5.4.2.2)

For each sample `s`, find the `i` such that `pivot_value[cmp][i] <= s < pivot_value[cmp][i+1]`,
i.e. `pivot_idx`. When `s` is out of range, clip it to the first/last pivot.

#### 1.2 Polynomial (luma, cmp=0) (5.4.2.3.2)

```
if (s <  pivot_value[cmp][0])                        s =  pivot_value[cmp][0];
if (s >  pivot_value[cmp][num_pivots_minus2[cmp]+1]) s =  pivot_value[cmp][num_pivots_minus2[cmp]+1];

ss = 1; shift = 20;                 // 2*(maximum BL_bit_depth)
vv = 0;
for (i = 0; i <= poly_order_minus1 + 1; i++) {
    vv += poly_coef[i] * (ss << shift);
    ss *= s;
    shift -= BL_bit_depth;
}
vv = (vv < 0) ? 0 : vv;
v  = vv >> (4 + coefficient_log2_denom);
v  = (v > 0xffff) ? 0xffff : v;
```

#### 1.3 MMR (chroma, cmp=1,2) (5.4.2.3.3)

Requires **first downsampling BL luma to chroma resolution** (edges handled by pixel replication). Feature vector `tt[]`
(20-bit fixed point, order 1~3):

```
tt[0] = 1<<20;
// order>=1
tt[1]=s0<<(20-BL_bit_depth); tt[2]=s1<<...; tt[3]=s2<<...;
tt[4]=(s0*s1)<<(20-2*BL_bit_depth); tt[5]=(s0*s2)<<...; tt[6]=(s1*s2)<<...;
tt[7]=(tt[4]*tt[3])>>20;
// order>=2
tt[8]=(s0*s0)<<(20-2*BL_bit_depth); tt[9]=(s1*s1)<<...; tt[10]=(s2*s2)<<...;
tt[11]=(tt[4]*tt[4])>>20; tt[12]=(tt[5]*tt[5])>>20; tt[13]=(tt[6]*tt[6])>>20;
tt[14]=(tt[7]*tt[7])>>20;
// order>=3
tt[15]=(tt[1]*tt[8])>>20; ... tt[21]=(tt[7]*tt[14])>>20;

rr = mmr_constant*tt[0];  cnt=1;
for (i=1; i<=MMR_order; i++)
    for (j=0; j<7; j++) { rr += mmr_coeff[i][j]*tt[cnt]; cnt++; }
rr = rr < 0 ? 0 : rr;
v  = rr >> (4 + coefficient_log2_denom);
v  = v > 0xffff ? 0xffff : v;
```

### 2. EL inverse quantization NLQ_LINEAR_DZ (5.4.3.2)

The output `r` is **17-bit signed**:

```
T = fp_linear_deadzone_threshold[cmp];
S = fp_linear_deadzone_slope[cmp];
R = fp_hdr_in_max[cmp];

rr = e - nlq_offset[cmp];
if (rr == 0) { r = 0; }
else {
    sign = rr < 0 ? -1 : 1;
    rr <<= 1;  rr -= sign;  rr <<= (10 - EL_bit_depth);
    dq = rr * S;
    TT = (T << (10 - EL_bit_depth + 1)) * sign;
    dq += TT;
    RR = R << (10 - EL_bit_depth + 1);
    if (dq >  RR) dq =  RR;
    if (dq < -RR) dq = -RR;
    r = dq >> (coefficient_log2_denom - 5 - EL_bit_depth);
}
```

### 3. HDR signal reconstruction (5.4.3.3)

`out_bit_depth`: if the BL transfer characteristic is BT.1886 → 14; otherwise (ST 2084) → `hdr_bit_depth`
(typically 12). **Our P7 sources have a PQ BL, so they take the 12-bit branch.**

```
MAXOUT = (1 << out_bit_depth) - 1;
h = v;
if (!disable_residual_flag) h += r;
h += (1 << (15 - out_bit_depth));
h >>= (16 - out_bit_depth);
h = h < 0 ? 0 : h;
h = h > MAXOUT ? MAXOUT : h;
```

### 4. Conversion to ST 2084 (5.5)

**Skipped entirely when the BL is already ST 2084** (spec wording: "this conversion process shall be
omitted"). Our P7/HDR10 sources fall exactly into this case, which saves the RGB round trip and the BT.1886 inverse
EOTF, making it the cheapest part of the whole chain.

### 5. Implications for our implementation

- Every per-frame parameter can be taken from FFmpeg's `AVDOVIMetadata`:
  `rpu_data_header` (bit depth / coef_log2_denom / disable_residual_flag / ext_mapping_idc)
  + `vdr_dm_data.mapping` (curves[3] / nlq[3])
- Both the polynomial and MMR are 20-bit fixed point, **suitable for porting directly into a compute shader** (int64 must be reduced to 32 bits or
  emulated with two 32-bit values; the 20-bit fixed-point multiplications in `tt[]` must guard against overflow)
- Luma uses the polynomial, chroma uses MMR and needs downsampled luma, which means the compositing pass is not per-pixel independent:
  chroma needs a 2×2 luma neighbourhood
- EL is 1080p and BL is 4K: the EL needs 2× upsampling, and Dolby's EL is a "half-resolution residual"

### 6. Details not yet obtained (to fill in next)

- The exact derivation of `pivot_value[]` (pivot coding bit width and alignment); mentioned at the start of page 17 but the extraction was incomplete
- The relationship between `fp_hdr_in_max` and the EL (in the syntax definitions of 5.3.4)
- Whether the non-zero branch of `ext_mapping_idc` (extended mapping) appears in our samples

(Update 2026-10-17: in this sample `pivot_value` is simply the raw RPU `pivots[]` values; see the measurements in the next section.)

### 7. Measured parameters and prototype results for this sample (2026-10-17)

Sample: `D:\share\Dolby Vision\[Dolby] ... Full Enhancement Layer Test` (1471 AUs).

**Parameters** (first 12 frames exported via `LUMIVO_DOVI_MAPPING_DUMP=<path>`, different on every frame):

```
coefLog2Denom=23  blBitDepth=10  elBitDepth=10  vdrBitDepth=12
disableResidual=0  extMappingIdc=0  blFullRange=0  nlqMethod=0 (LINEAR_DZ)
curve[0] luma  : 9 pivots [0,128,256,...,1023], all 8 pieces polyOrder=1, polyCoef=[0, 8388608, 0]
                 → slope 1.0, inverse mapping is identity (true for 12/12 frames)
curve[1] Cb    : 2 pivots, single-piece MMR order 3, mmrCoef=[0,6391320,0,0,0,0,0 | 3195660,0,...]
curve[2] Cr    : same as above, main coefficient lands in the tt[2] position
nlq[0..2]      : offset=512, inMax=1048576, slope=2048, threshold=0
```

**Key conclusion**: the P7 BL is just standard HDR10 and **the luma inverse mapping is identity**, so compositing can be simplified to
`h12 = (s_bl << 6 + r_el + 8) >> 4`, with the EL's entire contribution coming from the post-NLQ term.

**Prototype validation** (Python, luma-only; script kept at `D:\DSH\.dsh-tmp\dovi-follow\compose_luma.py`):

| | Value |
|---|---|
| EL luma non-zero ratio (frame 3) | 74.7% (504..589, zero point is 512) |
| BL-only mean | 267.32 (12bit) |
| Composited mean | 283.60 (**+6.0%**) |
| Difference | max +77 / min −7, 74.5% of pixels changed |
| Difference distribution | Smooth areas brightened overall + high-frequency fill-in in detailed areas + top/bottom black bars completely unchanged |

**An issue the product implementation must handle**: the first two EL AUs decode to **all 512** (zero residual); real residuals only start
from frame 3. This matches dovi_tool's EL stream error count exactly, indicating it is a reference-structure issue in the EL stream itself
(not an extraction error). So the implementation needs "fall back to zero residual when an EL frame is unavailable" rather than discarding the whole frame.

**Not done yet**: chroma MMR compositing, bilinear 2× EL upsampling (the prototype used nearest neighbour, which causes blocking),
correctness comparison against the Control clip.

### 8. Measured: EL coverage and decoding strategy (2026-10-17)

Whole-clip statistics for the Dolby FEL test clip (`D:\DSH\.dsh-tmp\dovi-follow\stats_el.py`):

```
blocks=2878  (= number of BL frames, 1 VCL NAL per block)
withEl=1471  (51.1%)
elFirstSlices=1471         every block with EL carries exactly one whole frame
EL slices per block: {0: 1407, 8: 1471}
Rhythm: 111000 111000 …      first 3 frames have EL, next 3 do not
```

**Conclusion: EL is not present on every frame**. Therefore:

1. "First two EL frames all 512" is not a decoding failure; those two frames **simply have no EL**
2. The decoder sees a **discontinuous reference chain**, and its default strategy is to drop all subsequent frames → error-tolerant decoding is required:
   `err_recognition = 0` + `AV_CODEC_FLAG_OUTPUT_CORRUPT`
3. "Empty packets" are the norm (3 consecutive frames without EL is by design); EL decoding must **not** be disabled because of empty packets
4. When compositing: frames without EL are treated as zero residual (equivalent to `r = 0`)

Measured (`LUMIVO_DOVI_EL_DECODE=1`, 12 seconds of playback): the decoder opens with the EL's own SPS
(722 bytes of extradata, 1920x1080), `decoded` keeps growing to 100+, no crashes,
and the default path (without the switch) behaves exactly as before.

Corresponding code: `MediaFileSource::feedEnhancementLayer` (extract type 63 → strip `7E 01` →
send only VCL NALs → error-tolerant software decode), switch `LUMIVO_DOVI_EL_DECODE`.

### 9. Performance and fallback (2026-10-17)

**Performance** (4K FEL clip, 12 seconds, EL software decode with 2 threads):

```
[source-dovi-el] decoded=2   avgCost=5.54ms over 4 packets     ← decoder warm-up
[source-dovi-el] decoded=100 avgCost=0.47ms over 104 packets   ← after stabilising
```

At 24 fps the per-frame budget is 41.7 ms; EL takes only **about 1%** on average, and only half the frames carry EL.
On the GPU side it is just one extra 1080p R16 texture and one row-copy upload per frame. Conclusion: performance is not a problem.

**Fallback** (switch on but source/parameters not applicable):

| Case | Behaviour | Verification |
|---|---|---|
| Profile 8 source (no EL) | Condition `profile==7 && el && switch` does not hold; the second decoder is never opened | Played p8_30s with the switch on: **0 EL log lines**, exit=0 |
| RPU not expressible (non-identity luma curve / extended mapping / non-linear NLQ) | `doviP7ConstantsSupported` returns false, `dv6.w` stays 0, original path is used | Unit test `DV P7 constants refuse a non-identity luma curve` |
| No EL for this frame (EL is sparse, 51%) | No texture uploaded, `dv6.w` stays 0, original path is used | Numerically equivalent to "zero-residual compositing", difference <0.1% |
| EL decoder fails to open / packets rejected | After accumulating failures the whole EL path is disabled; BL is unaffected | Code path |
| Switch off (default) | This path is never entered | Default smoke test exit=0 |

**Conclusion**: performance is negligible and fallback is layered (source level / parameter level / frame level / decoder level); a problem at any layer falls back to
the already-accepted BL+RPU playback, never leaving just a black screen or a wrong picture.

### 10. Picture verification (2026-10-17)

Ran two aligned luminance comparisons (10 consecutive captures each, with the playback position cleared to avoid "resume playback" misalignment):

```
Enhancement layer off: 17.8 18.3 18.7 19.1 19.5 19.8 20.1 20.6 20.9 21.2
Enhancement layer on:  17.6 18.0 18.5 18.8 19.2 19.6 20.0 20.3 20.7 21.0
Per-frame |difference| = 0.23~0.29, overall −1.2%
```

**Conclusion**: the enhancement layer really is changing the picture (with it off, the frames should be identical frame by frame). It skews darker because in this segment
the EL residual is biased negative; the residual itself is symmetric around zero (measured −13…+17), and different segments go in different directions.

#### Three pitfalls hit during verification (all disguised as "the feature has no effect")

1. **`dv6.w` was written to `params[24]` (dv6.x)**, so the shader always read 0 → compositing never ran;
   and the unit test asserted the same wrong slot, so the test stayed green the whole time.
2. **The shader was never deployed**: only the exe was copied, the `.dxil` was still the old one (20596 vs 21808 bytes).
3. **Playback position memory**: across two runs the second one resumed from the previous position, so the pictures were not in sync at all and the comparison was meaningless.

#### A judgement still unresolved

Offline statistics over mkv blocks gave 51% EL coverage (`111000` rhythm), but at runtime
`decoded=1200 / 1238 packets` ≈ 97%, and nearly every sampled frame had EL. The two contradict each other,
which means the original block statistics were measured wrongly (most likely BlockGroups were missed). **The current implementation decides by
"whether this packet decoded an EL frame"**, which behaves correctly in residual diagnostics, but the coverage figure still needs to be recounted.

#### Diagnostic switches (all off by default)

- `LUMIVO_DOVI_P7_DUMP=1`: the shader draws the EL residual directly as greyscale (black = no residual for this frame),
  used together with the `p7Dump` branch in `shaders/YuvToLinearRgb.hlsl`
- `LUMIVO_DOVI_TRACE=1`: per-frame RPU and compositing binding counts
- UI switch: Pro page → Dolby Vision settings → Merge enhancement layer (off by default)



---


### 11. End-to-end retest: P7 compositing after the 2.1.2 merge (2026-11-02)

After merging onto the 2.1.2 baseline (split-style bridging), P7 compositing was turned on (`doviP7Compose=true`) and the
four P7 samples were rerun, confirming the reconstruction chain still holds on the actual playback path, not just in unit-test parity checks.

| Sample | Config record | EL extraction | L5 | RPU mapping |
|---|---|---|---|---|
| `FEL RPU_EL test.mkv` | 748 B | `dovi_split mode=el` | top=275 bottom=276 | `Y=identity Cb=mmr(1,3) Cr=mmr(1,3) → supported` |
| `FEL TEST ST DL P7 CMV4.0 4000nits V4.mkv` | 23 B | `dovi_split mode=el` | top=0 bottom=0 | Same as above |
| `[Dolby] … Full Enhancement Layer Test {4K DoVi}` | 795 B | `dovi_split mode=el` | top=275 bottom=276 | Same as above |
| `Despicable Me … Dolby Vision …` (MEL) | 722 B | **Container has no hvcE, uses built-in NAL walk** | top=42 bottom=42 | Same as above |

Both EL extraction paths were covered: for the first three containers `dovi_split` delivers the enhancement layer directly, while the fourth only has
NALs embedded in the base layer and goes through the fallback walk in `MediaFileSource`. All four are
`el=true route=2`, and the EL decoder opens normally at 1920x1080 (`avgCost` 3.3–7.1 ms/packet).

The third sample also logged the reconstruction parameters packed for the shader; this line is the evidence that P7 reconstruction actually took effect:

```
[source-dovi-el] reconstruction parameters packed nlqOffset=512 slope=2048
                 coefDenom=23 modes=0/1/1 mmrOrders=0/3/3
```

**Control samples** (same round, behaviour with P7 compositing off):
- P8 (`Spider-Man … DV.HDR`): `profile=8 compatibility=1 bl=true el=false`, base layer pinned to PQ, no compositing, as expected
- P10 (`Dolby Vision P10_AV1_1080p`): `profile=10 level=4`, RPU is read but by design not applied (compatibility playback);
  this sample's AV1 10bit fails on D3D12VA and falls back to libdav1d software decoding,
  which is a driver/FFmpeg AV1 10bit hardware-decode support issue unrelated to this chain

With compositing on, the GPU carries an extra 1920x1080 EL decode and one full-screen reconstruction, so the cost on 4K FEL clips is noticeably higher than
playing the base layer only, which is also why it stays off by default as a separate preference.



## Part 4. Code location index

| Feature | File |
|---|---|
| P5 conversion | `include/lumivo/pipeline/DolbyVisionP5.h` |
| P7 enhancement layer | `include/lumivo/pipeline/DolbyVisionP7.h` |
| BL+EL compositing | `include/lumivo/engine/DoviBlElCompose.h` |
| Curve adaptation (L1 following) | `include/lumivo/engine/DoviCurveAdapter.h` |
| Source-side routing | `include/lumivo/source/DolbyVision.h` |
| Colour conversion shader | `shaders/YuvToLinearRgb.hlsl` |
| Verification tool | `tools/dovi_p5_probe/` |

**Current routing behaviour** (`src/source/MediaFileSource.cpp`):

```
[source-dovi] profile=8 level=7 compatibility=4 bl=true el=false rpuDeclared=true route=4 nativeOutput=0 rpuApplied=0
```

- `route=4` = HLG base layer (when P8 + compatibility=4)
- `nativeOutput=0` / `rpuApplied=0` = no native DV output, RPU not applied
- This is the author's existing design: P8 plays as HLG HDR

---

---

## Part 5. HDR10+ dynamic metadata (2026-10-29)

Of the three dynamic metadata routes (Dolby Vision / HDR10+ / HDR Vivid), HDR10+ is **the only one with a public standard and an open-source reference implementation**: it is **SMPTE ST 2094-40**, called `st2094-40` in libplacebo.

### What was done

#### Reading

The source layer reads each frame's `AV_FRAME_DATA_DYNAMIC_HDR_PLUS` and takes the first processing window:

```cpp
const auto& win = plus.params[0];
peakLinear = max(maxscl[0], maxscl[1], maxscl[2]);   // linear, 0..1
avgLinear  = average_maxrgb;                          // linear, 0..1
```

Both fields are **linear luminance, normalised to 10000 nits** (stated in the FFmpeg header), so:

```cpp
maxPq = nitsToPq(peakLinear * 10000.0);
avgPq = nitsToPq(avgLinear  * 10000.0);
```

The PQ conversion lives in `pipeline/PqTransfer.h`, in the same place as `pqToNits`: the source layer uses the forward direction and the curve adapter uses the inverse, and two separate copies would drift apart sooner or later.

#### Transport

The result is packed into `DoviFrameInfo` (`valid / profile / minPq / maxPq / avgPq`), with **`profile` set to the sentinel value `kHdr10PlusProfile = 100`** to mark the origin. Dolby profiles only go up to 10, so there is no conflict.

This avoids passing an extra struct through the whole chain: the follow logic only needs "one peak + one average", which has exactly the same shape as Dolby L1.

**Mutual exclusion guarantee**: `if (!out.dovi.valid)`: when a Dolby RPU is present it is never overwritten.

#### Applying

Reuses `engine::doviCurveFromLevel1`: it moves the roll-off start point of the HDR curve, while the other parameters (shadow lift, mid-grey, roll-off strength) keep the user's settings.

It still only takes effect when both switches are on:

```
HDR luminance curve (hdrCurve) + follow dynamic metadata (doviFollow)
```

The log now marks the source:

```
dovi-follow n=200 follow=1 applied=1 source=HDR10+ peakNits=980.5 highlightStartNits=833
dovi-follow n=200 follow=1 applied=1 source=DV7     peakNits=442.8 highlightStartNits=376
```

### Three bugs (all only visible with `applied=1`)

All three only surfaced after "the switch is on and it actually takes effect"; when only the data flow was being verified, none of them were visible. **Lesson: to verify a follow feature, you must make it actually act on the picture**.

#### (1) Arithmetic bug in the moving average

The peak was originally smoothed with a 12-frame moving window, and on overflow it did:

```cpp
peakSum_ *= 0.5;  peakSumCount_ /= 2;   // 25/2 = 12, the 0.5 is lost
```

**With an odd count the ratio gets inflated**, and every overflow inflates it a bit more, never coming back down. Measured:

```
maxPq=1.0000  smoothedMaxPq=1.1111  →  peakNits=52469
```

The average was **larger than the maximum of all its inputs**. After switching to an EMA (exponential smoothing) there is no accumulated error.

The same bug existed in the average-luminance window (`avgSum_`), it just did not show because the values were small.

#### (2) Following impossible metadata

The test clip contains frames with `maxscl = 1.0` (**10000 nits**). No film master is 10000 nits. The code followed it anyway → the knee jumped to the ceiling, then dropped back on the next frame → that is the flicker.

Such frames are now **simply ignored**, keeping the last plausible value.

#### (3) `AVRational` division by zero

`maxscl` / `average_maxrgb` are `AVRational`, and `av_q2d` computes `num/den` directly. **These streams contain `{num, 0}`**, so the division by zero yields `+inf`, which `nitsToPq` clamps to 1.0 PQ (=10000 nits).

The symptom: a fake "10000 nits frame" every 10 seconds.

Fix: replace `av_q2d` with a `ratio()` that checks `den != 0`.

### Verification

#### ff.de's 1-minute HDR10+ system test

Source: [ff.de/hdr10plus-metadata-test](https://ff.de/hdr10plus-metadata-test/) (FF Pictures / Florian Friedrich, free download).

**Design**: the same footage loops, **switching to a different set of extreme metadata every 10 seconds**. In their words:

> Identical signal levels, looped sequence. Picture changes indicated by metadata only. No picture change if metadata is not processed.

**Pass criteria**:

| Player | Behaviour |
|---|---|
| No HDR10+ support | Every segment looks **exactly the same** |
| HDR10+ support | **The picture changes visibly every 10 seconds**, with clipping and darkening in the sky |

**Measured data** (local `hdr10+test_lake_2021_02_01.mp4`, 3840×2160 60fps):

| Time | Metadata peak | Curve `start` | Corresponding design |
|---|---|---|---|
| 0-10 s | 395.6 nits | 336 | ideal |
| 10-20 s | 980.5 nits | 833 | contrast boost |
| 20-30 s | 175.5 nits | 149 | brightness reduction |
| 30-40 s | 175.5 nits | 149 | (before fix (3) this was a fake 10000 nits) |
| 40-50 s | 977.9 nits | 785 | contrast boost |

**The metadata switches once every 10 seconds**, with no more jumps within a segment: exactly the expected behaviour after fixes (1)(2)(3).

#### Google's VP9 decoder test stream

`HDR10+_Sample_Video.webm` (6.4 MB): it decodes and the metadata can be read (`peak=1000 nits`), but **the metadata does not match the picture**: it says R/G are 1000 nits each and B only 2 nits, yet the picture is a cyan sky. That stream is meant for testing SEI parsing, not the visual effect.

Confirmed along the way: **Lumivo can play HDR10+ in VP9** (`codec=vp9 pixelfmt=yuv420p10le transfer=5`).

#### Limits (important)

**Only tested with test clips, no real HDR10+ film.**

The test clip's metadata is **deliberately extreme** (that is exactly how it tests players). Real films have **scene-by-scene smooth** metadata, and the behaviour may be completely different: it may be steadier, or it may follow more slowly because scenes are longer.

To truly verify "whether it follows correctly", a real HDR10+ source is needed (an Amazon Prime series, or a UHD disc carrying both HDR10+ and DV).

### Not done

| Item | Reason |
|---|---|
| Multiple processing windows | Only `params[0]` is read; all sources at hand have 1 window (same as Vivid) |
| Full HDR10+ tone mapping | Only peak/average drive the curve; the full ST 2094-40 EETF is not implemented |
| Frame-by-frame comparison with libplacebo | No mpv output of the same source to compare against |

### Related conclusions elsewhere

- Dolby L2/L8 trim, full DV DM: Part 1 of this doc
- HDR Vivid: Part 6 of this doc (no reference implementation, sources often carry no parameters)

---


## Part 6. HDR Vivid and Profile 8.4 (2026-10-28)

> This part is named after HDR Vivid but actually covers four things done on the same day; look here for P8.4 or format labels too:
>
> 1. HDR Vivid dynamic metadata detection
> 2. Unified format label + playback-start badge
> 3. Profile 8.4 (HLG base) detection and colour routing
> 4. Why "graphic subtitle HDR colour separation" does not apply to Lumivo

### Why

One of mpv-Yaozhi's selling points is "HDR Vivid metadata detection". Lumivo previously **treated such sources as plain HDR10**,
so neither the picture nor the logs showed any difference. This round only does detection, not Vivid's dynamic tone mapping.

### FFmpeg already parses it

FFmpeg n9.0.1 has built-in CUVA 005.1:2021 support, so there is no need to parse the SEI ourselves:

- `libavutil/hdr_dynamic_vivid_metadata.h`: `AVDynamicHDRVivid`, `AVHDRVividColorTransformParams`
- `libavutil/frame.h:211`: `AV_FRAME_DATA_DYNAMIC_HDR_VIVID`

The HEVC parser attaches each SEI to the corresponding frame's side data, so fetching it is a single `av_frame_get_side_data`.

### Implementation

| File | Change |
|---|---|
| `include/lumivo/source/IFrameSource.h` | Added `HdrVividInfo` (present / startCode / numWindows / framesWithMetadata), attached to `SourceInfo` |
| `src/source/MediaFileSource.cpp` | Detects the side data in `readBase()`: prints the full parameters on the first frame, then window luminance every 600 frames |
| `src/engine/EngineController.cpp` | The input side of `snapshot_.colorStatus` writes `HDR Vivid` instead of `HDR` for Vivid, which the playback bar and info dialog benefit from directly |

Key point: **the luminance fields are `AVRational` and the denominator can be 0**; this must be checked before reading the value, otherwise you get inf/nan.

### Measured (2160p60 HDR Vivid WEB-DL, 3850×1608, 2.7 GB)

```
[source-hdr] HDR Vivid dynamic metadata observed startCode=1 windows=1
             minMaxRgb=0.0330 averageMaxRgb=0.0354 maxMaxRgb=0.0381
             toneMapping=0 toneMapParams=0 saturation=0 satParams=0
[source-hdr] HDR Vivid frames=600  window0 minMaxRgb=0.0283 averageMaxRgb=0.2703 maxMaxRgb=0.6212
[source-hdr] HDR Vivid frames=1200 window0 minMaxRgb=0.0357 averageMaxRgb=0.5368 maxMaxRgb=0.7258
[source-hdr] HDR Vivid frames=1800 window0 minMaxRgb=0.0274 averageMaxRgb=0.5006 maxMaxRgb=0.6867
[source-hdr] HDR Vivid frames=2400 window0 minMaxRgb=0.0388 averageMaxRgb=0.4730 maxMaxRgb=0.6261
```

`averageMaxRgb` jumps between 0.27 / 0.54 / 0.50 / 0.47 with the picture: **this is the evidence that it is "dynamic"**;
a static flag would not change like this. The first-frame value is small because the opening is a black frame.

UI: the playback bar reads `2160p60 · HDR Vivid`; the same code still reads `HDR` on a Profile 7 FEL test clip,
so there is no mislabelling.

### Playback-start format label

On the same day another mpv-Yaozhi feature was added: a unified format name + playback-start badge.

- `PlayerSnapshot::sourceHdrLabel` gives a one-phrase format name: `Dolby Vision P5/P7/P8`,
  `HDR Vivid`, `HDR10+`, `HDR10`, `HLG`, `SDR`. Both the playback bar and the info dialog read it,
  so the old generic `HDR` now says exactly which kind it is.
- The playback-start badge is drawn in the safe area at the top-left of the picture. **The video is a native child window, and QML overlays cannot cover it**,
  so it uses the same construction as danmaku/subtitles: a `WS_EX_LAYERED | WS_EX_TRANSPARENT` child window +
  `UpdateLayeredWindow` (`src/media/FormatBadgeWindow.cpp`). It is drawn once and hidden after 3.2 seconds,
  with no per-frame cost.
- The trigger condition is "Playing **and** the first frame has already been processed". Checking only Playing fires as soon as the source opens,
  when the first frame's dynamic metadata has not yet arrived, so Vivid sources get labelled `SDR`: a pitfall actually hit in testing.

Measured: `[format-badge] shown title=HDR Vivid detail=1608p60 · 3840×1608`,
while the playback bar reads `1608p60 · HDR Vivid`.

### Profile 8.4 (HLG base)

P8.4 = Profile 8 + compatibility id 4, and the base is **HLG encoded** (8.1 is PQ).

`DolbyVisionInfo::route()` already mapped `compatibility==4` to `DolbyBaseLayer::Hlg`;
the problem was that the colour pinning in `open()` only handled the `Hdr10` branch: when the base VUI did not tag a transfer function,
`transfer` stayed Unknown and eventually fell into the SDR path, so the transfer function was wrong twice over.

Fix: pin both the `Hdr10` and `Hlg` routes (matrix/primaries still BT.2020), and state in the log which one it was pinned to.
8.4 sources can no longer be pinned to PQ.

The format label is also more specific now: `Dolby Vision P8.1` / `P8.2` / `P8.4`; both the badge and the playback bar show the specific variant.

**The RPU is still not applied**: compatibility playback never applies DV dynamic metadata anyway, so 8.4 shows its HLG base,
just as 8.1 shows its PQ base.

#### Measured (Bilibili's official "Galaxy" demo clip, 3840×2160 60fps, 109 seconds)

The source comes from Bilibili's Dolby Vision quality tier (quality id 126), and the DV configuration streamed is P8.4:

```
[bili-quality] cid=41859091139 ids=[126 120 116 80 64 32 16]
[source-dovi] profile=8 level=9 compatibility=4 bl=true el=false rpuDeclared=true route=4
[source-dovi] base layer pinned to HLG (profile 8.4 is an HLG base, 8.1 is PQ)
[source-file] opened 3840x2160 dur=109.23s avgFps=60.000 ... transfer=6
[hdr-route] input=HLG ... decode=inverse-OETF+OOTF-gamma1.2 ... output=PQ-BT2020-RGB10
[format-badge] shown title=Dolby Vision P8.4 detail=2160p60 · 3840×2160
```

The key is that the whole chain works, from `compatibility=4` to `route=4` (Hlg) to `input=HLG` +
`decode=inverse-OETF+OOTF-gamma1.2` (HLG-specific decoding, not PQ's ST2084).
The picture is correct: if the base had been pinned to PQ, this backlit forest segment would look visibly washed out.

**Also correcting an earlier assumption**: Bilibili does not "always strip DV". Another video preloaded in the list only had
`ids=[125 …]` (top tier HDR), while opening Galaxy returned `ids=[126 …]`: 126 is the Dolby Vision tier,
and Bilibili's DV transcode is precisely P8.4 (HLG base). So Bilibili is actually the easiest P8.4 test source.

### Explicitly not done

1. **Dynamic tone mapping**: Vivid's `tone_mapping_param_num` / three-spline curves do not take part in mapping; the colour chain
   still uses the static curve. Researched it; the conclusion is very low priority, reasons below.
2. **Processing windows**: `num_windows` is read and logged, but only `params[0]` is read; this source has exactly 1 window.

#### Why there is no ready-made Vivid dynamic mapping to copy

| Project | What it does with Vivid |
|---|---|
| FFmpeg | **Parsing only** (`AVDynamicHDRVividMetadata`), not applied |
| libplacebo / mpv | No Vivid support at all |
| VLC | No Vivid tone mapping |
| CUVA official | Has "encoder-side reference code" (how to **generate** metadata), not in an open-source repository |

**The application layer is a blank.** FFmpeg's `AVHDRVividColorTransformParams` is just a struct definition,
with no algorithm.

#### More importantly: sources do not necessarily carry usable parameters

Measured on this source:

```
windows=1 minMaxRgb=0.0330 averageMaxRgb=0.0354 maxMaxRgb=0.0381
toneMapping=0 toneMapParams=0 saturation=0 satParams=0
```

`toneMapping=0` means `tone_mapping_param_num = 0`: this scene **carries no tone
mapping curve at all**, only luminance statistics.

#### The fundamental difference from Dolby Vision

| | DV RPU | HDR Vivid |
|---|---|---|
| Metadata type | **Instruction**: specifies exactly how to map this frame | **Reference**: gives luminance statistics, the mapping is up to the player |
| What the player must do | Execute per the RPU | Decide for itself whether and how to use it |

So Vivid "dynamic mapping" has no standard answer; each vendor (Hisense/TCL/Huawei) tunes it differently,
which is also why there is no unified open-source implementation.

**The only well-founded approach if we really do it**: use Vivid's luminance statistics (`averageMaxRgb` /
`maxMaxRgb`) to drive the existing HDR curve, replicating DV's L1 follow with just a different data source. The change is small,
does not depend on whether tone mapping parameters exist, but the effect is equally only an approximation.

### Features not tested on real data (code exists, but never run on real data)

These two are easily misread as "verified" during handover, so they are listed separately:

| Feature | Where implemented | What is missing |
|---|---|---|
| **HDR10+ detection** | `MediaFileSource::readBase` (`AV_FRAME_DATA_DYNAMIC_HDR_PLUS`) | Not a single HDR10+ source available |
| **MEL skip** | The `elMelStrikes_` check in `readBase` + `read()` closing the EL | No MEL source (all P7 at hand are FEL, `disable_residual_flag=0`) |

Both exist only as code and logic, with no measured evidence. Verify with a real source before relying on them.

### Related conclusions elsewhere

The P7 multi-segment curve trade-off and the decision on handling the L5 active area are written up in Part 1 of this doc,
in the sections "Multi-segment curve: decided not to do it after measuring" and "L5 active area: found it, but leaving it alone", which contain measured data.

### Not applicable (architectural decision): graphic subtitle HDR colour separation

mpv-Yaozhi maintains a core patch that lets PGS graphic subtitles in UHD HDR/DV sources "enter the HDR
mapping chain along with the video", while giving external/SDR subtitles their own colour and 150–400 nits brightness levels.

**Lumivo does not need this feature, and implementing it would be pointless.** The reason is that the two composite subtitles in different places:

| | mpv-Yaozhi | Lumivo |
|---|---|---|
| Where subtitles are composited | Inside the video render pipeline (`gpu-next`) | **A separate native child window** |
| How they are drawn | Primitives composited into the GPU output | GDI+ draws a 32-bit DIB → `UpdateLayeredWindow` |
| Colour space | Inherits the video's, gets processed along with the transfer function/tone mapping | **Always sRGB**, never enters the video colour chain |

In other words, the "subtitles wrongly tinted by the HDR chain" that the patch fixes **cannot happen** in Lumivo:
`SubtitleView` (`apps/lumivo/ui/SubtitleOverlay.h`) only has
`scale / outline / background / bottomMargin / blockGap / targetLines / fitToLines`,
and `engine::SubtitleStyle` only has the ARGB colours defined by ASS: **there are no parameters related to transfer function,
nits or colour space at all**, because it never takes part in colour processing.

The only observable effect during HDR playback: the brightness of sRGB white subtitles is determined by Windows' "**SDR content brightness**"
(usually 200–300 nits), and they may look brighter or darker than the picture. That is normal behaviour for an SDR overlay.

If it ever really feels glaring, the correct form is a "subtitle brightness/opacity" preference (default 100%, applying one
alpha scale to the DIB in `updateSubtitleOverlay`), which is a comfort adjustment, not a missing feature.
**Do not** merge subtitles into the video HDR chain: it would mean rewriting subtitle compositing, the libass path and bitmap subtitles, three paths in total, high risk
and no benefit whatsoever.

### Follow-ups

- Dual-track P7 (BL/EL split into two tracks): needs a source, fairly rare
- Vivid / HDR10+ dynamic tone mapping: large engineering effort, and mpv-Yaozhi likewise only does detection
