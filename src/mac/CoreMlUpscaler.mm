// Core ML AI upscaling: Real-ESRGAN realesr-general-x4v3 on the Neural Engine
// (or GPU), between two Metal resamples:
//
//   source --Metal Lanczos--> model input (one of the model's 16:9 sizes)
//          --Core ML 4x-----> model output (IOSurface, no copy)
//          --Metal Lanczos--> output texture (the requested size)
//
// Core ML has no Metal command-buffer API, so one frame is: GPU resample,
// wait, prediction, then the final resample in the caller's command buffer.
// That blocks Qt's render thread for the prediction: the window then shows
// exactly the frames the model produced (no stale AI frames mixed with new
// ones), and the overlay reports the real rate. The quality preset picks the
// model input size; adaptive performance lowers it when the model is too slow.
#include "MacUpscaler.h"
#include "MetalKernels.h"

#import <CoreML/CoreML.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <mutex>

namespace lumivo::mac {
namespace {

constexpr const char* kModelName = "RealESRGAN-general-x4v3";
constexpr int kScale = 4;

struct Size { int width, height; };
// Must match tools/coreml/convert_realesrgan.py SIZES (quality order).
constexpr Size kSizes[] = {{480, 270}, {640, 360}, {960, 540}, {1280, 720}};

NSURL* findModel() {
    if (const char* path = std::getenv("LUMIVO_COREML_MODEL"); path && *path)
        return [NSURL fileURLWithPath:[NSString stringWithUTF8String:path]];
    NSString* name = [NSString stringWithUTF8String:kModelName];
    NSURL* url = [[NSBundle mainBundle] URLForResource:name withExtension:@"mlmodelc" subdirectory:@"models"];
    if (url) return url;
    // Development builds: next to the executable.
    NSURL* exe = [NSBundle mainBundle].executableURL.URLByDeletingLastPathComponent;
    url = [[exe URLByAppendingPathComponent:@"models"] URLByAppendingPathComponent:[name stringByAppendingString:@".mlmodelc"]];
    return [[NSFileManager defaultManager] fileExistsAtPath:url.path] ? url : nil;
}

// Loading (and the first on-device compile for the Neural Engine) takes a
// while: one model per process, shared by every upscaler.
MLModel* sharedModel(std::string* error) {
    static std::mutex mutex;
    static MLModel* model = nil;
    static std::string loadError;
    std::lock_guard lock(mutex);
    if (model) return model;
    if (!loadError.empty()) { if (error) *error = loadError; return nil; }
    NSURL* url = findModel();
    if (!url) {
        loadError = "the AI model is not part of this build";
        if (error) *error = loadError;
        return nil;
    }
    MLModelConfiguration* config = [MLModelConfiguration new];
    config.computeUnits = MLComputeUnitsAll;
    NSError* nsError = nil;
    model = [MLModel modelWithContentsOfURL:url configuration:config error:&nsError];
    if (!model) {
        loadError = std::string("the AI model could not be loaded: ") + (nsError ? nsError.localizedDescription.UTF8String : "unknown error");
        if (error) *error = loadError;
    }
    return model;
}

CVPixelBufferRef makeSurfaceBuffer(int width, int height) {
    NSDictionary* attributes = @{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
        (id)kCVPixelBufferWidthKey: @(width),
        (id)kCVPixelBufferHeightKey: @(height),
        (id)kCVPixelBufferIOSurfacePropertiesKey: @{},
        (id)kCVPixelBufferMetalCompatibilityKey: @YES,
    };
    CVPixelBufferRef buffer = nullptr;
    CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA,
                        (__bridge CFDictionaryRef)attributes, &buffer);
    return buffer;
}

class CoreMlUpscaler final : public Upscaler {
public:
    CoreMlUpscaler(std::shared_ptr<MetalKernels> kernels, MLModel* model, Size modelInput)
        : kernels_(std::move(kernels)), model_(model), size_(modelInput) {
        CVMetalTextureCacheCreate(kCFAllocatorDefault, nullptr, kernels_->device, nullptr, &cache_);
        input_ = makeSurfaceBuffer(size_.width, size_.height);
        output_ = makeSurfaceBuffer(size_.width * kScale, size_.height * kScale);
        inputTexture_ = wrap(input_, &inputRef_);
        outputTexture_ = wrap(output_, &outputRef_);
        options_ = [MLPredictionOptions new];
        if (output_) options_.outputBackings = @{@"upscaled": (__bridge id)output_};
        queue_ = [kernels_->device newCommandQueue];
    }
    ~CoreMlUpscaler() override {
        if (inputRef_) CFRelease(inputRef_);
        if (outputRef_) CFRelease(outputRef_);
        if (input_) CVPixelBufferRelease(input_);
        if (output_) CVPixelBufferRelease(output_);
        if (cache_) CFRelease(cache_);
    }
    bool valid() const { return inputTexture_ && outputTexture_ && queue_; }

    Backend backend() const override { return Backend::CoreML; }
    std::string description() const override {
        char text[160];
        std::snprintf(text, sizeof(text), "Core ML AI (Real-ESRGAN x4 at %dx%d)", size_.width, size_.height);
        return text;
    }
    double lastExtraMs() const override { return lastMs_; }

    bool encode(id<MTLCommandBuffer> commandBuffer, id<MTLTexture> input, id<MTLTexture> output) override {
        const double start = CACurrentMediaTime();
        // 1. Source -> model input size, on the GPU, finished before Core ML reads it.
        id<MTLCommandBuffer> prepare = [queue_ commandBuffer];
        prepare.label = @"Lumivo AI input";
        kernels_->encodeScale(prepare, input, inputTexture_, 1);
        [prepare commit];
        [prepare waitUntilCompleted];
        if (prepare.status != MTLCommandBufferStatusCompleted) return false;

        // 2. The model writes straight into output_ (outputBackings): no copy.
        NSError* error = nil;
        MLFeatureValue* image = [MLFeatureValue featureValueWithPixelBuffer:input_];
        MLDictionaryFeatureProvider* features =
            [[MLDictionaryFeatureProvider alloc] initWithDictionary:@{@"image": image} error:&error];
        if (!features) return false;
        id<MLFeatureProvider> result = [model_ predictionFromFeatures:features options:options_ error:&error];
        if (!result) {
            if (!reported_) {
                std::fprintf(stderr, "Core ML prediction failed: %s\n", error ? error.localizedDescription.UTF8String : "?");
                reported_ = true;
            }
            return false;
        }
        // If Core ML ignored the backing (it may on some OS versions), use what it returned.
        CVPixelBufferRef produced = [result featureValueForName:@"upscaled"].imageBufferValue;
        id<MTLTexture> aiTexture = outputTexture_;
        CVMetalTextureRef extraRef = nullptr;
        if (produced && produced != output_) aiTexture = wrap(produced, &extraRef);
        lastMs_ = (CACurrentMediaTime() - start) * 1000.0;
        if (!aiTexture) return false;

        // 3. Model output (4x) -> requested size, in the caller's command buffer.
        kernels_->encodeScale(commandBuffer, aiTexture, output, 1);
        if (extraRef) {
            CVPixelBufferRetain(produced);
            [commandBuffer addCompletedHandler:^(id<MTLCommandBuffer>) {
                CFRelease(extraRef);
                CVPixelBufferRelease(produced);
            }];
        }
        return true;
    }

private:
    id<MTLTexture> wrap(CVPixelBufferRef buffer, CVMetalTextureRef* ref) {
        if (!buffer || !cache_) return nil;
        const auto width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer);
        if (CVPixelBufferGetPixelFormatType(buffer) != kCVPixelFormatType_32BGRA) return nil;
        CVMetalTextureRef texture = nullptr;
        // Written by the resample kernel (model input) and read by it (model output).
        NSDictionary* usage = @{(id)kCVMetalTextureUsage: @(MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite)};
        if (CVMetalTextureCacheCreateTextureFromImage(kCFAllocatorDefault, cache_, buffer, (__bridge CFDictionaryRef)usage,
                                                      MTLPixelFormatBGRA8Unorm, width, height, 0, &texture) != kCVReturnSuccess)
            return nil;
        *ref = texture;
        return CVMetalTextureGetTexture(texture);
    }

    std::shared_ptr<MetalKernels> kernels_;
    MLModel* model_ = nil;
    Size size_;
    CVMetalTextureCacheRef cache_ = nullptr;
    CVPixelBufferRef input_ = nullptr;
    CVPixelBufferRef output_ = nullptr;
    CVMetalTextureRef inputRef_ = nullptr;
    CVMetalTextureRef outputRef_ = nullptr;
    id<MTLTexture> inputTexture_ = nil;
    id<MTLTexture> outputTexture_ = nil;
    id<MTLCommandQueue> queue_ = nil;
    MLPredictionOptions* options_ = nil;
    double lastMs_ = 0;
    bool reported_ = false;
};

} // namespace

bool coreMlAvailable() {
    return findModel() != nil;
}

std::unique_ptr<Upscaler> makeCoreMlUpscaler(id<MTLDevice> device, Quality quality, int inputWidth, int inputHeight,
                                             int outputWidth, int outputHeight, std::string* error) {
    MLModel* model = sharedModel(error);
    if (!model) return nullptr;
    // Preset -> largest model input allowed; never larger than the source (no
    // point inventing detail from an enlarged picture) and never more than
    // needed for the output (4x of it already covers the target).
    const int preset = std::clamp(int(quality), 0, 3);
    int pick = 0;
    for (int i = 0; i <= preset; ++i) {
        if (kSizes[i].width > inputWidth && i > 0) break;
        pick = i;
        if (kSizes[i].width * kScale >= outputWidth && kSizes[i].height * kScale >= outputHeight) break;
    }
    auto kernels = MetalKernels::create(device, error);
    if (!kernels) return nullptr;
    auto upscaler = std::make_unique<CoreMlUpscaler>(std::move(kernels), model, kSizes[pick]);
    if (!upscaler->valid()) {
        if (error) *error = "the AI pipeline could not create its buffers";
        return nullptr;
    }
    return upscaler;
}

} // namespace lumivo::mac
