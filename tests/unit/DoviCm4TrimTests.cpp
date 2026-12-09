// Unit tests for the full C Dolby Vision trim operator and retention table.
//
// The module is header-only (include/lumivo/pipeline/DoviCm4Trim.h), so it is tested directly through the header
// with no engine link: the retention table is computed on the CPU and handed down, so it is pinned here first and
// the GPU / upper layers have a reference.
//
// Covers: the contract's r(u) formula (neutral = 1, slope deviation, [0.5,1.15] clamp, two-anchor weighting),
// CM4 midtone/clipping controls taking effect only on L8 anchors, and invalid input (master out of range,
// anchor unusable, weights not summing to 1) safely returning false with a neutral table.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <limits>
#include <string>

#include "lumivo/pipeline/DoviCm4Trim.h"

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    std::printf("%s %s\n", ok ? "PASS" : "FAIL", what.c_str());
    if (!ok) ++failures;
}

bool close(double a, double b, double tolerance = 1e-6) {
    const double scale = std::max({1.0, std::fabs(a), std::fabs(b)});
    return std::fabs(a - b) <= tolerance * scale;
}

lumivo::pipeline::DoviCm4Anchor anchorAt(double nits) {
    lumivo::pipeline::DoviCm4Anchor anchor;
    anchor.targetMaxPq =
        uint16_t(std::lround(lumivo::pipeline::cm4NitsToPq(nits) * 4095.0));
    return anchor;
}

// Set a single trim word, leave the rest 0 (= absent). Used to pin the decoding of one field on its own.
lumivo::pipeline::DoviCm4Anchor makeWord(uint16_t slope, uint16_t offset, uint16_t power) {
    lumivo::pipeline::DoviCm4Anchor anchor;
    anchor.trimSlope = slope;
    anchor.trimOffset = offset;
    anchor.trimPower = power;
    return anchor;
}

// All 12-bit trim words at neutral 2048 (= 1.0).
void neutralise(lumivo::pipeline::DoviCm4Anchor& anchor) {
    anchor.trimSlope = 2048;
    anchor.trimOffset = 2048;
    anchor.trimPower = 2048;
    anchor.trimChromaWeight = 2048;
    anchor.trimSaturationGain = 2048;
    anchor.msWeight = 2048;
    anchor.targetMidContrast = 2048;
    anchor.clipTrim = 2048;
}

bool finiteTable(const std::array<float, lumivo::pipeline::kDoviRetentionEntries>& r) {
    for (float v : r)
        if (!std::isfinite(v)) return false;
    return true;
}

bool withinBounds(const std::array<float, lumivo::pipeline::kDoviRetentionEntries>& r) {
    for (float v : r)
        if (v < 0.5f - 1e-6f || v > 1.15f + 1e-6f) return false;
    return true;
}

bool allNeutral(const std::array<float, lumivo::pipeline::kDoviRetentionEntries>& r) {
    for (float v : r)
        if (!close(double(v), 1.0, 1e-6)) return false;
    return true;
}

// Single-anchor selection with weight 1.
lumivo::pipeline::DoviCm4Selection singleAnchor(const lumivo::pipeline::DoviCm4Anchor& anchor) {
    lumivo::pipeline::DoviCm4Selection selection;
    selection.nearAnchor = &anchor;
    selection.nearWeight = 1.0;
    return selection;
}

}  // namespace

int main() {
    std::setvbuf(stdout, nullptr, _IONBF, 0);
    using namespace lumivo::pipeline;

    // ---- 1) Neutral anchor: retention is always 1 and the trim operator is the identity ----
    {
        DoviCm4Info info;
        info.count = 1;
        info.anchors[0] = anchorAt(1000.0);
        neutralise(info.anchors[0]);
        std::array<float, kDoviRetentionEntries> r;
        check(buildDoviRetention(info, singleAnchor(info.anchors[0]), 1000.0, r),
              "neutral anchor: retention builds");
        check(finiteTable(r), "neutral anchor: table is finite");
        check(allNeutral(r), "neutral anchor: every r[k] is 1.0");

        // Also when master and anchor peak differ: a neutral trim does not depend on the sampling domain.
        check(buildDoviRetention(info, singleAnchor(info.anchors[0]), 4000.0, r),
              "neutral anchor: other master still builds");
        check(allNeutral(r), "neutral anchor: other master leaves r at 1.0");

        // The operator itself must be the nits identity (absolute nits domain).
        bool identity = true;
        for (double nits : {0.0, 10.0, 100.0, 1000.0, 4000.0}) {
            const double in[3] = {nits, nits, nits};
            double out[3];
            doviTrimApply(info.anchors[0], in, out);
            identity = identity && close(out[0], nits, 1e-9) && close(out[1], nits, 1e-9) &&
                       close(out[2], nits, 1e-9);
        }
        check(identity, "neutral anchor: doviTrimApply is the identity in nits");
    }

    // ---- 2) Slope away from 2048: r moves away from 1 and is clamped to [0.5,1.15] ----
    {
        DoviCm4Info info;
        info.count = 1;
        info.anchors[0] = anchorAt(1000.0);
        neutralise(info.anchors[0]);
        info.anchors[0].trimSlope = 2013;  // slightly below neutral: -1.7%
        std::array<float, kDoviRetentionEntries> r;
        check(buildDoviRetention(info, singleAnchor(info.anchors[0]), 1000.0, r),
              "slope below neutral: retention builds");
        check(finiteTable(r) && withinBounds(r), "slope below neutral: finite and clamped");
        check(r[0] < 0.98f && r[kDoviRetentionEntries - 1] < 0.95f,
              "slope below neutral: r drops below 1");
        bool nonIncreasing = true;
        for (int k = 1; k < kDoviRetentionEntries; ++k)
            if (double(r[std::size_t(k)]) > double(r[std::size_t(k - 1)]) + 1e-6) nonIncreasing = false;
        check(nonIncreasing, "slope below neutral: r is non-increasing over u");

        info.anchors[0].trimSlope = 2600;  // far above neutral: must hit the 1.15 clamp
        check(buildDoviRetention(info, singleAnchor(info.anchors[0]), 1000.0, r),
              "slope above neutral: retention builds");
        bool allUpper = true;
        for (float v : r) allUpper = allUpper && close(double(v), 1.15, 1e-5);
        check(allUpper, "slope above neutral: r is pinned at the 1.15 clamp");

        info.anchors[0].trimSlope = 1200;  // far below neutral: must hit the 0.5 clamp
        check(buildDoviRetention(info, singleAnchor(info.anchors[0]), 1000.0, r),
              "slope far below neutral: retention builds");
        bool allLower = true;
        for (float v : r) allLower = allLower && close(double(v), 0.5, 1e-6);
        check(allLower, "slope far below neutral: r is pinned at the 0.5 clamp");
    }

    // ---- 3) power only yields finite, monotonic guidance; extreme fields yield no NaN/Inf ----
    {
        DoviCm4Info info;
        info.count = 1;
        info.anchors[0] = anchorAt(1000.0);
        neutralise(info.anchors[0]);
        // 2300 decodes to 1.0615 with CB1 R1.3.0's code/4096+0.5, a power slightly above neutral.
        // (Before 2026-11-30 this decoded with code/2048 to 1.1230, twice the specified value.)
        info.anchors[0].trimPower = 2300;
        std::array<float, kDoviRetentionEntries> r;
        check(buildDoviRetention(info, singleAnchor(info.anchors[0]), 1000.0, r),
              "power above neutral: retention builds");
        check(finiteTable(r) && withinBounds(r), "power above neutral: finite and clamped");
        // Independent derivation: at u=0, x=10/1000, q=PQ(10)/PQ(1000)=0.398628,
        // q^1.0615=0.376698 -> ratio 0.8086. The old 0.7 threshold came from the doubled
        // code/2048 power (1.1230); the specified formula gives 0.8086.
        check(close(double(r[0]), 0.8086, 0.01) && close(double(r[kDoviRetentionEntries - 1]), 1.0, 1e-4),
              "power above neutral: dark end drops to ~0.81, white stays at 1");
        bool nonDecreasing = true;
        for (int k = 1; k < kDoviRetentionEntries; ++k)
            if (r[std::size_t(k)] < r[std::size_t(k - 1)] - 1e-6f) nonDecreasing = false;
        check(nonDecreasing, "power above neutral: r is non-decreasing over u");

        // Every word at its maximum: however the operator amplifies internally, the table must stay finite and within the clamp.
        info.anchors[0] = anchorAt(1000.0);
        neutralise(info.anchors[0]);
        info.anchors[0].fromLevel8 = true;
        info.anchors[0].trimSlope = 4095;
        info.anchors[0].trimOffset = 4095;
        info.anchors[0].trimPower = 4095;
        info.anchors[0].targetMidContrast = 4095;
        info.anchors[0].clipTrim = 4095;
        check(buildDoviRetention(info, singleAnchor(info.anchors[0]), 1000.0, r),
              "extreme trim words: retention builds");
        check(finiteTable(r), "extreme trim words: table has no NaN/Inf");
        check(withinBounds(r), "extreme trim words: table stays inside [0.5,1.15]");
        const double in[3] = {0.0, 500.0, 10000.0};
        double out[3];
        doviTrimApply(info.anchors[0], in, out);
        check(std::isfinite(out[0]) && std::isfinite(out[1]) && std::isfinite(out[2]),
              "extreme trim words: operator output is finite");
        check(out[0] >= 0.0 && out[1] >= 0.0 && out[2] <= 10000.0,
              "extreme trim words: operator output stays in [0,10000]");
    }

    // ---- 4) Invalid input is always false, and the table falls back to neutral 1.0 ----
    {
        DoviCm4Info info;
        info.count = 1;
        info.anchors[0] = anchorAt(1000.0);
        neutralise(info.anchors[0]);
        const auto selection = singleAnchor(info.anchors[0]);
        std::array<float, kDoviRetentionEntries> r;

        const double badMasters[] = {0.0, -1.0, 5.0, 10.0, -std::numeric_limits<double>::infinity(),
                                     10000.5, 20000.0, std::numeric_limits<double>::quiet_NaN(),
                                     std::numeric_limits<double>::infinity()};
        for (double master : badMasters) {
            const bool ok = buildDoviRetention(info, selection, master, r);
            check(!ok, "invalid master: retention refuses (master=" + std::to_string(master) + ")");
            check(allNeutral(r), "invalid master: table falls back to 1.0");
        }

        DoviCm4Info noAnchors;
        check(!buildDoviRetention(noAnchors, selection, 1000.0, r),
              "no anchors: retention refuses");
        check(allNeutral(r), "no anchors: table falls back to 1.0");

        DoviCm4Selection noSelection;
        check(!buildDoviRetention(info, noSelection, 1000.0, r),
              "empty selection: retention refuses");

        DoviCm4Anchor badTarget = info.anchors[0];
        badTarget.targetMaxPq = 0;
        DoviCm4Info badInfo;
        badInfo.count = 1;
        badInfo.anchors[0] = badTarget;
        check(!buildDoviRetention(badInfo, singleAnchor(badInfo.anchors[0]), 1000.0, r),
              "anchor without target peak: retention refuses");

        DoviCm4Selection halfWeight = selection;
        halfWeight.nearWeight = 0.5;  // weights do not sum to 1
        check(!buildDoviRetention(info, halfWeight, 1000.0, r),
              "weights not summing to one: retention refuses");

        DoviCm4Selection nanWeight = selection;
        nanWeight.nearWeight = std::numeric_limits<double>::quiet_NaN();
        check(!buildDoviRetention(info, nanWeight, 1000.0, r),
              "non-finite weight: retention refuses");

        DoviCm4Info two;
        two.count = 2;
        two.anchors[0] = anchorAt(600.0);
        two.anchors[1] = anchorAt(1000.0);
        neutralise(two.anchors[0]);
        neutralise(two.anchors[1]);
        DoviCm4Selection badSum;
        badSum.nearAnchor = &two.anchors[0];
        badSum.farAnchor = &two.anchors[1];
        badSum.nearWeight = 0.5;
        badSum.farWeight = 0.2;
        check(!buildDoviRetention(two, badSum, 1000.0, r),
              "two anchors with weights not summing to one: retention refuses");

        DoviCm4Selection negative;
        negative.nearAnchor = &two.anchors[0];
        negative.farAnchor = &two.anchors[1];
        negative.nearWeight = 1.5;
        negative.farWeight = -0.5;
        check(!buildDoviRetention(two, negative, 1000.0, r),
              "negative anchor weight: retention refuses");
    }

    // ---- 5) CM4 midtone / clipping controls take effect only on L8 anchors ----
    {
        DoviCm4Info info;
        info.count = 1;
        info.anchors[0] = anchorAt(1000.0);
        neutralise(info.anchors[0]);
        info.anchors[0].fromLevel8 = true;
        info.anchors[0].targetMidContrast = 2400;  // raise midtone contrast
        std::array<float, kDoviRetentionEntries> r;
        check(buildDoviRetention(info, singleAnchor(info.anchors[0]), 1000.0, r),
              "L8 mid contrast: retention builds");
        check(finiteTable(r) && withinBounds(r), "L8 mid contrast: finite and clamped");
        check(r[0] < 0.9f, "L8 mid contrast: shadows are pulled down");
        check(*std::max_element(r.begin(), r.end()) > 1.02f,
              "L8 mid contrast: upper midtones are pushed up");
        check(close(double(r[kDoviRetentionEntries - 1]), 1.0, 1e-4),
              "L8 mid contrast: white point is preserved");

        // The same words on an L2 anchor must be ignored entirely: CM2.9 has neither control.
        DoviCm4Info l2 = info;
        l2.anchors[0].fromLevel8 = false;
        check(buildDoviRetention(l2, singleAnchor(l2.anchors[0]), 1000.0, r),
              "L2 anchor with L8-only words: retention builds");
        check(allNeutral(r), "L2 anchor: midtone/clipping words are ignored");

        // Highlight Clipping: compresses only highlights; the white point drops clearly, shadows stay.
        // 2800 decodes to 0.1836 with the specified code/4096-0.5 (the old code/2048-1 gave 0.3672,
        // twice the specified value). Independent derivation of r[256]: q=1 after the soft knee gives ratio=0.7283.
        info.anchors[0].targetMidContrast = 2048;
        info.anchors[0].clipTrim = 2800;
        check(buildDoviRetention(info, singleAnchor(info.anchors[0]), 1000.0, r),
              "L8 highlight clipping: retention builds");
        check(close(double(r[0]), 1.0, 1e-4), "L8 highlight clipping: shadows untouched");
        check(close(double(r[kDoviRetentionEntries - 1]), 0.7283, 0.01),
              "L8 highlight clipping: white point compressed to ~0.73");
        check(finiteTable(r) && withinBounds(r), "L8 highlight clipping: finite and clamped");

        // An L8 block without midtone/clipping fields (libdovi leaves 0) is equivalent to neutral.
        DoviCm4Info absent;
        absent.count = 1;
        absent.anchors[0] = anchorAt(1000.0);
        neutralise(absent.anchors[0]);
        absent.anchors[0].fromLevel8 = true;
        absent.anchors[0].targetMidContrast = 0;
        absent.anchors[0].clipTrim = 0;
        check(buildDoviRetention(absent, singleAnchor(absent.anchors[0]), 1000.0, r) && allNeutral(r),
              "absent L8 midtone/clipping fields: neutral");
    }

    // ---- 6) Two anchors mixed by PQ distance weight: compute responses first, then weight linearly ----
    {
        DoviCm4Info info;
        info.count = 2;
        info.anchors[0] = anchorAt(600.0);
        neutralise(info.anchors[0]);
        info.anchors[0].trimSlope = 2200;  // aggressive
        info.anchors[1] = anchorAt(1000.0);
        neutralise(info.anchors[1]);
        info.anchors[1].trimSlope = 1800;  // conservative

        std::array<float, kDoviRetentionEntries> blended, low, high;
        DoviCm4Selection both;
        both.nearAnchor = &info.anchors[0];
        both.farAnchor = &info.anchors[1];
        both.nearWeight = 0.5;
        both.farWeight = 0.5;
        check(buildDoviRetention(info, both, 1000.0, blended),
              "two anchors: retention builds");
        check(buildDoviRetention(info, singleAnchor(info.anchors[0]), 1000.0, low),
              "two anchors: near response builds");
        check(buildDoviRetention(info, singleAnchor(info.anchors[1]), 1000.0, high),
              "two anchors: far response builds");
        double maxError = 0.0;
        for (int k = 0; k < kDoviRetentionEntries; ++k)
            maxError = std::max(maxError, std::fabs(double(blended[std::size_t(k)]) -
                                                    0.5 * (double(low[std::size_t(k)]) +
                                                           double(high[std::size_t(k)]))));
        check(maxError <= 1e-5, "two anchors: blended table is the weighted mean");
        check(finiteTable(blended) && withinBounds(blended),
              "two anchors: blended table is finite and clamped");
    }

    // ---- 7) Defensive behaviour of the operator itself ----
    {
        DoviCm4Anchor noTarget;  // targetMaxPq == 0 -> no usable anchor
        const double in[3] = {123.0, 45.0, 6.0};
        double out[3];
        doviTrimApply(noTarget, in, out);
        check(out[0] == in[0] && out[1] == in[1] && out[2] == in[2],
              "operator without target peak: identity");

        DoviCm4Anchor dark = anchorAt(1000.0);
        neutralise(dark);
        dark.trimSlope = 1024;  // 0.5x: everything should get darker
        const double midGrey[3] = {500.0, 500.0, 500.0};
        doviTrimApply(dark, midGrey, out);
        check(out[0] < 500.0, "operator slope 0.5: mid grey goes down");

        DoviCm4Anchor bright = anchorAt(1000.0);
        neutralise(bright);
        bright.trimSlope = 3072;  // 1.5x
        doviTrimApply(bright, midGrey, out);
        check(out[0] > 500.0 && out[0] <= 10000.0, "operator slope 1.5: mid grey goes up");

        const double nanIn[3] = {std::numeric_limits<double>::quiet_NaN(), 100.0, -5.0};
        doviTrimApply(bright, nanIn, out);
        check(std::isfinite(out[0]) && std::isfinite(out[1]) && std::isfinite(out[2]),
              "operator with a non-finite sample: output stays finite");
    }

    // ---- tuning: the assumed constants are reachable, defaults unchanged ----
    //
    // A4 (the mid-contrast pivot) and A5 (the clip knee shape) are not in the
    // contract, so they live in DoviCm4TrimTuning. Moving them must change the
    // curve (that is what makes a future A/B possible), and the defaults must be
    // exactly what the rest of this suite pins.
    {
        using namespace lumivo::pipeline;
        DoviCm4Anchor anchor = anchorAt(1000.0);
        neutralise(anchor);
        anchor.fromLevel8 = true;
        anchor.targetMidContrast = 2400;   // non-neutral mid contrast
        anchor.clipTrim = 2800;            // non-neutral clip

        DoviCm4Info info;
        info.count = 1;
        info.anchors[0] = anchor;
        const DoviCm4Selection sel =
            selectDoviCm4Anchors(info, uint16_t(std::lround(cm4NitsToPq(1000.0) * 4095.0)));
        check(sel.valid(), "tuning: the anchor resolves");

        std::array<float, 257> rDefault{}, rExplicit{}, rPivot{}, rClip{};
        check(buildDoviRetention(info, sel, 442.8, rDefault), "tuning: default build succeeds");
        check(buildDoviRetention(info, sel, 442.8, rExplicit, DoviCm4TrimTuning{}),
              "tuning: explicit default build succeeds");
        check(rDefault == rExplicit, "tuning: explicit defaults match the implicit ones");

        DoviCm4TrimTuning pivotTuning;
        pivotTuning.midContrastPivotFraction = 0.5;
        check(buildDoviRetention(info, sel, 442.8, rPivot, pivotTuning),
              "tuning: pivot build succeeds");
        check(rPivot != rDefault, "tuning: the mid-contrast pivot moves the curve");

        DoviCm4TrimTuning clipTuning;
        clipTuning.clipKneeScale = 0.0;   // knee pinned at 1.0 = no clipping
        check(buildDoviRetention(info, sel, 442.8, rClip, clipTuning),
              "tuning: clip build succeeds");
        check(rClip != rDefault, "tuning: the clip knee scale moves the curve");

        DoviCm4TrimTuning absolutePivot;
        absolutePivot.midContrastPivotPq = 0.5;   // the contract's other candidate
        std::array<float, 257> rAbsolute{};
        check(buildDoviRetention(info, sel, 442.8, rAbsolute, absolutePivot),
              "tuning: absolute pivot build succeeds");
        check(rAbsolute != rDefault, "tuning: an absolute PQ pivot changes the curve");
    }

    // ---------------------------------------------------------------------
    // L2/L8 word decoding formula (2026-11-30 regression guard)
    //
    // CB1 R1.3.0 `CB1/docs/CREATIVE-MAPPING.md` gives:
    //   slope  = code/4096 + 0.5      offset = code/4096 - 0.5
    //   power  = code/4096 + 0.5      neutral code word 2048
    //
    // This used to be code/2048 (twice the slope). The error is very hard to spot because both formulas
    // give exactly 1.0 at the neutral point 2048 -- every assertion based on a neutral anchor passes.
    // So the checks below **must** pin non-neutral code words, otherwise nothing is tested.
    // ---------------------------------------------------------------------
    {
        namespace d = dovi_cm4_trim_detail;

        // Neutral code word: all three fields must come back neutral.
        check(close(d::slopeOf(makeWord(2048, 0, 0)), 1.0, 1e-9),
              "decode: slope 2048 is unity");
        check(close(d::offsetOf(makeWord(0, 2048, 0)), 0.0, 1e-9),
              "decode: offset 2048 is zero");
        check(close(d::powerOf(makeWord(0, 0, 2048), DoviCm4TrimTuning{}), 1.0, 1e-9),
              "decode: power 2048 is unity");

        // Non-neutral code words: the specified value is code/4096 +/- 0.5, not code/2048.
        // 1024 -> 0.75 (the old implementation gave 0.5, 33.3% low)
        check(close(d::slopeOf(makeWord(1024, 0, 0)), 0.75, 1e-9),
              "decode: slope 1024 is 0.75 (spec code/4096+0.5, NOT code/2048=0.5)");
        // 3072 -> 1.25 (the old implementation gave 1.5, 20% high)
        check(close(d::slopeOf(makeWord(3072, 0, 0)), 1.25, 1e-9),
              "decode: slope 3072 is 1.25 (spec, NOT code/2048=1.5)");
        // offset 1024 -> -0.25 (the old implementation gave -0.5)
        check(close(d::offsetOf(makeWord(0, 1024, 0)), -0.25, 1e-9),
              "decode: offset 1024 is -0.25 (spec code/4096-0.5, NOT code/2048-1=-0.5)");
        // offset 3072 -> +0.25 (the old implementation gave +0.5)
        check(close(d::offsetOf(makeWord(0, 3072, 0)), 0.25, 1e-9),
              "decode: offset 3072 is +0.25 (spec, NOT code/2048-1=+0.5)");

        // End point: 4095 -> 4095/4096+0.5 = 1.49976 (old implementation 1.99951, close to 2)
        check(close(d::slopeOf(makeWord(4095, 0, 0)), 4095.0 / 4096.0 + 0.5, 1e-9),
              "decode: slope 4095 is ~1.4998 (spec), not ~2.0");
        check(d::slopeOf(makeWord(4095, 0, 0)) < 1.51,
              "decode: slope never reaches the old double-rate ~2.0");

        // A missing field (0) is still inferred as neutral; this must not regress with the formula change.
        check(close(d::slopeOf(makeWord(0, 0, 0)), 1.0, 1e-9),
              "decode: absent slope stays neutral 1.0");
        check(close(d::offsetOf(makeWord(0, 0, 0)), 0.0, 1e-9),
              "decode: absent offset stays neutral 0.0");
    }

    std::printf("\n%s (%d failure%s)\n", failures ? "FAILED" : "OK", failures,
                failures == 1 ? "" : "s");
    return failures ? 1 : 0;
}
