// macOS upscaling engine: the Apple counterpart of src/gfx's SR backends.
// Objective-C++ only (Metal types); the Windows build never sees this folder.
//
// Every backend takes one decoded frame as a Metal texture and writes the
// upscaled picture into a caller-owned output texture inside the caller's
// command buffer, so capture -> scale -> present stays on the GPU with no
// copies and no CPU waits.
#pragma once

#include <memory>
#include <string>
#include <vector>

#ifdef __OBJC__
#import <Metal/Metal.h>
#endif

namespace lumivo::mac {

enum class Backend { Automatic, MetalFX, Metal, CoreML };
enum class Quality { Performance, Balanced, Quality, Ultra };

const char* backendName(Backend backend);
const char* qualityName(Quality quality);

struct UpscaleSettings {
    Backend backend = Backend::Automatic;
    Quality quality = Quality::Balanced;
    // 0 = off, 1 = strongest. Contrast-adaptive: flat areas and edges that
    // are already hard get less, so it does not ring or amplify noise.
    float sharpness = 0.35f;
};

#ifdef __OBJC__

class Upscaler {
public:
    virtual ~Upscaler() = default;
    virtual Backend backend() const = 0;
    // A short description of what actually runs ("MetalFX spatial + sharpen 0.35").
    virtual std::string description() const = 0;
    // Records the work into `commandBuffer`. `input` must be readable by
    // shaders; `output` comes from makeOutputTexture() at the target size.
    virtual bool encode(id<MTLCommandBuffer> commandBuffer, id<MTLTexture> input, id<MTLTexture> output) = 0;
    // Time the last encode() spent outside the command buffer (Core ML runs on
    // the Neural Engine, which Metal's GPU timestamps do not see). 0 for GPU-only backends.
    virtual double lastExtraMs() const { return 0; }
};

// RGBA8 private texture usable as a MetalFX/compute target and as a Qt texture.
id<MTLTexture> makeOutputTexture(id<MTLDevice> device, int width, int height);

// Metal compute: Catmull-Rom (Performance), Lanczos-2 (Balanced) or
// Lanczos-3 with anti-ringing (Quality, Ultra), then adaptive sharpening.
std::unique_ptr<Upscaler> makeMetalUpscaler(id<MTLDevice> device, Quality quality, float sharpness, std::string* error);

// Plain bilinear stretch, no sharpening: the "before" side of the
// before/after comparison (what a display scaler would show).
std::unique_ptr<Upscaler> makeBilinearScaler(id<MTLDevice> device, std::string* error);

// MetalFX spatial scaler. Sized at creation: rebuild it when the input or
// output size changes. nullptr (with *error) when the device has no MetalFX.
bool metalFxSupported(id<MTLDevice> device);
std::unique_ptr<Upscaler> makeMetalFxUpscaler(id<MTLDevice> device, int inputWidth, int inputHeight,
                                              int outputWidth, int outputHeight, MTLPixelFormat inputFormat,
                                              float sharpness, std::string* error);

// Core ML AI: Real-ESRGAN realesr-general-x4v3 (tools/coreml), shipped in
// Lumivo.app/Contents/Resources/models when the build had the model
// (LUMIVO_COREML_MODEL to override). The preset picks the model input size:
// Performance 480x270, Balanced 640x360, Quality 960x540, Ultra 1280x720.
bool coreMlAvailable();
std::unique_ptr<Upscaler> makeCoreMlUpscaler(id<MTLDevice> device, Quality quality, int inputWidth, int inputHeight,
                                             int outputWidth, int outputHeight, std::string* error);

// Resolves Automatic and falls back when a backend is unavailable:
// Automatic -> MetalFX when supported, else Metal. MetalFX -> Metal when
// unsupported. CoreML -> Metal, with *error saying why, when the model is
// missing or does not load. Automatic never picks Core ML (not real-time).
std::unique_ptr<Upscaler> makeUpscaler(id<MTLDevice> device, const UpscaleSettings& settings,
                                       int inputWidth, int inputHeight, int outputWidth, int outputHeight,
                                       MTLPixelFormat inputFormat, std::string* error);

#endif

} // namespace lumivo::mac
