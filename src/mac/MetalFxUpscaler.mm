// MetalFX spatial upscaling (the "MetalFX — Performance" engine). Spatial only:
// ordinary video and capture footage has no motion vectors or depth, so the
// temporal scaler would need inputs that do not exist and is not used.
#import <Metal/Metal.h>
#import <MetalFX/MetalFX.h>
#include "MacUpscaler.h"
#include "MetalKernels.h"

#include <algorithm>
#include <cstdio>

namespace lumivo::mac {

bool metalFxSupported(id<MTLDevice> device) {
    if (!device) return false;
    if (@available(macOS 13.0, *)) return [MTLFXSpatialScalerDescriptor supportsDevice:device];
    return false;
}

namespace {

class MetalFxUpscaler final : public Upscaler {
public:
    MetalFxUpscaler(id<MTLFXSpatialScaler> scaler, std::shared_ptr<MetalKernels> kernels, float sharpness, int inW, int inH,
                    MTLPixelFormat inputFormat)
        : scaler_(scaler), kernels_(std::move(kernels)), sharpness_(std::clamp(sharpness, 0.0f, 1.0f)),
          inW_(inW), inH_(inH), inputFormat_(inputFormat) {}
    Backend backend() const override { return Backend::MetalFX; }
    std::string description() const override {
        char text[96];
        std::snprintf(text, sizeof(text), "MetalFX spatial%s",
                      sharpness_ > 0.0f ? (" + sharpen " + std::to_string(int(sharpness_ * 100 + 0.5f)) + "%").c_str() : "");
        return text;
    }
    bool encode(id<MTLCommandBuffer> commandBuffer, id<MTLTexture> input, id<MTLTexture> output) override {
        if (!commandBuffer || !input || !output) return false;
        // The scaler is built for one size and format; the owner rebuilds it on change.
        if (int(input.width) != inW_ || int(input.height) != inH_ || input.pixelFormat != inputFormat_
            || output.width != scaler_.outputWidth || output.height != scaler_.outputHeight)
            return false;
        id<MTLTexture> target = sharpness_ > 0.0f ? kernels_->scratch(int(output.width), int(output.height)) : output;
        scaler_.colorTexture = input;
        scaler_.outputTexture = target;
        scaler_.inputContentWidth = input.width;
        scaler_.inputContentHeight = input.height;
        [scaler_ encodeToCommandBuffer:commandBuffer];
        if (sharpness_ > 0.0f) kernels_->encodeSharpen(commandBuffer, target, output, sharpness_);
        return true;
    }

private:
    id<MTLFXSpatialScaler> scaler_;
    std::shared_ptr<MetalKernels> kernels_;
    float sharpness_;
    int inW_, inH_;
    MTLPixelFormat inputFormat_;
};

} // namespace

std::unique_ptr<Upscaler> makeMetalFxUpscaler(id<MTLDevice> device, int inputWidth, int inputHeight,
                                              int outputWidth, int outputHeight, MTLPixelFormat inputFormat,
                                              float sharpness, std::string* error) {
    if (!metalFxSupported(device)) {
        if (error) *error = "MetalFX is not supported on this GPU";
        return nullptr;
    }
    if (@available(macOS 13.0, *)) {
        MTLFXSpatialScalerDescriptor* desc = [MTLFXSpatialScalerDescriptor new];
        desc.inputWidth = NSUInteger(inputWidth);
        desc.inputHeight = NSUInteger(inputHeight);
        desc.outputWidth = NSUInteger(outputWidth);
        desc.outputHeight = NSUInteger(outputHeight);
        desc.colorTextureFormat = inputFormat;
        desc.outputTextureFormat = MTLPixelFormatRGBA8Unorm;
        // 8-bit video is gamma encoded: tell MetalFX so it filters perceptually.
        desc.colorProcessingMode = MTLFXSpatialScalerColorProcessingModePerceptual;
        id<MTLFXSpatialScaler> scaler = [desc newSpatialScalerWithDevice:device];
        if (!scaler) {
            if (error) *error = "MetalFX could not create a scaler for this size";
            return nullptr;
        }
        auto kernels = MetalKernels::create(device, error);
        if (!kernels) return nullptr;
        return std::make_unique<MetalFxUpscaler>(scaler, std::move(kernels), sharpness, inputWidth, inputHeight, inputFormat);
    }
    if (error) *error = "MetalFX needs macOS 13 or later";
    return nullptr;
}

} // namespace lumivo::mac
