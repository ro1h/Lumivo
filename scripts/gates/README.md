# Phase gate contract

> 2026-09-10: The old Loop/control-hash/Phase queue has been retired by the user; what follows is a historical contract. Builds, the relevant regression tests and `delivery.ps1` where needed are now run directly, not through `loop-gate.ps1`, and are not bound by the old STOP or CONTROL_HASHES rules. A single test run is limited to 300 seconds; runtime identity checks and source-isolation checks remain in force.

> 2026-09-06 revision under user-authorised takeover: current progress, five-minute short tests and acceptance on the user's real capture card are governed by `../docs/ACTIVE_DELIVERY_PLAN.md`. It supersedes the older rules below (strictly serial construction, 30-minute tests, and blocking all delivery when a device is not connected). Historical records are not proof of a current pass.

Every scripts/gates/phaseN.ps1 must:

1. Accept the mandatory parameter param([string]$Root);
2. Use Set-StrictMode -Version Latest and exit non-zero on failure;
3. Not modify source code, the control plane, or STATE/BACKLOG/EVIDENCE/WORKLOG; it may run the program under test and let it write new logs, counters and captures for this run-id under the gitignored logs/captures directories;
4. Fail closed: a missing command, log, capture, counter, hardware capability or parsed field is a failure;
5. Actually run the program/tests for the current phase, not just search old logs for "PASS";
6. Check the Debug/Release and run matrix required by the Playbook;
7. Print every check, the actual value, the threshold, the artifact path and the final exit code;
8. Not access the renodx add-on, not download replacement DLSSNR files from the network, and not upload artifacts;
9. Be repeatable: generate a unique run-id each time and verify the run-id, time, input hash and current executable hash of the evidence, so old leftovers are never mistaken for this run's result;
10. Treat exit 0 as meaning only that this phase's machine-verifiable conditions passed; it does not replace an independent Reviewer.

Additional requirements for Launch V1 Phases 5-7:

- `phase5.ps1` must parse a real SR→NR graph, non-zero NVOF motion, confidence, DAV2/Auto fallback, scene/reset, and 30-minute endurance runs at both 1080p60 and native 4K60. The old Zero-only gate must be rewritten and may not continue to be used;
- `phase6.ps1` must run a real DLSSG + 4K present/audio probe, prove that a generated frame differs from the previous and next frames and from a 50/50 blend, and check A/B, A/B/C, PTS/cadence/latency/queue/VRAM;
- `phase7.ps1` is a joint gate: 4K Player, real 4K60 DirectShow/UVC Capture, Image Export, D3D12 NVENC 4K H.264/HEVC Video Export, and product UI/recovery. Missing evidence for any of these five groups is a failure;
- Unavailable hardware/SDK is an honest gate failure, not a skipped item. Capability unavailable must never be automatically rewritten as product completion.
- The gate must prove that the product library linked by Player/Capture/Export did the real work; reimplementing a similar flow only in `*_probe/main.cpp` or a harness does not pass.
- Every run JSON must be bound to this run's run-id and the exe/input/config/runtime hashes. 4K checks must also record the actual source/working/output extent and resource format; these may not be inferred from file names, window size or a final resize.
- Where the Product Spec requires 30 minutes, the run may not be shortened to 5 minutes. A 5-minute smoke can be run separately during development, but its fields and gate name must say `smoke` explicitly, and it cannot satisfy an endurance check.
- A manifest can only pass the dependency-identity check; it cannot on its own pass the provider-created/evaluated/output-valid/quality checks.
- The Debug layer/GBV/InfoQueue must record stored/retrieved/failure/saturation/error/corruption; incomplete retrieval or descriptor-uninitialized both fail, and messages may not be filtered to manufacture 0 errors.

The base `scripts/loop-gate.ps1` hashes every Git-tracked and non-ignored project
file before and after the phase gate; the phase gate may only let the program under
test write into the ignored `logs/`, `captures/` or build directories. Any change to
source, gates, STATE/records or the control plane makes the outer gate fail.

Suggested skeleton:

~~~powershell
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$Root)
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# Resolve known executables and inputs from $Root.
# Run the actual test/probe and capture its exit code.
# Parse quantitative output and fail if any required field/artifact is absent.

if (-not $allChecksPassed) {
    exit 1
}
exit 0
~~~

Forbidden fake gates:

- Checking only that an exe or log "exists";
- Printing PASS and then unconditionally exiting 0;
- The gate fabricating or back-filling result files itself, or using placeholders instead of the real output of the program under test;
- Reusing arbitrary old logs or captures without checking the run-id and input/exe hashes;
- Substituting the current date, line counts or a successful compile for Create/Evaluate/present evidence;
- Passing on black frames, constant frames or repeated frames because the API returned 0.
- Passing off a window/desktop capture as a physical capture card, or verifying only device enumeration without verifying a sustained frame stream;
- Checking only that the output file exists without using ffprobe or our own decoder to check frame count, dimensions, duration, audio tracks and first/last content;
- Passing when the motion/depth texture exists but is all zeros, constant, stale or in the wrong direction;
- Treating a simple blend, a repeated present or a theoretical 2X counter as DLSSG generated frames.
- Passing off a one-shot 1080p→4K SR harness as the native 4K Player/Capture/Export;
- Running the same 1080p source a second time but naming the JSON fields 4K/endurance;
- `EnhanceGraph` only counting or copying packets while the real GPU work is still done by private harness code;
- Marking the depth/NVENC/NVOF provider complete just because a model/SDK manifest exists;
- Passing off a full-frame GPU→CPU readback/raw pipe as D3D12 NVENC export;
- A capture A/B/C window exceeding the Product Spec limit, or not recording the number of deliberate lookahead frames/milliseconds.
