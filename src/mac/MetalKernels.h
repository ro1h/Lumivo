// Compiled Metal compute kernels shared by the upscalers (private to src/mac).
#pragma once
#import <Metal/Metal.h>
#include <cstdint>
#include <memory>
#include <string>

namespace lumivo::mac {

struct MetalKernels {
    id<MTLDevice> device = nil;
    id<MTLComputePipelineState> scale = nil;
    id<MTLComputePipelineState> sharpen = nil;
    id<MTLTexture> scratchTexture = nil;

    static std::shared_ptr<MetalKernels> create(id<MTLDevice> device, std::string* error);
    // mode: 0 Catmull-Rom, 1 Lanczos-2, 2 Lanczos-3 with anti-ringing, 3 bilinear.
    void encodeScale(id<MTLCommandBuffer> commandBuffer, id<MTLTexture> input, id<MTLTexture> output, uint32_t mode);
    void encodeSharpen(id<MTLCommandBuffer> commandBuffer, id<MTLTexture> input, id<MTLTexture> output, float strength);
    // Reused intermediate at the output size (recreated only when it changes).
    id<MTLTexture> scratch(int width, int height);
};

} // namespace lumivo::mac
