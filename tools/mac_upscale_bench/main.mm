// lumivo_mac_upscale_bench: checks and measures the macOS upscaling engines on
// the Mac it runs on.
//
//   lumivo_mac_upscale_bench [--json out.json] [--frames N] [--quick]
//
// 1. Correctness: the Metal kernels against a CPU reference of the same
//    filters, flat-field stability with full sharpening, MetalFX sanity
//    (PSNR against Lanczos), fallbacks and size guards. Exit code 1 on any
//    failure.
// 2. Benchmark: GPU time per frame (MTLCommandBuffer GPUStart/EndTime) for
//    each available backend at the target resolutions. Numbers are what this
//    machine measured; the report names the chip and macOS version.
#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

#include "mac/MacHardware.h"
#include "mac/MacUpscaler.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

using namespace lumivo::mac;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    std::printf("%s  %s\n", ok ? "PASS" : "FAIL", what.c_str());
    if (!ok) ++failures;
}

// RGBA8 test picture: zone plate, hard diagonal edges, colour ramps and a
// fine checker, so smoothing, ringing and channel order all show up.
std::vector<uint8_t> makePattern(int w, int h) {
    std::vector<uint8_t> rgba(size_t(w) * h * 4);
    for (int y = 0; y < h; ++y) {
        for (int x = 0; x < w; ++x) {
            const float u = float(x) / w, v = float(y) / h;
            const float dx = u - 0.5f, dy = v - 0.5f;
            float zone = 0.5f + 0.5f * std::cos(220.0f * (dx * dx + dy * dy));
            const bool edge = ((x + 2 * y) / 37) % 2 == 0;
            const bool checker = ((x / 3) + (y / 3)) % 2 == 0;
            float r, g, b;
            if (u < 0.33f) { r = zone; g = zone; b = zone; }
            else if (u < 0.66f) { r = edge ? 0.9f : 0.1f; g = v; b = checker ? 0.8f : 0.2f; }
            else { r = u; g = 1.0f - v; b = edge ? 0.7f : 0.3f; }
            uint8_t* p = &rgba[(size_t(y) * w + x) * 4];
            p[0] = uint8_t(std::lround(r * 255)); p[1] = uint8_t(std::lround(g * 255));
            p[2] = uint8_t(std::lround(b * 255)); p[3] = 255;
        }
    }
    return rgba;
}

// Input textures are BGRA, like the CVPixelBuffers capture and playback deliver.
id<MTLTexture> makeInput(id<MTLDevice> device, const std::vector<uint8_t>& rgba, int w, int h) {
    MTLTextureDescriptor* desc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                                                   width:NSUInteger(w) height:NSUInteger(h) mipmapped:NO];
    desc.usage = MTLTextureUsageShaderRead;
    desc.storageMode = MTLStorageModeShared;
    id<MTLTexture> texture = [device newTextureWithDescriptor:desc];
    std::vector<uint8_t> bgra(rgba.size());
    for (size_t i = 0; i < rgba.size(); i += 4) {
        bgra[i] = rgba[i + 2]; bgra[i + 1] = rgba[i + 1]; bgra[i + 2] = rgba[i]; bgra[i + 3] = rgba[i + 3];
    }
    [texture replaceRegion:MTLRegionMake2D(0, 0, NSUInteger(w), NSUInteger(h)) mipmapLevel:0
                 withBytes:bgra.data() bytesPerRow:NSUInteger(w) * 4];
    return texture;
}

std::vector<uint8_t> readback(id<MTLDevice> device, id<MTLCommandQueue> queue, id<MTLTexture> texture) {
    const NSUInteger rowBytes = texture.width * 4;
    id<MTLBuffer> buffer = [device newBufferWithLength:rowBytes * texture.height options:MTLResourceStorageModeShared];
    id<MTLCommandBuffer> cb = [queue commandBuffer];
    id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
    [blit copyFromTexture:texture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0)
               sourceSize:MTLSizeMake(texture.width, texture.height, 1) toBuffer:buffer destinationOffset:0
      destinationBytesPerRow:rowBytes destinationBytesPerImage:rowBytes * texture.height];
    [blit endEncoding];
    [cb commit];
    [cb waitUntilCompleted];
    const auto* bytes = static_cast<const uint8_t*>(buffer.contents);
    return std::vector<uint8_t>(bytes, bytes + rowBytes * texture.height);
}

// CPU copy of scaleKernel (MetalUpscaler.mm), in double precision.
double lanczos(double x, double a) {
    x = std::fabs(x);
    if (x < 1e-5) return 1.0;
    if (x >= a) return 0.0;
    const double px = M_PI * x;
    return a * std::sin(px) * std::sin(px / a) / (px * px);
}
double cubic(double x) {
    x = std::fabs(x);
    if (x < 1) return (1.5 * x - 2.5) * x * x + 1;
    if (x < 2) return ((-0.5 * x + 2.5) * x - 4) * x + 2;
    return 0;
}
std::vector<uint8_t> referenceScale(const std::vector<uint8_t>& src, int sw, int sh, int dw, int dh, int mode) {
    std::vector<uint8_t> out(size_t(dw) * dh * 4);
    const int radius = mode == 2 ? 3 : 2;
    for (int y = 0; y < dh; ++y) {
        for (int x = 0; x < dw; ++x) {
            const double sx = (x + 0.5) * double(sw) / dw - 0.5, sy = (y + 0.5) * double(sh) / dh - 0.5;
            const int bx = int(std::floor(sx)), by = int(std::floor(sy));
            const double fx = sx - bx, fy = sy - by;
            double sum[4] = {}, wsum = 0, lo[4] = {1e9, 1e9, 1e9, 1e9}, hi[4] = {-1e9, -1e9, -1e9, -1e9};
            for (int j = 1 - radius; j <= radius; ++j) {
                const double wy = mode == 0 ? cubic(j - fy) : lanczos(j - fy, radius);
                for (int i = 1 - radius; i <= radius; ++i) {
                    const double wx = mode == 0 ? cubic(i - fx) : lanczos(i - fx, radius);
                    const int cx = std::clamp(bx + i, 0, sw - 1), cy = std::clamp(by + j, 0, sh - 1);
                    const uint8_t* p = &src[(size_t(cy) * sw + cx) * 4];
                    for (int c = 0; c < 4; ++c) {
                        const double s = p[c] / 255.0;
                        sum[c] += s * wx * wy;
                        if (i >= 0 && i <= 1 && j >= 0 && j <= 1) { lo[c] = std::min(lo[c], s); hi[c] = std::max(hi[c], s); }
                    }
                    wsum += wx * wy;
                }
            }
            for (int c = 0; c < 4; ++c) {
                double v = sum[c] / std::max(wsum, 1e-6);
                if (mode == 2) v = std::clamp(v, lo[c], hi[c]);
                out[(size_t(y) * dw + x) * 4 + c] = uint8_t(std::lround(std::clamp(v, 0.0, 1.0) * 255));
            }
        }
    }
    return out;
}

int maxDiff(const std::vector<uint8_t>& a, const std::vector<uint8_t>& b) {
    int worst = 0;
    for (size_t i = 0; i < std::min(a.size(), b.size()); ++i) worst = std::max(worst, std::abs(int(a[i]) - int(b[i])));
    return a.size() == b.size() ? worst : 255;
}

double psnrRgb(const std::vector<uint8_t>& a, const std::vector<uint8_t>& b) {
    double se = 0; size_t n = 0;
    for (size_t i = 0; i < std::min(a.size(), b.size()); ++i) {
        if (i % 4 == 3) continue;
        const double d = double(a[i]) - double(b[i]);
        se += d * d; ++n;
    }
    const double mse = se / std::max<size_t>(n, 1);
    return mse <= 0 ? 99.0 : 10.0 * std::log10(255.0 * 255.0 / mse);
}

bool run(Upscaler& upscaler, id<MTLCommandQueue> queue, id<MTLTexture> in, id<MTLTexture> out, double* gpuMs = nullptr) {
    id<MTLCommandBuffer> cb = [queue commandBuffer];
    if (!upscaler.encode(cb, in, out)) return false;
    [cb commit];
    [cb waitUntilCompleted];
    if (cb.status != MTLCommandBufferStatusCompleted) return false;
    // Plus time outside the command buffer (Core ML on the Neural Engine).
    if (gpuMs) *gpuMs = (cb.GPUEndTime - cb.GPUStartTime) * 1000.0 + upscaler.lastExtraMs();
    return true;
}

// Writes a short H.264 test clip with VideoToolbox (AVAssetWriter): moving
// bars and a zone plate, so the app's end-to-end smoke test has real input.
bool writeTestVideo(const std::string& path, int w, int h, int fps, int seconds) {
    NSURL* url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:path.c_str()]];
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    NSError* error = nil;
    AVAssetWriter* writer = [AVAssetWriter assetWriterWithURL:url fileType:AVFileTypeMPEG4 error:&error];
    if (!writer) return false;
    AVAssetWriterInput* input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: AVVideoCodecTypeH264, AVVideoWidthKey: @(w), AVVideoHeightKey: @(h)}];
    input.expectsMediaDataInRealTime = NO;
    AVAssetWriterInputPixelBufferAdaptor* adaptor = [AVAssetWriterInputPixelBufferAdaptor
        assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input sourcePixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA), (id)kCVPixelBufferWidthKey: @(w),
            (id)kCVPixelBufferHeightKey: @(h)}];
    [writer addInput:input];
    if (![writer startWriting]) return false;
    [writer startSessionAtSourceTime:kCMTimeZero];
    const auto base = makePattern(w, h);
    for (int f = 0; f < fps * seconds; ++f) {
        while (!input.readyForMoreMediaData) [NSThread sleepForTimeInterval:0.002];
        CVPixelBufferRef buffer = nullptr;
        if (CVPixelBufferPoolCreatePixelBuffer(nullptr, adaptor.pixelBufferPool, &buffer) != kCVReturnSuccess) return false;
        CVPixelBufferLockBaseAddress(buffer, 0);
        auto* dst = static_cast<uint8_t*>(CVPixelBufferGetBaseAddress(buffer));
        const size_t stride = CVPixelBufferGetBytesPerRow(buffer);
        const int shift = (f * 4) % w;
        for (int y = 0; y < h; ++y) {
            for (int x = 0; x < w; ++x) {
                const uint8_t* p = &base[(size_t(y) * w + (x + shift) % w) * 4];
                uint8_t* q = dst + y * stride + x * 4;
                q[0] = p[2]; q[1] = p[1]; q[2] = p[0]; q[3] = 255;
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, 0);
        const bool ok = [adaptor appendPixelBuffer:buffer withPresentationTime:CMTimeMake(f, fps)];
        CVPixelBufferRelease(buffer);
        if (!ok) return false;
    }
    [input markAsFinished];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    return writer.status == AVAssetWriterStatusCompleted;
}

struct Combo { const char* name; int inW, inH, outW, outH; };
struct Config { const char* name; Backend backend; Quality quality; };

} // namespace

int main(int argc, char** argv) {
    @autoreleasepool {
        std::string jsonPath;
        int frames = 200;
        for (int i = 1; i < argc; ++i) {
            if (!std::strcmp(argv[i], "--json") && i + 1 < argc) jsonPath = argv[++i];
            else if (!std::strcmp(argv[i], "--frames") && i + 1 < argc) frames = std::max(10, std::atoi(argv[++i]));
            else if (!std::strcmp(argv[i], "--quick")) frames = 30;
            else if (!std::strcmp(argv[i], "--write-test-video") && i + 1 < argc) {
                const bool ok = writeTestVideo(argv[i + 1], 1280, 720, 60, 6);
                std::printf("%s  H.264 1280x720 60 fps test clip written with VideoToolbox: %s\n", ok ? "PASS" : "FAIL", argv[i + 1]);
                return ok ? 0 : 1;
            }
        }
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (!device) {
            std::printf("FAIL  no Metal device\n");
            return 1;
        }
        id<MTLCommandQueue> queue = [device newCommandQueue];
        const MacHardware hw = detectHardware(device);
        std::printf("Hardware: %s\n\n", hw.toJson().c_str());

        // --- correctness --------------------------------------------------
        std::string error;
        auto pattern = makePattern(160, 90);
        id<MTLTexture> small = makeInput(device, pattern, 160, 90);
        const Quality qualities[] = {Quality::Performance, Quality::Balanced, Quality::Quality};
        for (int mode = 0; mode < 3; ++mode) {
            auto metal = makeMetalUpscaler(device, qualities[mode], 0.0f, &error);
            check(metal != nullptr, std::string("Metal ") + qualityName(qualities[mode]) + " builds " + error);
            if (!metal) continue;
            for (auto [dw, dh] : {std::pair{240, 135}, std::pair{320, 180}, std::pair{640, 360}}) {
                id<MTLTexture> out = makeOutputTexture(device, dw, dh);
                const bool ok = run(*metal, queue, small, out);
                const int diff = ok ? maxDiff(readback(device, queue, out), referenceScale(pattern, 160, 90, dw, dh, mode)) : 255;
                check(ok && diff <= 2, std::string("Metal ") + qualityName(qualities[mode]) + " 160x90 -> " + std::to_string(dw) + "x"
                      + std::to_string(dh) + " matches the CPU reference (max diff " + std::to_string(diff) + "/255)");
            }
        }

        // Flat grey must stay flat through every engine at full sharpening.
        {
            std::vector<uint8_t> grey(size_t(64) * 36 * 4, 128);
            for (size_t i = 3; i < grey.size(); i += 4) grey[i] = 255; // opaque, like video
            id<MTLTexture> flat = makeInput(device, grey, 64, 36);
            for (Backend b : {Backend::Metal, Backend::MetalFX}) {
                for (Quality q : qualities) {
                    UpscaleSettings s{b, q, 1.0f};
                    std::string note;
                    auto up = makeUpscaler(device, s, 64, 36, 128, 72, MTLPixelFormatBGRA8Unorm, &note);
                    id<MTLTexture> out = makeOutputTexture(device, 128, 72);
                    const bool ok = up && run(*up, queue, flat, out);
                    int worst = 255;
                    if (ok) {
                        worst = 0;
                        const auto px = readback(device, queue, out);
                        for (size_t i = 0; i < px.size(); ++i) worst = std::max(worst, std::abs(int(px[i]) - (i % 4 == 3 ? 255 : 128)));
                    }
                    check(ok && worst <= 1, std::string("flat grey stays flat: ") + (up ? up->description() : backendName(b))
                          + " (max deviation " + std::to_string(worst) + ")");
                    if (b == Backend::MetalFX) break; // quality does not change MetalFX
                }
            }
        }

        // Fallbacks and guards.
        {
            std::string note;
            if (coreMlAvailable()) {
                // The AI path end to end: Metal resample in, Real-ESRGAN, Metal resample out.
                auto px = makePattern(1280, 720);
                id<MTLTexture> in = makeInput(device, px, 1280, 720);
                auto ai = makeUpscaler(device, {Backend::CoreML, Quality::Balanced, 0.0f}, 1280, 720, 2560, 1440,
                                       MTLPixelFormatBGRA8Unorm, &note);
                check(ai && ai->backend() == Backend::CoreML, "Core ML AI loads: " + (ai ? ai->description() : note));
                auto lz = makeMetalUpscaler(device, Quality::Balanced, 0.0f, &error);
                id<MTLTexture> a = makeOutputTexture(device, 2560, 1440), b = makeOutputTexture(device, 2560, 1440);
                const bool ok = ai && ai->backend() == Backend::CoreML && lz && run(*ai, queue, in, a) && run(*lz, queue, in, b);
                const auto aiPixels = ok ? readback(device, queue, a) : std::vector<uint8_t>();
                const double psnr = ok ? psnrRgb(aiPixels, readback(device, queue, b)) : 0;
                // Mean per channel: a red/blue swap or a blank output shows up here
                // even where PSNR is forgiving.
                double mean[3] = {0, 0, 0}, ref[3] = {0, 0, 0};
                for (size_t i = 0; ok && i < aiPixels.size(); i += 4)
                    for (int c = 0; c < 3; ++c) mean[c] += aiPixels[i + c];
                for (size_t i = 0; i < px.size(); i += 4)
                    for (int c = 0; c < 3; ++c) ref[c] += px[i + c];
                double worst = 0;
                for (int c = 0; ok && c < 3; ++c)
                    worst = std::max(worst, std::abs(mean[c] / (aiPixels.size() / 4) - ref[c] / (px.size() / 4)));
                char text[200];
                std::snprintf(text, sizeof(text),
                              "Core ML AI 720p -> 1440p shows the same picture (PSNR %.1f dB vs Lanczos-2, need >= 17; "
                              "colour shift %.1f/255, need <= 8)", psnr, worst);
                check(ok && psnr >= 17.0 && worst <= 8.0, text);
            } else {
                auto coreml = makeUpscaler(device, {Backend::CoreML, Quality::Balanced, 0.3f}, 1280, 720, 1920, 1080,
                                           MTLPixelFormatBGRA8Unorm, &note);
                check(coreml && coreml->backend() == Backend::Metal && !note.empty(),
                      "Core ML without its model falls back to Metal and says so: " + note);
                std::printf("SKIP  No Core ML model in this build: the AI checks did not run\n");
            }
            note.clear();
            auto automatic = makeUpscaler(device, {Backend::Automatic, Quality::Balanced, 0.3f}, 1280, 720, 1920, 1080,
                                          MTLPixelFormatBGRA8Unorm, &note);
            check(automatic && automatic->backend() == (hw.metalFx ? Backend::MetalFX : Backend::Metal),
                  std::string("Automatic picks ") + (automatic ? automatic->description() : "nothing"));
        }

        if (hw.metalFx) {
            auto big = makePattern(1920, 1080);
            id<MTLTexture> in = makeInput(device, big, 1920, 1080);
            auto fx = makeMetalFxUpscaler(device, 1920, 1080, 2560, 1440, MTLPixelFormatBGRA8Unorm, 0.0f, &error);
            auto lz = makeMetalUpscaler(device, Quality::Balanced, 0.0f, &error);
            id<MTLTexture> a = makeOutputTexture(device, 2560, 1440), b = makeOutputTexture(device, 2560, 1440);
            const bool ok = fx && lz && run(*fx, queue, in, a) && run(*lz, queue, in, b);
            const double psnr = ok ? psnrRgb(readback(device, queue, a), readback(device, queue, b)) : 0;
            char text[160];
            // A sanity check that MetalFX produced the same picture (a blank, shifted or
            // channel-swapped result scores far below 15 dB). The zone plate is harsh on
            // purpose, so two good scalers legitimately differ there.
            std::snprintf(text, sizeof(text), "MetalFX 1080p -> 1440p shows the same picture as Lanczos-2 (PSNR %.1f dB, need >= 20)", psnr);
            check(ok && psnr >= 20.0, text);
            id<MTLTexture> wrongSize = makeOutputTexture(device, 1920, 1080);
            id<MTLCommandBuffer> cb = [queue commandBuffer];
            check(fx && !fx->encode(cb, in, wrongSize), "MetalFX refuses an output size it was not built for");
        } else {
            std::printf("SKIP  MetalFX is not supported on this GPU: its checks did not run\n");
        }

        // --- benchmark ----------------------------------------------------
        const Combo combos[] = {
            {"720p -> 1080p", 1280, 720, 1920, 1080}, {"720p -> 1440p", 1280, 720, 2560, 1440},
            {"1080p -> 1440p", 1920, 1080, 2560, 1440}, {"1080p -> 4K", 1920, 1080, 3840, 2160},
            {"1440p -> 4K", 2560, 1440, 3840, 2160}};
        const Config configs[] = {
            {"MetalFX", Backend::MetalFX, Quality::Balanced}, {"Metal Performance", Backend::Metal, Quality::Performance},
            {"Metal Balanced", Backend::Metal, Quality::Balanced}, {"Metal Quality", Backend::Metal, Quality::Quality}};
        std::ostringstream json, table;
        json << "{\"hardware\":" << hw.toJson() << ",\"framesPerCase\":" << frames << ",\"sharpness\":0.35,\"results\":[";
        table << "| Input -> output | Engine | GPU ms median | GPU ms p95 | GPU-only fps |\n|---|---|---|---|---|\n";
        bool firstResult = true;
        for (const Combo& combo : combos) {
            auto px = makePattern(combo.inW, combo.inH);
            id<MTLTexture> in = makeInput(device, px, combo.inW, combo.inH);
            id<MTLTexture> out = makeOutputTexture(device, combo.outW, combo.outH);
            for (const Config& config : configs) {
                if (config.backend == Backend::MetalFX && !hw.metalFx) continue;
                std::string note;
                auto up = config.backend == Backend::MetalFX
                    ? makeMetalFxUpscaler(device, combo.inW, combo.inH, combo.outW, combo.outH, MTLPixelFormatBGRA8Unorm, 0.35f, &note)
                    : makeMetalUpscaler(device, config.quality, 0.35f, &note);
                if (!up) { check(false, std::string(config.name) + " " + combo.name + ": " + note); continue; }
                std::vector<double> times;
                bool ok = true;
                for (int i = 0; i < 15 + frames && ok; ++i) {
                    double ms = 0;
                    ok = run(*up, queue, in, out, &ms);
                    if (i >= 15) times.push_back(ms);
                }
                if (!ok || times.empty()) { check(false, std::string(config.name) + " " + combo.name + " ran"); continue; }
                std::sort(times.begin(), times.end());
                const double median = times[times.size() / 2];
                const double p95 = times[std::min(times.size() - 1, size_t(times.size() * 0.95))];
                char row[256];
                std::snprintf(row, sizeof(row), "| %s | %s | %.3f | %.3f | %.0f |\n", combo.name, up->description().c_str(),
                              median, p95, median > 0 ? 1000.0 / median : 0.0);
                table << row;
                json << (firstResult ? "" : ",") << "{\"case\":\"" << combo.name << "\",\"engine\":\"" << config.name
                     << "\",\"medianMs\":" << median << ",\"p95Ms\":" << p95 << "}";
                firstResult = false;
            }
        }
        // Core ML AI: whole-frame time (GPU resamples + Neural Engine), fewer frames.
        if (coreMlAvailable()) {
            table << "\nCore ML AI (time per frame including the Neural Engine):\n\n"
                  << "| Input -> output | Engine | ms median | ms p95 | fps |\n|---|---|---|---|---|\n";
            const Combo aiCombos[] = {{"720p -> 1440p", 1280, 720, 2560, 1440}, {"1080p -> 4K", 1920, 1080, 3840, 2160}};
            const Quality aiQualities[] = {Quality::Performance, Quality::Balanced, Quality::Quality, Quality::Ultra};
            for (const Combo& combo : aiCombos) {
                auto px = makePattern(combo.inW, combo.inH);
                id<MTLTexture> in = makeInput(device, px, combo.inW, combo.inH);
                id<MTLTexture> out = makeOutputTexture(device, combo.outW, combo.outH);
                for (Quality quality : aiQualities) {
                    std::string note;
                    auto up = makeCoreMlUpscaler(device, quality, combo.inW, combo.inH, combo.outW, combo.outH, &note);
                    if (!up) { check(false, std::string("Core ML ") + combo.name + ": " + note); continue; }
                    std::vector<double> times;
                    bool ok = true;
                    const int count = std::min(frames, 15);
                    for (int i = 0; i < 3 + count && ok; ++i) {
                        double ms = 0;
                        ok = run(*up, queue, in, out, &ms);
                        if (i >= 3) times.push_back(ms);
                    }
                    if (!ok || times.empty()) { check(false, std::string("Core ML ") + combo.name + " ran"); continue; }
                    std::sort(times.begin(), times.end());
                    const double median = times[times.size() / 2];
                    const double p95 = times[std::min(times.size() - 1, size_t(times.size() * 0.95))];
                    char row[256];
                    std::snprintf(row, sizeof(row), "| %s | %s %s | %.1f | %.1f | %.1f |\n", combo.name,
                                  up->description().c_str(), qualityName(quality), median, p95, median > 0 ? 1000.0 / median : 0.0);
                    table << row;
                    json << ",{\"case\":\"" << combo.name << "\",\"engine\":\"Core ML " << qualityName(quality)
                         << "\",\"medianMs\":" << median << ",\"p95Ms\":" << p95 << "}";
                }
            }
        }
        json << "],\"thermalAfter\":\"" << thermalStateNow() << "\",\"failures\":" << failures << "}";

        std::printf("\nMeasured on %s (%s), macOS %s. GPU time only: decode, capture and display are not included.\n\n%s\n",
                    hw.chip.c_str(), hw.gpu.c_str(), hw.osVersion.c_str(), table.str().c_str());
        if (!jsonPath.empty()) std::ofstream(jsonPath) << json.str() << "\n";
        std::printf("%s: %d failure(s)\n", failures ? "FAILED" : "OK", failures);
        return failures ? 1 : 0;
    }
}
