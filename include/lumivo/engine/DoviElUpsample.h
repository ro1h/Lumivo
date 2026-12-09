#pragma once
// Dolby Vision Profile 7 EL spatial upsampling, per ETSI GS CCM 001 V1.1.1 Annex B
// (informative, EL and BL spatial resampling).
//
// The P7 enhancement layer is usually half resolution (EL 1920x1080 / BL 3840x2160) and must be scaled up to
// the BL grid before reconstruction. The spec gives two paths: on the same grid reference the samples directly; at exactly 2x use
// the Annex B fixed-point filters. Both are implemented here; other geometries are outside Annex B and the caller
// decides how to degrade (the GPU version keeps a bilinear fallback).
//
// Order is **vertical first, then horizontal**, each step with its own Clip3(0, 0xFFFF, ...); out-of-range samples replicate the edge pixel.
// Coefficients are fixed point: BL horizontal 8 taps summing to 4096 (>>12), EL luma vertical 4 taps summing to 128 (>>7),
// EL chroma vertical 2 taps summing to 256 (>>8). Horizontal always reuses the BL 8 taps, the same for all three EL components.
//
// Pure integer, stateless, no FFmpeg dependency -- the GPU version is ported from this and both must match bit for bit.
#include <cstdint>

namespace lumivo::engine {

// Out-of-range samples replicate the edge pixel (Annex B boundary rule).
inline int doviAnnexBTap(int v, int size) {
    if (v < 0) return 0;
    if (v >= size) return size - 1;
    return v;
}

// Clip3(0, 0xFFFF, acc >> shift). Right-shifting a negative is implementation-defined, but Clip3's lower bound
// turns it into 0 anyway, so short-circuit on sign first; the result matches the fixed-point definition exactly.
inline uint16_t doviAnnexBShift(int64_t acc, int shift) {
    if (acc <= 0) return 0;
    const int64_t q = acc >> shift;
    return uint16_t(q > 0xFFFF ? 0xFFFF : q);
}

// B.3: EL luma vertical, 4 taps, two phases. x must already be in range, y2 is the output row.
inline uint16_t doviElLumaVertical(const uint16_t* src, int w, int h, int x, int y2) {
    const int n = y2 >> 1;
    auto at = [&](int row) { return int64_t(src[int64_t(doviAnnexBTap(row, h)) * w + x]); };
    if ((y2 & 1) == 0) {
        return doviAnnexBShift(-3 * at(n - 2) + 29 * at(n - 1) + 111 * at(n) - 9 * at(n + 1) + 64, 7);
    }
    return doviAnnexBShift(-9 * at(n - 1) + 111 * at(n) + 29 * at(n + 1) - 3 * at(n + 2) + 64, 7);
}

// B.3: EL chroma vertical, 2 taps, two phases. w/h are the chroma plane dimensions.
inline uint16_t doviElChromaVertical(const uint16_t* src, int w, int h, int x, int y2) {
    const int n = y2 >> 1;
    auto at = [&](int row) { return int64_t(src[int64_t(doviAnnexBTap(row, h)) * w + x]); };
    if ((y2 & 1) == 0) return doviAnnexBShift(64 * at(n - 1) + 192 * at(n) + 128, 8);
    return doviAnnexBShift(192 * at(n) + 64 * at(n + 1) + 128, 8);
}

// B.2: 8-tap horizontal, applied to samples already scaled vertically. Even phases are pure copies.
// colFn(column) fetches that column's vertically scaled result; w is the horizontal source width.
template <typename ColFn>
inline uint16_t doviAnnexBHorizontal(ColFn colFn, int w, int x2) {
    const int n = x2 >> 1;
    if ((x2 & 1) == 0) return colFn(doviAnnexBTap(n, w));
    auto at = [&](int col) { return int64_t(colFn(doviAnnexBTap(col, w))); };
    return doviAnnexBShift(22 * at(n - 3) + 94 * at(n - 2) - 524 * at(n - 1) + 2456 * at(n) +
                               2456 * at(n + 1) - 524 * at(n + 2) + 94 * at(n + 3) + 22 * at(n + 4) + 2048,
                           12);
}

// Computes one EL luma sample (vertical + horizontal, each step with its own clipping). To reconcile step by step, this follows the spec
// order and computes on the fly without caching intermediate rows; the batch path is on the GPU, which is where two intermediate textures are needed.
inline uint16_t doviUpsampleElLuma(const uint16_t* src, int w, int h, int x2, int y2) {
    return doviAnnexBHorizontal(
        [&](int col) { return doviElLumaVertical(src, w, h, col, y2); }, w, x2);
}

// Computes one EL chroma sample. w/h are the chroma plane dimensions.
inline uint16_t doviUpsampleElChroma(const uint16_t* src, int w, int h, int x2, int y2) {
    return doviAnnexBHorizontal(
        [&](int col) { return doviElChromaVertical(src, w, h, col, y2); }, w, x2);
}

} // namespace lumivo::engine
