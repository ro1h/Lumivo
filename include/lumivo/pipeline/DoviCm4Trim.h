#pragma once
// CM v2.9 / v4.0 creative trim operator, plus the retention table r(u) used by CB1 Adaptive HDR Mapping.
//
// The contract (D:\DSH\.dsh-tmp\cb1-algorithms.md, lines 190-285) gives the full formula for r(u):
//
//   x[k] = (10 + (M-10)*u[k]) / M                    u[k] = k/256
//   v[a,k] = trim_at_anchor((x[k]*Ta, x[k]*Ta, x[k]*Ta)).R
//   r[k] = sum_a(wa * clamp(v[a,k] / (Ta*max(x[k],1e-6)), 0.5, 1.15))
//
// But the contract only says "a neutral-axis trim operator with colour/detail controls
// disabled"; it does not give Dolby's exact internal trim_at_anchor() (that part of CB1 is
// private libdvbridge code; the public cb1-dve.c only calls dvbridge_creative_trim_rgb /
// dvbridge_creative_cm4_apply). So the operator below follows Dolby CM's public
// slope/offset/power (lift/gamma/gain) semantics, and every extra assumption is marked "Assumption"
// for review:
//
//   Assumption A1  [2026-11-30: disproved and fixed] 12-bit words do not decode as word/2048, but as
//             given explicitly by CB1 R1.3.0 `CB1/docs/CREATIVE-MAPPING.md`:
//
//               slope  = code/4096 + 0.5
//               offset = code/4096 - 0.5
//               power  = code/4096 + 0.5
//               neutral code = 2048 (for all three fields)
//
//             The old code used word/2048 (2048=1.0), a slope **twice** the spec. It went
//             unnoticed because both formulas give exactly 1.0 at the neutral 2048, so every assertion
//             based on a neutral anchor passed; and the assertions covering non-neutral words had expected values
//             computed from the same wrong formula, so they proved themselves. Measured error: code=1024 33.3% low,
//             code=3072 20.0% high. Same class of mistake as A1 (L3 folding): the formula was copied
//             without checking its domain.
//   Assumption A2  A word of 0 means 'field absent' (libdovi's default encoding). The Dolby spec says missing
//             fields are inferred as neutral; taking it as a literal 0 would decode slope as 0 and black out the frame,
//             so the media path must treat it as 'absent'.
//   Assumption A3  The trim acts on the normalized PQ code domain where the anchor's target peak is 1.0:
//             q  = PQ(nits) / PQ(Ta)
//             q' = pow(max(q*slope + offset, 0), power)
//             out = PQ^-1(q' * PQ(Ta))
//             This form comes from a public Dolby Vision implementation (MPC Video Renderer's
//             DolbyVisionTrims()/ApplyL2Trim(): slope/offset then power in the PQ code domain),
//             and is also the usual reading of Dolby 'Lift / Gamma / Gain'. Dolby has not published
//             the exact formula, so no bit-exact match is claimed here.
//   Assumption A4  target_mid_contrast (CM4/L8) is a piecewise power S-curve in the normalized PQ domain,
//             with the pivot at '18% of the anchor peak' (classic mid grey) mapped through PQ:
//             pivot = PQ(0.18*Ta)/PQ(Ta). Highlights above 18% grey spread out, below it darken;
//             Dolby has not published the pivot, so this is the choice here most in need of review (the other
//             candidate is absolute PQ code 0.5, about 93 nits).
//   Assumption A5  clip_trim treats only positive amounts, as 'compress highlight detail': a monotonic
//             soft knee above 1 - 0.5*clip, flatter towards 1; the white point drops slightly but never exceeds 1.
//   Only the neutral axis is handled (all three channels equal); chroma_weight / saturation_gain do not enter
//   this operator, they are handled by the chroma gate in DoviCm4.h (contract lines 209-210, 252-269).
//
// This file depends only on DoviCm4.h's PQ helpers and anchor struct, so it can be unit tested header-only.

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>

#include "lumivo/pipeline/DoviCm4.h"

namespace lumivo::pipeline {
// Number of points in the retention table (the contract's 257 knots, last index = 256).
inline constexpr int kDoviRetentionEntries = 257;

// Constants the contract does not give, filled in by this implementation.
//
// Pulled out separately so that once real 'CM v4.0 + long L8 block + non-128 vector' material is available,
// A/B tests can be run without changing the operator itself. Defaults are the set pinned by the current unit tests;
// switching to other values requires adding matching tests, or the 'verified' conclusion no longer holds.
struct DoviCm4TrimTuning {
    // Assumption A4: midtone pivot as this fraction of the anchor peak (classic 18% grey). The other candidate is
    // absolute PQ code 0.5 (about 93 nits); to use it, set this to 0 and use the absolute pivot below.
    double midContrastPivotFraction = 0.18;
    // Assumption A4 (alternative): when > 0, use this absolute PQ code as the pivot and ignore the fraction above.
    double midContrastPivotPq = 0.0;
    // Assumption A4: the pivot is clamped to this range inside the curve to avoid degenerate endpoints.
    double pivotMin = 0.05;
    double pivotMax = 0.95;
    // Assumption A5: the clip soft knee starts at 1 - clipKneeScale*clipTrim; 0.5 is a guess.
    double clipKneeScale = 0.5;
    // Defensive bound for Assumption A3: decoded power words are clamped to this range.
    double powerMin = 0.1;
    double powerMax = 4.0;

    bool operator==(const DoviCm4TrimTuning&) const = default;
};

namespace dovi_cm4_trim_detail {

// 12-bit word -> control value.
//
// CB1 R1.3.0 (CB1/docs/CREATIVE-MAPPING.md 'Scalar/reference metadata operations')
// gives the decoding:
//   L2 slope   : code/4096 + 0.5
//   L2 offset  : code/4096 - 0.5
//   L2 power   : code/4096 + 0.5
//   L2 chroma / saturation : code/4096 - 0.5
// All three have a neutral code of 2048.
//
// Split into two small functions because slope/power are '+0.5' type and offset is '-0.5' type:
// the former return 1.0 at the neutral code, the latter 0.0. Do not merge them into one word() and fix it up
// with a minus 1; that is exactly the mistake made before 2026-11-30.
inline double decodeGain(uint16_t code) { return double(code) / 4096.0 + 0.5; }
inline double decodeSigned(uint16_t code) { return double(code) / 4096.0 - 0.5; }

// Neutral code (slope/power decode to 1.0, offset to 0.0).
inline constexpr uint16_t kCm4NeutralCode = 2048;

// 0 is libdovi's 'field absent' encoding; the spec infers missing fields as neutral.
inline bool present(uint16_t w) { return w != 0; }

inline double slopeOf(const DoviCm4Anchor& a) {
    return present(a.trimSlope) ? decodeGain(a.trimSlope) : 1.0;
}

inline double offsetOf(const DoviCm4Anchor& a) {
    return present(a.trimOffset) ? decodeSigned(a.trimOffset) : 0.0;
}

inline double powerOf(const DoviCm4Anchor& a, const DoviCm4TrimTuning& tuning) {
    const double p = present(a.trimPower) ? decodeGain(a.trimPower) : 1.0;
    // Guard against non-physical words: huge/tiny powers are meaningless in floating point and make r(u) jitter.
    return std::clamp(p, tuning.powerMin, tuning.powerMax);
}

// CM4 midtone/clipping controls exist only on L8 anchors; when the L8 block is too short
// libdovi leaves the fields at 0, so present() is still used.
inline double midContrastOf(const DoviCm4Anchor& a) {
    if (!a.fromLevel8 || !present(a.targetMidContrast)) return 0.0;
    return std::clamp(decodeSigned(a.targetMidContrast), -0.9, 1.0);
}

inline double clipTrimOf(const DoviCm4Anchor& a) {
    if (!a.fromLevel8 || !present(a.clipTrim)) return 0.0;
    return std::clamp(decodeSigned(a.clipTrim), -1.0, 1.0);
}

// Piecewise power S-curve: amount > 0 raises midtone contrast, < 0 lowers it; amount == 0 is an exact identity.
// The points 0, pivot and 1 are fixed; above 1 it extends with the same slope (rarely used by retention sampling).
inline double midContrastCurve(double v, double amount, double pivot,
                               const DoviCm4TrimTuning& tuning) {
    if (!(amount != 0.0) || !std::isfinite(v)) return v;
    const double exponent = 1.0 + amount;
    if (!(v > 0.0)) return 0.0;
    pivot = std::clamp(pivot, tuning.pivotMin, tuning.pivotMax);
    const double upper = 1.0 - pivot;
    if (v < pivot) return pivot * std::pow(v / pivot, exponent);
    if (v <= 1.0) return 1.0 - upper * std::pow((1.0 - v) / upper, exponent);
    return 1.0 + 0.5 * std::pow((v - 1.0) / 0.5, exponent);
}

// Highlight soft knee: compresses only above the knee, monotonic, never exceeds 1; amount <= 0 is the identity.
inline double clipTrimCurve(double v, double amount, const DoviCm4TrimTuning& tuning) {
    if (!(amount > 0.0) || !std::isfinite(v) || !(v > 0.0)) return v;
    const double knee = std::clamp(1.0 - tuning.clipKneeScale * amount, 0.0, 1.0);
    const double room = 1.0 - knee;
    if (!(room > 1e-9)) return 1.0;
    if (v <= knee) return v;
    const double over = v - knee;
    return knee + room * over / (over + room);
}

}  // namespace dovi_cm4_trim_detail

// Dolby CM neutral-axis trim operator: input and output are absolute nits (0..10000).
//
// The target peak comes from anchor.targetMaxPq (the anchor's own target display range); with no usable anchor it is the identity,
// so callers can safely pass an undecoded DoviCm4Anchor. Non-finite input is treated as 0, and
// the output is always clamped to [0,10000], never handing NaN/Inf to the caller.
inline void doviTrimApply(const DoviCm4Anchor& anchor, const double rgbNits[3], double out[3],
                          const DoviCm4TrimTuning& tuning = {}) {
    if (!rgbNits || !out) return;
    out[0] = rgbNits[0];
    out[1] = rgbNits[1];
    out[2] = rgbNits[2];

    const double targetPq = double(anchor.targetMaxPq) / 4095.0;
    if (!(targetPq > 0.0) || targetPq > 1.0) return;
    const double peakNits = cm4PqToNits(targetPq);
    if (!std::isfinite(peakNits) || !(peakNits > 0.0)) return;

    using namespace dovi_cm4_trim_detail;
    const double slope = slopeOf(anchor);
    const double offset = offsetOf(anchor);
    const double power = powerOf(anchor, tuning);
    const double mid = midContrastOf(anchor);
    const double clip = clipTrimOf(anchor);
    // Assumption A4: midtone pivot. By default the normalized code of 18% grey of the anchor peak mapped through PQ;
    // when tuning.midContrastPivotPq > 0, the absolute PQ code is used instead (the other candidate).
    const double midPivot = tuning.midContrastPivotPq > 0.0
        ? tuning.midContrastPivotPq / targetPq
        : cm4NitsToPq(tuning.midContrastPivotFraction * peakNits) / targetPq;

    for (int j = 0; j < 3; ++j) {
        double nits = rgbNits[j];
        if (!std::isfinite(nits)) nits = 0.0;
        nits = std::clamp(nits, 0.0, 10000.0);
        // Normalize to the PQ code domain of the anchor peak: the anchor's own white point = 1.0.
        double q = targetPq > 0.0 ? cm4NitsToPq(nits) / targetPq : 0.0;
        if (!std::isfinite(q) || !(q > 0.0)) q = 0.0;
        // slope / offset / power (Assumption A3): linear first, then power; a negative base is treated as 0.
        double signal = slope * q + offset;
        if (!(signal > 0.0)) signal = 0.0;
        double v = std::pow(signal, power);
        v = midContrastCurve(v, mid, midPivot, tuning);
        v = clipTrimCurve(v, clip, tuning);
        const double outPq = std::clamp(v * targetPq, 0.0, 1.0);
        double value = cm4PqToNits(outPq);
        if (!std::isfinite(value)) value = 0.0;
        out[j] = std::clamp(value, 0.0, 10000.0);
    }
}

// The contract's retention table.
//
// M (masterNits) is not part of DoviCm4Info / DoviCm4Anchor and must be passed by the caller
// (CB1's source->master, the nits value of L1's PQ maximum). Returns false and fills r with neutral 1.0
// when M is invalid, an anchor target is unusable, or the weights are not finite non-negative numbers summing to 1,
// so the caller can safely fall back to the 'no creative trim' path.
inline bool buildDoviRetention(const DoviCm4Info& info,
                               const DoviCm4Selection& selection,
                               double masterNits,
                               std::array<float, 257>& r,
                               const DoviCm4TrimTuning& tuning = {}) {
    r.fill(1.0f);
    if (!info.valid() || !selection.valid()) return false;
    // CB1: master <= 10 or > 10000 is invalid (build() in cb1-dve.c).
    if (!std::isfinite(masterNits) || !(masterNits > 10.0) || masterNits > 10000.0) return false;

    struct Term {
        const DoviCm4Anchor* anchor = nullptr;
        double weight = 0.0;
        double targetPq = 0.0;
        double peakNits = 0.0;
    };
    Term terms[2];
    int count = 0;
    // Every anchor in the blend must be usable in its own target peak range; CB1 rejects peak>100,
    // this only requires peak>10, because a 100-nit SDR anchor is a legitimate target.
    const auto addTerm = [&](const DoviCm4Anchor* anchor, double weight) -> bool {
        if (!anchor) return true;
        if (!std::isfinite(weight) || weight < 0.0) return false;
        const double targetPq = double(anchor->targetMaxPq) / 4095.0;
        if (!(targetPq > 0.0) || targetPq > 1.0) return false;
        const double peak = cm4PqToNits(targetPq);
        if (!std::isfinite(peak) || !(peak > 10.0) || peak > 10000.0) return false;
        if (count >= 2) return false;
        terms[count++] = Term{anchor, weight, targetPq, peak};
        return true;
    };
    if (!addTerm(selection.nearAnchor, selection.nearWeight)) return false;
    if (!addTerm(selection.farAnchor, selection.farWeight)) return false;
    if (count == 0) return false;

    double totalWeight = 0.0;
    for (int i = 0; i < count; ++i) totalWeight += terms[i].weight;
    if (!std::isfinite(totalWeight) || std::fabs(totalWeight - 1.0) > 1e-6) return false;

    for (int k = 0; k < kDoviRetentionEntries; ++k) {
        const double u = double(k) / double(kDoviRetentionEntries - 1);
        const double x = (10.0 + (masterNits - 10.0) * u) / masterNits;
        double sum = 0.0;
        for (int i = 0; i < count; ++i) {
            const double sample = x * terms[i].peakNits;
            const double rgb[3] = {sample, sample, sample};
            double trimmed[3];
            doviTrimApply(*terms[i].anchor, rgb, trimmed, tuning);
            const double denom = terms[i].peakNits * std::max(x, 1e-6);
            const double ratio = denom > 0.0 ? trimmed[0] / denom : 1.0;
            if (!std::isfinite(ratio)) return false;
            // Contract: ratios are clamped per anchor to [0.5,1.15] first, then summed by weight (a blend of responses,
            // not a clamp of blended responses).
            sum += terms[i].weight * std::clamp(ratio, 0.5, 1.15);
        }
        if (!std::isfinite(sum)) return false;
        r[std::size_t(k)] = float(sum);
    }
    return true;
}

}  // namespace lumivo::pipeline
