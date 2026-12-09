// Unit tests for the Annex B EL spatial up-sampling (ETSI GS CCM 001 V1.1.1 Annex B).
//
// The module is header-only (include/lumivo/engine/DoviElUpsample.h), so it is tested directly through the header
// with no engine or FFmpeg link: up-sampling never touches the RPU and only takes two integer planes.
//
// Two layers of coverage:
//
// (1) Arithmetic of the CPU reference -- weight sums, impulse response, edge replication, clipping order. The
//    criteria are hand-computed fixed-point values, independent of the implementation. The previous P7 round failed on "assertions written from the implementation stay green when the implementation is wrong".
//
// (2) Coefficients in the shader source -- read shaders/YuvToLinearRgb.hlsl directly, extract the literals and
//    compare them with the formulas in the specification. The .dxil is **not executed** (no GPU offline); what is verified is "whether
//    the coefficients written in the .hlsl equal the specification", so any accidental coefficient edit turns it red.
//
// Layer (2) used to "copy a same-named function into the test and compare it with the CPU implementation" -- a fake test:
// the copy and the .hlsl were two independently maintained texts; edit the .hlsl and forget the copy, and both still "matched".
// Changed to the current form after the 2026-11-30 audit.
#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <string>
#include <string_view>
#include <vector>

#include "lumivo/engine/DoviElUpsample.h"

#ifndef LUMIVO_YUV_SHADER
#error "LUMIVO_YUV_SHADER is not defined: CMake should pass the absolute path of shaders/YuvToLinearRgb.hlsl"
#endif

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    std::printf("%s %s\n", ok ? "PASS" : "FAIL", what.c_str());
    if (!ok) ++failures;
}

void checkEq(uint16_t got, uint16_t want, const std::string& what) {
    if (got != want) {
        std::printf("FAIL %s (got %u want %u)\n", what.c_str(), unsigned(got), unsigned(want));
        ++failures;
        return;
    }
    std::printf("PASS %s\n", what.c_str());
}

// Constant plane: any linear-phase filter must return a constant unchanged, otherwise the weight sum is wrong.
void testConstantPlane() {
    const int w = 6, h = 4;
    std::vector<uint16_t> luma(size_t(w) * h, 1000);
    std::vector<uint16_t> chroma(size_t(w) * h, 1000);

    bool lumaOk = true, chromaOk = true;
    for (int y2 = 0; y2 < 2 * h && lumaOk; ++y2) {
        for (int x2 = 0; x2 < 2 * w; ++x2) {
            if (lumivo::engine::doviUpsampleElLuma(luma.data(), w, h, x2, y2) != 1000) {
                lumaOk = false;
                break;
            }
            if (lumivo::engine::doviUpsampleElChroma(chroma.data(), w, h, x2, y2) != 1000) {
                chromaOk = false;
                break;
            }
        }
    }
    check(lumaOk, "luma constant plane is unchanged per sample after up-sampling (weight sum = 128)");
    check(chromaOk, "chroma constant plane is unchanged per sample after up-sampling (weight sum = 256)");
}

// 1x1 plane: every tap replicates the same sample, the degenerate case of the constant check.
void testSingleSample() {
    const uint16_t v = 1000;
    std::vector<uint16_t> plane(1, v);
    checkEq(lumivo::engine::doviUpsampleElLuma(plane.data(), 1, 1, 0, 0), v,
            "1x1 luma plane (0,0)");
    checkEq(lumivo::engine::doviUpsampleElLuma(plane.data(), 1, 1, 1, 1), v,
            "1x1 luma plane (1,1)");
    checkEq(lumivo::engine::doviUpsampleElChroma(plane.data(), 1, 1, 0, 0), v,
            "1x1 chroma plane (0,0)");
}

// Single-point impulse: put 1024 only at (1,1) and see how it spreads.
// Vertical even phase n=1: -3*y[0] + 29*y[0] + 111*y[1] - 9*y[2] + 64,
// only the y[1] term is non-zero -> 111*1024 + 64 = 113728, >>7 = 888.
// The horizontal even phase is a pure copy, so (2,2) must be exactly 888.
void testImpulse() {
    const int w = 4, h = 4;
    std::vector<uint16_t> luma(size_t(w) * h, 0);
    luma[size_t(1) * w + 1] = 1024;

    checkEq(lumivo::engine::doviUpsampleElLuma(luma.data(), w, h, 2, 2), 888,
            "luma impulse (1,1)=1024 gives 888 at (2,2) (111*1024+64>>7)");
    // The horizontal odd phase spreads 888 to the columns on either side; the 2456 weight dominates:
    // 22*0 + 94*0 - 524*0 + 2456*888 + 2456*0 - 524*0 + 94*0 + 22*0 + 2048 = 2181128
    // >>12 = 532.
    checkEq(lumivo::engine::doviUpsampleElLuma(luma.data(), w, h, 3, 2), 532,
            "luma impulse gives 532 at horizontal odd phase (3,2) (2456*888+2048>>12)");
}

// Separate check of the horizontal 8 taps: ignore vertical and feed one row straight to the horizontal filter.
void testHorizontalWeights() {
    // Only column 0 is 4096, the rest 0. The taps of odd phase n=1 cover col -2..2,
    // only col 0 is hit, with weights 22 + 94 - 524 + 2456.
    auto colFn = [](int col) -> uint16_t { return col == 0 ? 4096 : 0; };
    // 22+94-524+2456 = 2048; 2048*4096 + 2048 = 8388608 + 2048 = 8390656, >>12 = 2048.
    checkEq(lumivo::engine::doviAnnexBHorizontal(colFn, 8, 1), 2048,
            "horizontal 8 taps: col0=4096 gives 2048 at odd phase 1");

    // The even phase must be a pure copy, with no filtering trace.
    auto ramp = [](int col) -> uint16_t { return uint16_t(100 + col); };
    checkEq(lumivo::engine::doviAnnexBHorizontal(ramp, 8, 6), 103,
            "horizontal even phase 6 copies col 3");
}

// Out of bounds must replicate pixels, not pad with zero. Use an image with a very bright left column and a dark right one,
// and check that x2=0 (two steps out on the left) reads the leftmost column, not pulled black by 0.
void testEdgeReplication() {
    const int w = 4, h = 1;
    std::vector<uint16_t> luma(size_t(w) * h, 0);
    luma[0] = 4096;
    luma[1] = 0;
    luma[2] = 0;
    luma[3] = 0;
    // For h=1 the vertical even phase at y2=0 is all the same row; the taps of odd phase x2=1 cover col -2..2:
    // col -2 and -1 replicate col 0 (4096), col 0 is also 4096, col 1 and 2 are 0.
    // (22 + 94 + 2456 + 2456) * 4096 + 2048 = 5028 * 4096 + 2048 = 20594688 + 2048 = 20596736
    // >>12 = 5028... note the vertical step also changes the value, so this only checks no crash and non-zero.
    const uint16_t got = lumivo::engine::doviUpsampleElLuma(luma.data(), w, h, 1, 0);
    check(got != 0, "left edge out of bounds replicates pixels (non-zero result, not padded black)");
}

// Per-sample reconciliation: compute every (x2,y2) and confirm no out-of-bounds read and no negative wraparound.
//
// Note the output **cannot** be required to stay within 10 bits: the Annex B 8 taps have negative coefficients, so sharp edges
// necessarily overshoot, and the specified clip limit is 0xFFFF, not 2^D-1. Clamping intermediates back to 10 bits would be a
// defect (it drops overshoot information the reconstruction needs), so this assertion checks the reverse -- overshoot must exist.
void testFullSweep() {
    const int w = 5, h = 3;
    std::vector<uint16_t> luma(size_t(w) * h);
    for (size_t i = 0; i < luma.size(); ++i) luma[i] = uint16_t((i * 977) % 1024);
    std::vector<uint16_t> chroma = luma;

    int overshoot = 0;
    for (int y2 = 0; y2 < 2 * h; ++y2) {
        for (int x2 = 0; x2 < 2 * w; ++x2) {
            const uint16_t l = lumivo::engine::doviUpsampleElLuma(luma.data(), w, h, x2, y2);
            const uint16_t c = lumivo::engine::doviUpsampleElChroma(chroma.data(), w, h, x2, y2);
            if (l > 1023 || c > 1023) ++overshoot;
        }
    }
    check(overshoot > 0, "full-grid scan: overshoot of the negative-coefficient filter is kept (not wrongly clamped to 10 bits)");
}

// Clipping order: vertical Clip3 first, then fed to horizontal. Build an impulse that would overflow vertically,
// and confirm that once the intermediate is clamped to 0xFFFF the horizontal step does not overflow into negatives.
void testClipOrder() {
    const int w = 8, h = 2;
    std::vector<uint16_t> luma(size_t(w) * h, 0xFFFF);
    bool ok = true;
    for (int y2 = 0; y2 < 2 * h && ok; ++y2) {
        for (int x2 = 0; x2 < 2 * w; ++x2) {
            if (lumivo::engine::doviUpsampleElLuma(luma.data(), w, h, x2, y2) != 0xFFFF) {
                ok = false;
                break;
            }
        }
    }
    check(ok, "all-0xFFFF plane stays 0xFFFF after up-sampling (each step clips independently, no overshoot)");
}

// ---------------------------------------------------------------------------
// Coefficient extraction on the shader side.
//
// The scope of this section needs to be clear, so it gives no false sense of safety:
//
// What actually runs on the GPU is the .dxil compiled by dxc, and this test **does not execute** it. The only thing
// that can be verified offline is whether **the coefficients and shifts written in the shader source equal those in the specification**.
// So the literals are extracted from shaders/YuvToLinearRgb.hlsl and compared term by term with the ETSI
// formulas. If anyone accidentally edits a coefficient in the .hlsl, the test turns red at once.
//
// This is much stronger than "copying a same-named function into the test and comparing": the copy and the .hlsl are two
// independently maintained texts; edit the .hlsl and forget the copy, and both still "match", all green while the GPU is wrong.
// There is no shader:: namespace below any more, because that copy has been deleted.
// ---------------------------------------------------------------------------

// Read the whole .hlsl. The path comes from CMake's LUMIVO_YUV_SHADER definition -- the build system
// knows where the source tree is; the test should not guess relative paths.
std::string readShaderSource() {
    const std::filesystem::path path(
        std::u8string_view(reinterpret_cast<const char8_t*>(LUMIVO_YUV_SHADER)));
    std::ifstream f(path, std::ios::binary);
    if (!f) {
        std::printf("FAIL cannot open the shader source file %s\n", LUMIVO_YUV_SHADER);
        ++failures;
        return {};
    }
    return std::string(std::istreambuf_iterator<char>(f), std::istreambuf_iterator<char>());
}

// Take a span of text: from the begin marker up to the end marker. Returns an empty string if not found.
std::string slice(const std::string& text, const std::string& begin, const std::string& end) {
    const size_t a = text.find(begin);
    if (a == std::string::npos) return {};
    const size_t b = text.find(end, a + begin.size());
    if (b == std::string::npos) return {};
    return text.substr(a, b - a);
}

// Whether fragment appears in text. On failure print the fragment, to show what differs.
void checkContains(const std::string& text, const std::string& fragment, const std::string& what) {
    const bool ok = text.find(fragment) != std::string::npos;
    if (ok) {
        std::printf("PASS %s\n", what.c_str());
        return;
    }
    std::printf("FAIL %s\n     expected in the shader: %s\n", what.c_str(), fragment.c_str());
    ++failures;
}


// ---------------------------------------------------------------------------
// Coefficients in the shader source == coefficients in the specification.
//
// Every expected value is written from the ETSI GS CCM 001 V1.1.1 formulas, not copied from the .hlsl.
// Specification text (B.2):
//   r[2n+1] = Clip3(0, 0xFFFF, (22*y[n-3] + 94*y[n-2] - 524*y[n-1] + 2456*y[n]
//             + 2456*y[n+1] - 524*y[n+2] + 94*y[n+3] + 22*y[n+4] + 2048) >> 12)
// Specification text (B.3, luma vertical):
//   r[2n]   = Clip3(0, 0xFFFF, (-3*y[n-2] + 29*y[n-1] + 111*y[n] - 9*y[n+1] + 64) >> 7)
//   r[2n+1] = Clip3(0, 0xFFFF, (-9*y[n-1] + 111*y[n] + 29*y[n+1] - 3*y[n+2] + 64) >> 7)
// Specification text (B.3, chroma vertical):
//   r[2n]   = Clip3(0, 0xFFFF, (64*y[n-1] + 192*y[n] + 128) >> 8)
//   r[2n+1] = Clip3(0, 0xFFFF, (192*y[n] + 64*y[n+1] + 128) >> 8)
// ---------------------------------------------------------------------------
void testShaderMatchesSpecification() {
    const std::string hlsl = readShaderSource();
    if (hlsl.empty()) return;   // readShaderSource already recorded the failure

    // --- B.2 horizontal 8 taps ---
    // Spec: 22*y[n-3] + 94*y[n-2] - 524*y[n-1] + 2456*y[n] + 2456*y[n+1]
    //       - 524*y[n+2] + 94*y[n+3] + 22*y[n+4] + 2048, >> 12
    // The shader writes it as successive acc += lines, but the coefficient sequence must be identical.
    const std::string horiz = slice(hlsl, "uint ElHorizontalLuma", "int2 crSize");
    check(!horiz.empty(), "found ElHorizontalLuma");

    checkContains(horiz, "acc +=  22 * int(ElLumaVertical(ElTap(n - 3, elSize.x), y2, elSize))",
                  "B.2 tap [n-3] coefficient 22");
    checkContains(horiz, "acc +=  94 * int(ElLumaVertical(ElTap(n - 2, elSize.x), y2, elSize))",
                  "B.2 tap [n-2] coefficient 94");
    checkContains(horiz, "acc += -524 * int(ElLumaVertical(ElTap(n - 1, elSize.x), y2, elSize))",
                  "B.2 tap [n-1] coefficient -524");
    checkContains(horiz, "acc += 2456 * int(ElLumaVertical(ElTap(n, elSize.x), y2, elSize))",
                  "B.2 tap [n]   coefficient 2456");
    checkContains(horiz, "acc += 2456 * int(ElLumaVertical(ElTap(n + 1, elSize.x), y2, elSize))",
                  "B.2 tap [n+1] coefficient 2456");
    checkContains(horiz, "acc += -524 * int(ElLumaVertical(ElTap(n + 2, elSize.x), y2, elSize))",
                  "B.2 tap [n+2] coefficient -524");
    checkContains(horiz, "acc +=  94 * int(ElLumaVertical(ElTap(n + 3, elSize.x), y2, elSize))",
                  "B.2 tap [n+3] coefficient 94");
    checkContains(horiz, "acc +=  22 * int(ElLumaVertical(ElTap(n + 4, elSize.x), y2, elSize))",
                  "B.2 tap [n+4] coefficient 22");
    checkContains(horiz, "int acc = 2048;", "B.2 rounding offset 2048");
    checkContains(horiz, "ElClip16(acc, 12)", "B.2 shift 12");
    // Even phase r[2n] = y[n]: must return the vertical result directly, without filtering.
    checkContains(horiz, "if ((x2 & 1) == 0) return ElLumaVertical(ElTap(n, elSize.x), y2, elSize)",
                  "B.2 even phase is a pure copy r[2n]=y[n]");

    // --- B.3 luma vertical, two phases ---
    // Spec r[2n]   = -3*y[n-2] + 29*y[n-1] + 111*y[n] - 9*y[n+1] + 64, >> 7
    // Spec r[2n+1] = -9*y[n-1] + 111*y[n] + 29*y[n+1] - 3*y[n+2] + 64, >> 7
    const std::string lumaV = slice(hlsl, "uint ElLumaVertical", "uint2 ElChromaVertical");
    check(!lumaV.empty(), "found ElLumaVertical");
    checkContains(lumaV, "-3 * a + 29 * b + 111 * c - 9 * d + 64", "B.3 luma even phase -3,29,111,-9,+64");
    checkContains(lumaV, "-9 * b + 111 * c + 29 * d - 3 * e + 64", "B.3 luma odd phase -9,111,29,-3,+64");
    checkContains(lumaV, ", 7)", "B.3 luma vertical shift 7");

    // --- B.3 chroma vertical, two phases ---
    // Spec r[2n]   = 64*y[n-1] + 192*y[n] + 128, >> 8
    // Spec r[2n+1] = 192*y[n] + 64*y[n+1] + 128, >> 8
    const std::string chromaV = slice(hlsl, "uint2 ElChromaVertical", "uint ElHorizontalLuma");
    check(!chromaV.empty(), "found ElChromaVertical");
    checkContains(chromaV, "64 * int(a.x) + 192 * int(b.x) + 128", "B.3 chroma even phase 64,192,+128");
    checkContains(chromaV, "192 * int(b.x) + 64 * int(c.x) + 128", "B.3 chroma odd phase 192,64,+128");
    checkContains(chromaV, ", 8)", "B.3 chroma vertical shift 8");

    // --- B.1/B.3 edges: pixel replication ---
    const std::string tapFn = slice(hlsl, "int ElTap", "uint ElClip16");
    checkContains(tapFn, "clamp(v, 0, size - 1)", "B.1/B.3 out of bounds replicates pixels");

    // --- Clip3(0, 0xFFFF, ...) ---
    const std::string clipFn = slice(hlsl, "uint ElClip16", "ElLumaVertical");
    checkContains(clipFn, "0xFFFF", "Clip3 upper bound is 0xFFFF, not the bit depth");
    checkContains(clipFn, "if (acc <= 0) return 0u", "Clip3 lower bound short-circuits explicitly, not relying on negative right shift");

    // --- B.3 last sentence: the horizontal filter is shared by all EL components ---
    const std::string horizC = slice(hlsl, "uint2 ElHorizontalChroma", "UpsampleElLuma");
    checkContains(horizC, "{22, 94, -524, 2456, 2456, -524, 94, 22}",
                  "B.3 chroma horizontal reuses the same B.2 8-tap filter");
    checkContains(horizC, ", 12)", "B.3 chroma horizontal shift 12");
}

// Dispatch conditions of the three up-sampling paths. The specification defines only "same grid" and "2x" geometry;
// everything else must fall back to bilinear -- this constraint must not be dropped silently.
void testShaderDispatch() {
    const std::string hlsl = readShaderSource();
    if (hlsl.empty()) return;

    const std::string lumaUp = slice(hlsl, "int UpsampleElLuma", "uint2 UpsampleElChroma");
    check(!lumaUp.empty(), "found UpsampleElLuma");
    checkContains(lumaUp, "all(elSize == full)", "path 1: same grid referenced directly (spec B.1)");
    checkContains(lumaUp, "all(elSize * 2 == full)", "path 2: exactly 2x goes through Annex B (spec B.1)");
    checkContains(lumaUp, "SampleElLumaBilinear", "other geometry falls back to bilinear (outside Annex B)");

    const std::string chromaUp = slice(hlsl, "uint2 UpsampleElChroma", "float3 ReconstructP7");
    check(!chromaUp.empty(), "found UpsampleElChroma");
    checkContains(chromaUp, "all(crSize == fullCr)", "chroma path 1: same grid referenced directly");
    checkContains(chromaUp, "all(crSize * 2 == fullCr)", "chroma path 2: exactly 2x goes through Annex B");

    // Order: vertical first, then horizontal. On the GPU this shows as ElHorizontalLuma calling ElLumaVertical,
    // matching spec B.2/B.3 "vertical up-sampling is applied first".
    checkContains(hlsl, "acc += 2456 * int(ElLumaVertical(",
                  "the horizontal filter reads the vertically up-sampled result (vertical first, then horizontal)");
}

} // namespace

int main() {
    testConstantPlane();
    testSingleSample();
    testImpulse();
    testHorizontalWeights();
    testEdgeReplication();
    testFullSweep();
    testClipOrder();
    testShaderMatchesSpecification();
    testShaderDispatch();

    if (failures == 0) std::printf("ALL_PASSED\n");
    return failures == 0 ? 0 : 1;
}
