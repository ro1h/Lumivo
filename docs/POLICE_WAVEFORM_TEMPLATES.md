# Police waveform template resources

Police candidate retrieval still uses the existing fingerprint index. The second-pass waveform check can read local DCT templates, so the runtime needs no original AWC audio, Opus decoder or network service. Templates only replace the reference representation; the candidate thresholds, time alignment, two-step confirmation and newly-entered-segment check keep their original logic.

Each library's templates consist of three files:

- `templates.json`: resource ID, audio revision, fingerprint parameters, sample rate, pre-filter version and total entry count.
- `entries.npy`: 64-bit byte offsets and 32-bit lengths, located by the original fingerprint library's `tracks.n`.
- `packets.bin`: independent DCT template packets stored contiguously.

Resource entries use the `templates` field, for example:

```json
{
  "id": "police_dispatch",
  "backend": "police_target",
  "database": "police/dispatch.fingerprints.sqlite",
  "index": "police/dispatch.postings.index.json",
  "templates": "police/dispatch.dct.templates.json",
  "spectral_templates": "police/dispatch.spectral.templates.json",
  "config": "police/dispatch.engine.json",
  "subtitles": {"default": "police/dispatch.subtitles.zh-Hans.sqlite"}
}
```

`templates` and the old `references` field are mutually exclusive. The old original-audio mode is kept for building libraries and standalone checks; once template mode is selected, missing templates do not fall back to original audio. If the revision, index or template data is incomplete, that resource reports an error. The officer library and supplementary radio library use the `officers.` and `supplement.` file name prefixes respectively, each bound to its own fingerprint library revision.

### Secondary spectral check for short announcements

`spectral_templates` can only be used together with local DCT `templates`. The first confirmation still goes through the existing fingerprint retrieval and DCT waveform check; only when an existing candidate is shorter than 2 seconds and the current DCT pass could not perform a targeted check is the binary spectrum verified near the original predicted offset. The secondary check must find enough complete spectral frames in newly entered audio, and it does not change the initial candidate retrieval, the original DCT decision or the existing switching rules. Old manifests that do not include `spectral_templates` keep using DCT only.

The spectral library only contains features for original audio shorter than 2 seconds, using a sparse index keyed by the original `tracks.n`. It is bound to the same resource's audio revision, fingerprint parameters and short-audio numbering. If this field is configured but the file is missing or the revision does not match, resource loading reports an error; it does not go online or read original audio.

When preparing templates, use a development resource manifest that contains the original `references` paths:

```sh
python scripts/gamesub/build_police_templates.py \
  --resources /path/to/source-audio-resources.json \
  --output /path/to/template-banks \
  --workers 2
```

Generate the spectral check library from the same development resource manifest (both scripts live in `scripts/gamesub/` in the Lumivo source):

```sh
python scripts/gamesub/build_police_spectral_templates.py \
  --resources /path/to/source-audio-resources.json \
  --output /path/to/spectral-template-banks \
  --workers 2
```

Fill the generated template paths into the manifest used for packaging, remove `references`, then run `python scripts/stage_gamesub_resources.py --resources /path/to/source-resources.json --output /path/to/GameSub`. In the Lumivo source the script lives in `scripts/gamesub/`; you can also pass `--resources` to `stage_runtime.py` when assembling the runtime. The output places each resource type directly in `GameSub/police`, `GameSub/music`, `GameSub/npc` and `GameSub/radio`, with no date level in the path. `resources.json` keeps the data revision. DCT and spectral data each use three files sharing a prefix such as `dispatch.dct.*` and `dispatch.spectral.*`; fingerprint indexes and subtitle libraries are copied from the original data.

Encoding first applies 11025 Hz, a fourth-order 300–3500 Hz band-pass and the existing transient enhancement. Original audio shorter than 2 seconds uses 176-point DCT blocks, all coefficients and 4-bit quantisation; other original audio uses 352-point blocks, at most two coefficients and 4-bit quantisation. The packet bytes are identical to those from the completed real-recording experiment. The client only inverse-transforms references on demand and marks them as already filtered to avoid filtering them again.

The generator keeps per-shard progress, so the same command can resume interrupted preparation. Each template is decoded and verified before being written; `templates.json` is only written after the final entry count and offset index have been checked. The three final files of a complete resource are for client deployment; `part-*` files are resumable preparation artefacts and are not distributed with the client.

2.2.2 and 2.2.3 share the same template format and data. Each version keeps its existing player, music, NPC, HUD and preference behaviour, and only the local template library reader module, resource fields and waveform reference recognition are synced. Existing EXEs, release ZIPs and player install directories are not updated automatically by the source merge.
