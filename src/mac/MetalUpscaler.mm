// Metal compute upscaler (the "Metal — Balanced" engine) and the adaptive
// sharpening pass shared with MetalFX. Kernels are compiled from source at
// startup, so the app needs no offline metallib step and no Xcode.
#import <Metal/Metal.h>
#include "MacUpscaler.h"
#include "MetalKernels.h"

#include <algorithm>
#include <cstdio>

namespace lumivo::mac {

const char* backendName(Backend backend) {
    switch (backend) {
    case Backend::Automatic: return "Automatic";
    case Backend::MetalFX: return "MetalFX";
    case Backend::Metal: return "Metal";
    case Backend::CoreML: return "Core ML AI";
    }
    return "?";
}

const char* qualityName(Quality quality) {
    switch (quality) {
    case Quality::Performance: return "Performance";
    case Quality::Balanced: return "Balanced";
    case Quality::Quality: return "Quality";
    case Quality::Ultra: return "Ultra Quality";
    }
    return "?";
}

static const char* kKernelSource = R"msl(
#include <metal_stdlib>
using namespace metal;

struct ScaleParams {
    float2 inSize;
    float2 outSize;
    float unused;
    uint mode; // 0 Catmull-Rom, 1 Lanczos-2, 2 Lanczos-3 + anti-ringing, 3 bilinear
};

inline float triangleWeight(float x) { return max(0.0f, 1.0f - fabs(x)); }

inline float lanczosWeight(float x, float a) {
    x = fabs(x);
    if (x < 1e-5f) return 1.0f;
    if (x >= a) return 0.0f;
    const float px = M_PI_F * x;
    return a * sin(px) * sin(px / a) / (px * px);
}

inline float cubicWeight(float x) {
    x = fabs(x);
    if (x < 1.0f) return (1.5f * x - 2.5f) * x * x + 1.0f;
    if (x < 2.0f) return ((-0.5f * x + 2.5f) * x - 4.0f) * x + 2.0f;
    return 0.0f;
}

kernel void scaleKernel(texture2d<float, access::read> src [[texture(0)]],
                        texture2d<float, access::write> dst [[texture(1)]],
                        constant ScaleParams& p [[buffer(0)]],
                        uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= dst.get_width() || gid.y >= dst.get_height()) return;
    const float2 srcPos = (float2(gid) + 0.5f) * (p.inSize / p.outSize) - 0.5f;
    const int2 base = int2(floor(srcPos));
    const float2 f = srcPos - float2(base);
    const int radius = p.mode == 2 ? 3 : p.mode == 3 ? 1 : 2;
    const float a = float(radius);
    const int2 maxCoord = int2(p.inSize) - 1;
    float4 sum = 0.0f;
    float weightSum = 0.0f;
    float4 lo = float4(1e9f), hi = float4(-1e9f);
    for (int j = 1 - radius; j <= radius; ++j) {
        const float dy = float(j) - f.y;
        const float wy = p.mode == 0 ? cubicWeight(dy) : p.mode == 3 ? triangleWeight(dy) : lanczosWeight(dy, a);
        for (int i = 1 - radius; i <= radius; ++i) {
            const float dx = float(i) - f.x;
            const float wx = p.mode == 0 ? cubicWeight(dx) : p.mode == 3 ? triangleWeight(dx) : lanczosWeight(dx, a);
            const int2 c = clamp(base + int2(i, j), int2(0), maxCoord);
            const float4 s = src.read(uint2(c));
            sum += s * (wx * wy);
            weightSum += wx * wy;
            if (i >= 0 && i <= 1 && j >= 0 && j <= 1) { lo = min(lo, s); hi = max(hi, s); }
        }
    }
    float4 result = sum / max(weightSum, 1e-6f);
    // Lanczos-3 rings on hard edges; keep it inside the four nearest texels.
    if (p.mode == 2) result = clamp(result, lo, hi);
    dst.write(saturate(result), gid);
}

// Contrast-adaptive sharpening: a negative-lobe cross filter whose strength
// falls off where the local range is already wide (edges, text) or the
// signal is near black/white, so it lifts soft detail without halos.
kernel void sharpenKernel(texture2d<float, access::read> src [[texture(0)]],
                          texture2d<float, access::write> dst [[texture(1)]],
                          constant float& strength [[buffer(0)]],
                          uint2 gid [[thread_position_in_grid]]) {
    const uint w = dst.get_width(), h = dst.get_height();
    if (gid.x >= w || gid.y >= h) return;
    const uint2 maxC = uint2(w - 1, h - 1);
    const float4 c = src.read(gid);
    const float3 n = src.read(uint2(gid.x, gid.y > 0 ? gid.y - 1 : 0)).rgb;
    const float3 s = src.read(uint2(gid.x, min(gid.y + 1, maxC.y))).rgb;
    const float3 e = src.read(uint2(min(gid.x + 1, maxC.x), gid.y)).rgb;
    const float3 wv = src.read(uint2(gid.x > 0 ? gid.x - 1 : 0, gid.y)).rgb;
    const float3 lo = min(c.rgb, min(min(n, s), min(e, wv)));
    const float3 hi = max(c.rgb, max(max(n, s), max(e, wv)));
    const float3 amp = sqrt(saturate(min(lo, 1.0f - hi) / max(hi, 1e-4f)));
    const float peak = -1.0f / mix(8.0f, 4.5f, saturate(strength));
    const float3 wt = amp * peak;
    const float3 outRgb = (c.rgb + (n + s + e + wv) * wt) / (1.0f + 4.0f * wt);
    dst.write(float4(saturate(outRgb), c.a), gid);
}
)msl";

std::shared_ptr<MetalKernels> MetalKernels::create(id<MTLDevice> device, std::string* error) {
    NSError* err = nil;
    MTLCompileOptions* options = [MTLCompileOptions new];
    options.fastMathEnabled = YES;
    id<MTLLibrary> library = [device newLibraryWithSource:[NSString stringWithUTF8String:kKernelSource]
                                                  options:options error:&err];
    if (!library) {
        if (error) *error = std::string("Metal kernel compile failed: ") + (err ? err.localizedDescription.UTF8String : "?");
        return nullptr;
    }
    auto kernels = std::make_shared<MetalKernels>();
    auto build = [&](const char* name) -> id<MTLComputePipelineState> {
        id<MTLFunction> function = [library newFunctionWithName:[NSString stringWithUTF8String:name]];
        id<MTLComputePipelineState> state = function ? [device newComputePipelineStateWithFunction:function error:&err] : nil;
        if (!state && error)
            *error = std::string("Metal pipeline ") + name + " failed: " + (err ? err.localizedDescription.UTF8String : "?");
        return state;
    };
    kernels->scale = build("scaleKernel");
    if (!kernels->scale) return nullptr;
    kernels->sharpen = build("sharpenKernel");
    if (!kernels->sharpen) return nullptr;
    kernels->device = device;
    return kernels;
}

static void dispatch2D(id<MTLComputeCommandEncoder> encoder, id<MTLComputePipelineState> pipeline, NSUInteger w, NSUInteger h) {
    const NSUInteger tw = pipeline.threadExecutionWidth;
    const NSUInteger th = std::max<NSUInteger>(1, pipeline.maxTotalThreadsPerThreadgroup / tw);
    [encoder dispatchThreads:MTLSizeMake(w, h, 1) threadsPerThreadgroup:MTLSizeMake(tw, std::min<NSUInteger>(th, 16), 1)];
}

void MetalKernels::encodeScale(id<MTLCommandBuffer> commandBuffer, id<MTLTexture> input, id<MTLTexture> output, uint32_t mode) {
    struct { float inSize[2]; float outSize[2]; float unused; uint32_t mode; } params = {
        {float(input.width), float(input.height)}, {float(output.width), float(output.height)}, 0.0f, mode};
    id<MTLComputeCommandEncoder> encoder = [commandBuffer computeCommandEncoder];
    encoder.label = @"Lumivo scale";
    [encoder setComputePipelineState:scale];
    [encoder setTexture:input atIndex:0];
    [encoder setTexture:output atIndex:1];
    [encoder setBytes:&params length:sizeof(params) atIndex:0];
    dispatch2D(encoder, scale, output.width, output.height);
    [encoder endEncoding];
}

void MetalKernels::encodeSharpen(id<MTLCommandBuffer> commandBuffer, id<MTLTexture> input, id<MTLTexture> output, float strength) {
    id<MTLComputeCommandEncoder> encoder = [commandBuffer computeCommandEncoder];
    encoder.label = @"Lumivo sharpen";
    [encoder setComputePipelineState:sharpen];
    [encoder setTexture:input atIndex:0];
    [encoder setTexture:output atIndex:1];
    [encoder setBytes:&strength length:sizeof(strength) atIndex:0];
    dispatch2D(encoder, sharpen, output.width, output.height);
    [encoder endEncoding];
}

id<MTLTexture> MetalKernels::scratch(int width, int height) {
    if (!scratchTexture || int(scratchTexture.width) != width || int(scratchTexture.height) != height)
        scratchTexture = makeOutputTexture(device, width, height);
    return scratchTexture;
}

id<MTLTexture> makeOutputTexture(id<MTLDevice> device, int width, int height) {
    MTLTextureDescriptor* desc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                                                   width:NSUInteger(std::max(1, width))
                                                                                  height:NSUInteger(std::max(1, height))
                                                                               mipmapped:NO];
    desc.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite | MTLTextureUsageRenderTarget;
    desc.storageMode = MTLStorageModePrivate;
    return [device newTextureWithDescriptor:desc];
}

namespace {

class MetalUpscaler final : public Upscaler {
public:
    MetalUpscaler(std::shared_ptr<MetalKernels> kernels, Quality quality, float sharpness, bool bilinear = false)
        : kernels_(std::move(kernels)), quality_(quality), sharpness_(std::clamp(sharpness, 0.0f, 1.0f)), bilinear_(bilinear) {}
    Backend backend() const override { return Backend::Metal; }
    std::string description() const override {
        char text[128];
        std::snprintf(text, sizeof(text), "Metal %s%s", filterName(),
                      sharpness_ > 0.0f ? (" + sharpen " + std::to_string(int(sharpness_ * 100 + 0.5f)) + "%").c_str() : "");
        return text;
    }
    bool encode(id<MTLCommandBuffer> commandBuffer, id<MTLTexture> input, id<MTLTexture> output) override {
        if (!commandBuffer || !input || !output) return false;
        if (sharpness_ <= 0.0f) {
            kernels_->encodeScale(commandBuffer, input, output, mode());
            return true;
        }
        id<MTLTexture> mid = kernels_->scratch(int(output.width), int(output.height));
        kernels_->encodeScale(commandBuffer, input, mid, mode());
        kernels_->encodeSharpen(commandBuffer, mid, output, sharpness_);
        return true;
    }

private:
    uint32_t mode() const {
        if (bilinear_) return 3u;
        return quality_ == Quality::Performance ? 0u : quality_ == Quality::Balanced ? 1u : 2u;
    }
    const char* filterName() const {
        if (bilinear_) return "bilinear";
        return quality_ == Quality::Performance ? "Catmull-Rom" : quality_ == Quality::Balanced ? "Lanczos-2" : "Lanczos-3";
    }
    std::shared_ptr<MetalKernels> kernels_;
    Quality quality_;
    float sharpness_;
    bool bilinear_;
};

} // namespace

std::unique_ptr<Upscaler> makeMetalUpscaler(id<MTLDevice> device, Quality quality, float sharpness, std::string* error) {
    auto kernels = MetalKernels::create(device, error);
    if (!kernels) return nullptr;
    return std::make_unique<MetalUpscaler>(std::move(kernels), quality, sharpness);
}

std::unique_ptr<Upscaler> makeBilinearScaler(id<MTLDevice> device, std::string* error) {
    auto kernels = MetalKernels::create(device, error);
    if (!kernels) return nullptr;
    return std::make_unique<MetalUpscaler>(std::move(kernels), Quality::Performance, 0.0f, true);
}

std::unique_ptr<Upscaler> makeUpscaler(id<MTLDevice> device, const UpscaleSettings& settings,
                                       int inputWidth, int inputHeight, int outputWidth, int outputHeight,
                                       MTLPixelFormat inputFormat, std::string* error) {
    Backend wanted = settings.backend;
    if (wanted == Backend::CoreML) {
        std::string aiError;
        auto ai = makeCoreMlUpscaler(device, settings.quality, inputWidth, inputHeight, outputWidth, outputHeight, &aiError);
        if (ai) return ai;
        if (error) *error = "Core ML AI unavailable (" + aiError + "); using Metal";
        wanted = Backend::Metal;
    }
    if (wanted == Backend::Automatic || wanted == Backend::MetalFX) {
        // MetalFX spatial is the fastest good scaler on Apple GPUs. It only
        // upscales; a same-size or smaller output goes to the Metal kernels.
        const bool upscaling = outputWidth > inputWidth || outputHeight > inputHeight;
        if (upscaling && metalFxSupported(device)) {
            std::string fxError;
            auto fx = makeMetalFxUpscaler(device, inputWidth, inputHeight, outputWidth, outputHeight, inputFormat,
                                          settings.sharpness, &fxError);
            if (fx) return fx;
            if (error) *error = "MetalFX failed (" + fxError + "); using Metal";
        } else if (wanted == Backend::MetalFX && error) {
            *error = upscaling ? "MetalFX is not available on this Mac; using Metal" : "MetalFX only upscales; using Metal";
        }
    }
    return makeMetalUpscaler(device, settings.quality, settings.sharpness, error);
}

} // namespace lumivo::mac
