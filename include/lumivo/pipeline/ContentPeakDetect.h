#pragma once
// Content peak detection: estimates how bright the scene actually is from each frame's luminance distribution.
//
// Why it is needed
// -----------
// 'Display peak' answers 'how bright can this screen go', set once by the user. But the content itself may
// sit far below it: tone mapping a 100 nit dark scene for a 446 nit screen never triggers
// highlight compression. libplacebo / mpv therefore keep the two apart:
//
//   * display peak -- static value from the user/EDID (displayPeakNits in this project)
//   * content peak -- dynamic value measured per frame (this file)
//
// mpv's matching option is hdr-compute-peak=yes, with three parameters (libplacebo's
// peak_percentile / peak_smoothing_period / scene_threshold_*):
//
//   * peak_percentile (default 100 = brightest pixel)
//       Takes a percentile of the luminance histogram. At 100 a single harsh isolated highlight maxes out
//       the frame's peak; lowering it a little lets such spots be ignored and makes the dynamic range more useful.
//   * peak_smoothing_period (default 20 frames)
//       First-order IIR smoothing coefficient that suppresses frame-to-frame jitter. Without it the picture 'breathes' or flickers.
//   * allow_delayed_peak
//       Lets the current frame reuse the previous frame's result (one less computation); not done here.
//
// This file only does pure numeric work, touching neither the GPU nor the player: the caller feeds in one frame's luminance samples
// (the 64x36 grid sampled by the HdrCurveCoverage probe) and gets back the smoothed scene peak.
#include <algorithm>
#include <cmath>
#include <cstdint>

namespace lumivo::pipeline {

// The probe's sampling grid: matches the 64x36 of shaders/HdrCurveCoverage.hlsl.
inline constexpr int kPeakDetectColumns = 64;
inline constexpr int kPeakDetectRows = 36;
inline constexpr int kPeakDetectSamples = kPeakDetectColumns * kPeakDetectRows;

inline constexpr int kPeakHistogramBins = 256;

struct ContentPeakSettings {
    // Which histogram percentile counts as the 'scene peak'. 100 = brightest sample.
    //
    // The reference is libplacebo's peak_percentile (this project's probe follows its
    // peak_detect). The two official presets:
    //   default       100.0
    //   high_quality   99.995   <- officially 'very conservative'
    //
    // But that 99.995 is meant for a **full-frame pixel histogram** (millions of pixels, where 0.005% is still hundreds
    // of pixels). This project's probe takes only 64x36 = 2304 samples, so copying it directly is meaningless:
    //
    //   2304 * (1 - 0.99995) = 0.115 samples  ->  excludes 0, same as 100
    //
    // So convert by equivalent exclusion: take the percentile that **really excludes the brightest sample**. The bounds are computed:
    //
    //   exclude 1 -> percentile <= 99.9566
    //   exclude 2 -> percentile <= 99.9132
    //   exclude 3 -> percentile <= 99.8698
    //
    // Set to 99.95: one step more conservative than the official default (100), but not as aggressive as the 99.0 tried earlier --
    // upstream explicitly warns about values that are too low: 'Setting this too low will cause clipping of
    // very bright details'. 99.0 with 2304 samples cuts 23 of them (1%), which is no longer
    // 'ignoring isolated highlights' but changing what the scene peak means.
    double percentile = 99.95;
    // Smoothing period (frames). 1/cutoff, matching libplacebo's peak_smoothing_period default of 20.0.
    double smoothingFrames = 20.0;
    // Black cutoff in PQ (0..1), matching libplacebo's black_cutoff default of 1% PQ.
    // Note the official unit is **PQ percent**, not nits: PQ 0.01 is about 0.002 nit.
    // This used to say 0.05 nit, which had the wrong unit and was far stricter than upstream.
    double blackCutoffPq = 0.01;
    // Scene change fade window in PQ, matching libplacebo's
    // scene_threshold_low / scene_threshold_high defaults of 1.0 / 3.0 (that is 1% and 3% PQ).
    //
    // Upstream says: 'rather than a single hard cutoff, which would lead to weird
    // discontinuities on fades, we gradually disable it over a small window'.
    // This used to hard-jump when the difference exceeded 2x, exactly the approach upstream says breaks fades.
    double sceneThresholdLowPq = 0.01;
    double sceneThresholdHighPq = 0.03;
};

// Detection result for one frame.
struct ContentPeakResult {
    bool valid = false;
    // Unsmoothed peak of this frame (nits).
    double framePeakNits = 0.0;
    // Smoothed peak (nits); this is the value callers should use.
    double smoothedPeakNits = 0.0;
    // Number of valid samples counted.
    int samples = 0;
};

// Bins one frame's luminance samples into a PQ histogram, then takes the given percentile.
//
// The histogram is built in PQ rather than linear nits: the eye and tone mapping are perceptual; in linear space
// a few very bright pixels fill the whole tail of the range and percentiles become meaningless. The PQ distribution is closer to
// apparent brightness.
class ContentPeakDetector {
public:
    explicit ContentPeakDetector(ContentPeakSettings settings = {})
        : settings_(settings) {}

    const ContentPeakSettings& settings() const { return settings_; }

    void setSettings(const ContentPeakSettings& s) {
        settings_ = s;
        // Parameters changed: the old smoothing state no longer matches the new percentile definition, so start over.
        seeded_ = false;
    }

    // Reset (call after changing source, switching HDR mode, or seeking, or the old scene pollutes the new one).
    void reset() {
        seeded_ = false;
        smoothedNits_ = 0.0;
    }

    bool seeded() const { return seeded_; }

    // Feeds one frame's luminance samples (nits). `count` may differ from kPeakDetectSamples,
    // since the probe skips samples in some geometries. Returns this frame's peak and the smoothed peak.
    ContentPeakResult frame(double* nits, int count) {
        ContentPeakResult out;
        if (nits == nullptr || count <= 0) return out;

        // 1) Build the PQ histogram. Samples below black are skipped: they carry no highlight information,
        //    and black bars would put the percentile at a meaningless low value.
        //
        //    The cutoff is in PQ rather than nits (matching libplacebo's black_cutoff). PQ also
        //    saves a conversion: samples have to be converted to PQ to be binned anyway.
        int bins[kPeakHistogramBins]{};
        int total = 0;
        const double cutoffPq = std::max(0.0, settings_.blackCutoffPq);
        for (int i = 0; i < count; ++i) {
            const double v = nits[i];
            if (!std::isfinite(v) || v <= 0.0) continue;
            const double pq = nitsToPqInternal(v);
            if (pq < cutoffPq) continue;
            int bin = int(std::lround(pq * (kPeakHistogramBins - 1)));
            bin = std::clamp(bin, 0, kPeakHistogramBins - 1);
            ++bins[bin];
            ++total;
        }
        out.samples = total;
        if (total == 0) {
            // All-black frame: the peak is black. The smoothed value is not updated, so dark scenes do not drag the curve down.
            out.valid = true;
            out.framePeakNits = 0.0;
            out.smoothedPeakNits = seeded_ ? smoothedNits_ : 0.0;
            return out;
        }

        // 2) Find the percentile. percentile=100 takes the last non-empty bin.
        const double want = std::clamp(settings_.percentile, 0.0, 100.0) / 100.0;
        const int target = std::max(1, int(std::ceil(want * double(total))));
        int seen = 0;
        int chosen = kPeakHistogramBins - 1;
        for (int b = 0; b < kPeakHistogramBins; ++b) {
            seen += bins[b];
            if (seen >= target) { chosen = b; break; }
        }
        // Convert the bin centre back to PQ, then to nits.
        const double pq = double(chosen) / double(kPeakHistogramBins - 1);
        out.framePeakNits = pqToNitsInternal(pq);
        out.valid = true;

        // 3) First-order IIR smoothing, bypassed **gradually** on scene changes.
        //
        // Matches libplacebo's scene_threshold_low / high (defaults 1% / 3% PQ):
        //
        //   "In order to avoid reacting sluggishly on scene changes as a result of
        //    the low-pass filter, we disable it when the difference between the
        //    current frame brightness and the average frame brightness exceeds a
        //    given threshold difference. But rather than a single hard cutoff,
        //    which would lead to weird discontinuities on fades, we gradually
        //    disable it over a small window of brightness ranges."
        //
        // This used to hard-jump when the new/old peak ratio exceeded 2x. That is exactly the
        // hard cutoff upstream describes: during a fade, crossing the threshold once jumps the whole frame, which looks like a flash.
        // Now: fully smoothed below low, fully bypassed above high, linear in between.
        const double period = std::max(settings_.smoothingFrames, 1.0);
        if (!seeded_) {
            smoothedNits_ = out.framePeakNits;
            seeded_ = true;
        } else {
            // The difference is computed in PQ (brightness is perceptual), as the PQ distance between this frame and the smoothed value.
            const double deltaPq = std::abs(
                nitsToPqInternal(out.framePeakNits) - nitsToPqInternal(smoothedNits_));
            const double low = std::max(0.0, settings_.sceneThresholdLowPq);
            const double high = std::max(low, settings_.sceneThresholdHighPq);
            // bypass: 0 = fully smoothed, 1 = fully bypassed (follow directly).
            double bypass = 0.0;
            if (high > 0.0) {
                if (high > low)
                    bypass = std::clamp((deltaPq - low) / (high - low), 0.0, 1.0);
                else if (deltaPq >= high)
                    bypass = 1.0;   // window width is 0: degenerates to a hard threshold
            }
            // low == high == 0 means scene bypass is off (libplacebo's
            // 'Setting either one of these to 0.0 disables this logic').
            // This check used to be missing: 0 went into the always-true `deltaPq >= 0` branch, fully bypassing every frame
            // and disabling smoothing entirely -- the reason three smoothing assertions failed after the first build.
            // When bypassing, the effective period is pushed down to 1 frame, so the result moves continuously from smoothed to pass-through
            // instead of switching abruptly at some threshold.
            const double effectivePeriod = period + (1.0 - period) * bypass;
            smoothedNits_ += (out.framePeakNits - smoothedNits_) / effectivePeriod;
        }
        out.smoothedPeakNits = smoothedNits_;
        return out;
    }

private:
    // ST 2084 conversion. Kept here instead of including PqTransfer.h so this file
    // depends only on the standard library, and unit tests need not pull in the whole pipeline headers.
    static double nitsToPqInternal(double nits) {
        if (!(nits > 0.0)) return 0.0;
        constexpr double m1 = 0.1593017578125, m2 = 78.84375;
        constexpr double c1 = 0.8359375, c2 = 18.8515625, c3 = 18.6875;
        const double l = std::min(nits / 10000.0, 1.0);
        const double lm = std::pow(l, m1);
        return std::pow((c1 + c2 * lm) / (1.0 + c3 * lm), m2);
    }

    static double pqToNitsInternal(double pq) {
        if (!(pq > 0.0)) return 0.0;
        constexpr double m1 = 0.1593017578125, m2 = 78.84375;
        constexpr double c1 = 0.8359375, c2 = 18.8515625, c3 = 18.6875;
        const double p = std::pow(pq, 1.0 / m2);
        const double num = std::max(p - c1, 0.0);
        const double den = c2 - c3 * p;
        if (den <= 0.0) return 0.0;
        return 10000.0 * std::pow(num / den, 1.0 / m1);
    }

    ContentPeakSettings settings_{};
    bool seeded_ = false;
    double smoothedNits_ = 0.0;
};

} // namespace lumivo::pipeline
