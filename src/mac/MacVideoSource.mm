#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include "MacVideoSource.h"

#include <algorithm>
#include <atomic>
#include <cmath>

using namespace lumivo::mac;

namespace {

NSDictionary* metalBgraAttributes() {
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
             (id)kCVPixelBufferMetalCompatibilityKey: @YES,
             (id)kCVPixelBufferIOSurfacePropertiesKey: @{}};
}

std::string utf8(NSString* text) { return text ? std::string(text.UTF8String) : std::string(); }

// Shared between the capture delegate (its own dispatch queue) and the renderer.
struct CaptureState {
    std::mutex mutex;
    CVPixelBufferRef latest = nullptr;
    SourceCounters counters;
    std::string error;
    ~CaptureState() { if (latest) CVPixelBufferRelease(latest); }
};

} // namespace

@interface LumivoCaptureDelegate : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate> {
@public
    std::shared_ptr<CaptureState> state;
}
@end

@implementation LumivoCaptureDelegate
- (void)captureOutput:(AVCaptureOutput*)output didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer
       fromConnection:(AVCaptureConnection*)connection {
    CVPixelBufferRef buffer = CMSampleBufferGetImageBuffer(sampleBuffer);
    if (!buffer) return;
    CVPixelBufferRetain(buffer);
    std::lock_guard lock(state->mutex);
    ++state->counters.framesIn;
    if (state->latest) {
        // The renderer did not take the previous frame in time: it is replaced, never queued.
        CVPixelBufferRelease(state->latest);
        ++state->counters.framesDropped;
    }
    state->latest = buffer;
}
- (void)captureOutput:(AVCaptureOutput*)output didDropSampleBuffer:(CMSampleBufferRef)sampleBuffer
       fromConnection:(AVCaptureConnection*)connection {
    std::lock_guard lock(state->mutex);
    ++state->counters.framesDropped;
}
@end

namespace lumivo::mac {

namespace {

class FilePlayer final : public FrameSource {
public:
    FilePlayer(NSURL* url) {
        AVURLAsset* asset = [AVURLAsset URLAssetWithURL:url options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];
        item_ = [AVPlayerItem playerItemWithAsset:asset];
        output_ = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:metalBgraAttributes()];
        output_.suppressesPlayerRendering = YES;
        [item_ addOutput:output_];
        player_ = [AVPlayer playerWithPlayerItem:item_];
        player_.actionAtItemEnd = AVPlayerActionAtItemEndPause;
        title_ = utf8(url.lastPathComponent);
        [player_ play];
    }
    ~FilePlayer() override { [player_ pause]; }

    CVPixelBufferRef takeFrame(double hostTime) override {
        const CMTime t = [output_ itemTimeForHostTime:hostTime];
        if (![output_ hasNewPixelBufferForItemTime:t]) return nullptr;
        CMTime shown = kCMTimeInvalid;
        CVPixelBufferRef buffer = [output_ copyPixelBufferForItemTime:t itemTimeForDisplay:&shown];
        if (!buffer) return nullptr;
        ++counters_.framesIn;
        // A jump of more than 1.5 frame durations means frames were skipped to keep in sync.
        const double fps = videoFrameRate();
        if (CMTIME_IS_VALID(last_) && CMTIME_IS_VALID(shown) && fps > 0 && !paused()) {
            const double gap = CMTimeGetSeconds(CMTimeSubtract(shown, last_));
            if (gap > 1.5 / fps && gap < 1.0) counters_.framesDropped += uint64_t(std::lround(gap * fps)) - 1;
        }
        last_ = shown;
        return buffer;
    }
    SourceCounters counters() const override { return counters_; }
    std::string title() const override { return title_; }
    bool isLive() const override { return false; }
    std::string error() const override {
        return item_.status == AVPlayerItemStatusFailed ? utf8(item_.error.localizedDescription) : std::string();
    }
    void setPaused(bool paused) override {
        if (paused) [player_ pause]; else [player_ play];
        last_ = kCMTimeInvalid;
    }
    bool paused() const override { return player_.rate == 0.0f; }
    void seek(double seconds) override {
        last_ = kCMTimeInvalid;
        [player_ seekToTime:CMTimeMakeWithSeconds(seconds, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
    }
    double position() const override { return CMTimeGetSeconds(player_.currentTime); }
    double duration() const override {
        const double d = CMTimeGetSeconds(item_.duration);
        return std::isfinite(d) ? d : 0.0;
    }
    void setVolume(float volume) override { player_.volume = volume; }

private:
    double videoFrameRate() const {
        for (AVPlayerItemTrack* track in item_.tracks)
            if ([track.assetTrack.mediaType isEqualToString:AVMediaTypeVideo] && track.currentVideoFrameRate > 0)
                return track.currentVideoFrameRate;
        return 0;
    }
    AVPlayer* player_ = nil;
    AVPlayerItem* item_ = nil;
    AVPlayerItemVideoOutput* output_ = nil;
    std::string title_;
    SourceCounters counters_;
    CMTime last_ = kCMTimeInvalid;
};

class CaptureSource final : public FrameSource {
public:
    CaptureSource(AVCaptureDevice* device, int maxWidth, int maxHeight) : state_(std::make_shared<CaptureState>()) {
        title_ = utf8(device.localizedName);
        session_ = [AVCaptureSession new];
        queue_ = dispatch_queue_create("lumivo.capture", dispatch_queue_attr_make_with_qos_class(
            DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0));
        // No preset: on macOS the device's activeFormat (chosen below) decides.
        [session_ beginConfiguration];
        NSError* error = nil;
        AVCaptureDeviceInput* input = [AVCaptureDeviceInput deviceInputWithDevice:device error:&error];
        if (!input || ![session_ canAddInput:input]) {
            state_->error = "Cannot open " + title_ + ": " + utf8(error.localizedDescription);
            [session_ commitConfiguration];
            return;
        }
        [session_ addInput:input];
        chooseFormat(device, maxWidth, maxHeight);

        AVCaptureVideoDataOutput* output = [AVCaptureVideoDataOutput new];
        output.videoSettings = metalBgraAttributes();
        output.alwaysDiscardsLateVideoFrames = YES;
        delegate_ = [LumivoCaptureDelegate new];
        delegate_->state = state_;
        [output setSampleBufferDelegate:delegate_ queue:queue_];
        if ([session_ canAddOutput:output]) [session_ addOutput:output];
        addAudio(device);
        [session_ commitConfiguration];

        AVCaptureSession* session = session_;
        auto state = state_;
        auto start = ^{ dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ [session startRunning]; }); };
        const AVAuthorizationStatus access = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
        if (access == AVAuthorizationStatusAuthorized) {
            start();
        } else if (access == AVAuthorizationStatusNotDetermined) {
            [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted) {
                if (granted) start();
                else { std::lock_guard lock(state->mutex); state->error = "Camera access was declined"; }
            }];
        } else {
            state_->error = "Lumivo may not use capture devices. Turn it on in System Settings > Privacy & Security > Camera.";
        }
    }
    ~CaptureSource() override {
        AVCaptureSession* session = session_;
        [session stopRunning];
    }

    CVPixelBufferRef takeFrame(double) override {
        std::lock_guard lock(state_->mutex);
        CVPixelBufferRef frame = state_->latest;
        state_->latest = nullptr;
        return frame;
    }
    SourceCounters counters() const override { std::lock_guard lock(state_->mutex); return state_->counters; }
    std::string title() const override { return title_ + (format_.empty() ? "" : " · " + format_); }
    bool isLive() const override { return true; }
    std::string error() const override { std::lock_guard lock(state_->mutex); return state_->error; }

private:
    // Largest picture that fits maxWidth x maxHeight, preferring 50 fps or more
    // (capture cards offer 1080p60 and 4K30; gameplay wants 60).
    void chooseFormat(AVCaptureDevice* device, int maxWidth, int maxHeight) {
        AVCaptureDeviceFormat* best = nil;
        AVFrameRateRange* bestRange = nil;
        double bestScore = -1;
        for (AVCaptureDeviceFormat* format in device.formats) {
            const CMVideoDimensions d = CMVideoFormatDescriptionGetDimensions(format.formatDescription);
            if (d.width > maxWidth || d.height > maxHeight) continue;
            for (AVFrameRateRange* range in format.videoSupportedFrameRateRanges) {
                const double fps = range.maxFrameRate;
                const double score = (fps >= 49.0 ? 1e9 : 0.0) + double(d.width) * d.height * 100.0 + fps;
                if (score > bestScore) { bestScore = score; best = format; bestRange = range; }
            }
        }
        if (!best) return;
        NSError* error = nil;
        if ([device lockForConfiguration:&error]) {
            device.activeFormat = best;
            device.activeVideoMinFrameDuration = bestRange.minFrameDuration;
            device.activeVideoMaxFrameDuration = bestRange.minFrameDuration;
            [device unlockForConfiguration];
        }
        const CMVideoDimensions d = CMVideoFormatDescriptionGetDimensions(best.formatDescription);
        format_ = std::to_string(d.width) + "x" + std::to_string(d.height) + " @ " + std::to_string(int(std::lround(bestRange.maxFrameRate))) + " fps";
    }

    // Capture cards expose their HDMI audio as a separate audio device with the
    // same name. Without one, no audio is opened: the microphone is never used
    // in its place.
    void addAudio(AVCaptureDevice* video) {
        AVCaptureDeviceDiscoverySession* discovery = [AVCaptureDeviceDiscoverySession
            discoverySessionWithDeviceTypes:@[AVCaptureDeviceTypeMicrophone, AVCaptureDeviceTypeExternal]
                                  mediaType:AVMediaTypeAudio position:AVCaptureDevicePositionUnspecified];
        AVCaptureDevice* audio = nil;
        for (AVCaptureDevice* candidate in discovery.devices) {
            if ([candidate.localizedName isEqualToString:video.localizedName]
                || (video.modelID.length > 0 && [candidate.modelID isEqualToString:video.modelID])) { audio = candidate; break; }
        }
        if (!audio) return;
        NSError* error = nil;
        AVCaptureDeviceInput* input = [AVCaptureDeviceInput deviceInputWithDevice:audio error:&error];
        if (!input || ![session_ canAddInput:input]) return;
        [session_ addInput:input];
        AVCaptureAudioPreviewOutput* preview = [AVCaptureAudioPreviewOutput new];
        preview.volume = 1.0f;
        if ([session_ canAddOutput:preview]) [session_ addOutput:preview];
    }

    std::shared_ptr<CaptureState> state_;
    AVCaptureSession* session_ = nil;
    LumivoCaptureDelegate* delegate_ = nil;
    dispatch_queue_t queue_ = nil;
    std::string title_, format_;
};

NSArray<AVCaptureDeviceType>* videoDeviceTypes() {
    return @[AVCaptureDeviceTypeExternal, AVCaptureDeviceTypeBuiltInWideAngleCamera, AVCaptureDeviceTypeContinuityCamera];
}

} // namespace

std::vector<CaptureDeviceInfo> listCaptureDevices() {
    std::vector<CaptureDeviceInfo> list;
    AVCaptureDeviceDiscoverySession* discovery = [AVCaptureDeviceDiscoverySession
        discoverySessionWithDeviceTypes:videoDeviceTypes() mediaType:AVMediaTypeVideo position:AVCaptureDevicePositionUnspecified];
    for (AVCaptureDevice* device in discovery.devices) {
        CaptureDeviceInfo info;
        info.id = utf8(device.uniqueID);
        info.name = utf8(device.localizedName);
        info.external = [device.deviceType isEqualToString:AVCaptureDeviceTypeExternal];
        int bestW = 0, bestH = 0; double bestFps = 0;
        for (AVCaptureDeviceFormat* format in device.formats) {
            const CMVideoDimensions d = CMVideoFormatDescriptionGetDimensions(format.formatDescription);
            for (AVFrameRateRange* range in format.videoSupportedFrameRateRanges) {
                if (double(d.width) * d.height * 1000 + range.maxFrameRate > double(bestW) * bestH * 1000 + bestFps) {
                    bestW = d.width; bestH = d.height; bestFps = range.maxFrameRate;
                }
            }
        }
        if (bestW > 0)
            info.bestFormat = std::to_string(bestW) + "x" + std::to_string(bestH) + " @ " + std::to_string(int(std::lround(bestFps))) + " fps";
        list.push_back(std::move(info));
    }
    // Capture cards first: they are what this app is for.
    std::stable_sort(list.begin(), list.end(), [](const auto& a, const auto& b) { return a.external && !b.external; });
    return list;
}

std::unique_ptr<FrameSource> openFile(const std::string& path, std::string* error) {
    NSURL* url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:path.c_str()]];
    if (![[NSFileManager defaultManager] isReadableFileAtPath:url.path]) {
        if (error) *error = "Cannot read " + path;
        return nullptr;
    }
    return std::make_unique<FilePlayer>(url);
}

std::unique_ptr<FrameSource> openCapture(const std::string& deviceId, int maxWidth, int maxHeight, std::string* error) {
    AVCaptureDevice* device = [AVCaptureDevice deviceWithUniqueID:[NSString stringWithUTF8String:deviceId.c_str()]];
    if (!device) {
        if (error) *error = "The capture device is no longer connected";
        return nullptr;
    }
    return std::make_unique<CaptureSource>(device, maxWidth, maxHeight);
}

TextureCache::TextureCache(id<MTLDevice> device) {
    CVMetalTextureCacheCreate(kCFAllocatorDefault, nullptr, device, nullptr, &cache_);
}

TextureCache::~TextureCache() {
    if (cache_) CFRelease(cache_);
}

TextureCache::Frame TextureCache::wrap(CVPixelBufferRef buffer) {
    Frame frame;
    if (!cache_ || !buffer) return frame;
    const size_t w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer);
    if (CVMetalTextureCacheCreateTextureFromImage(kCFAllocatorDefault, cache_, buffer, nullptr, MTLPixelFormatBGRA8Unorm,
                                                  w, h, 0, &frame.ref) != kCVReturnSuccess || !frame.ref)
        return frame;
    frame.texture = CVMetalTextureGetTexture(frame.ref);
    return frame;
}

void TextureCache::flush() {
    if (cache_) CVMetalTextureCacheFlush(cache_, 0);
}

} // namespace lumivo::mac
