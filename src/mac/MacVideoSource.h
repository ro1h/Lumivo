// macOS frame sources: local files (AVPlayer) and UVC capture devices such as
// capture cards for PS5 / Xbox (AVCaptureSession). Both deliver IOSurface-backed
// BGRA CVPixelBuffers that become Metal textures without a copy
// (CVMetalTextureCache), and both keep only the newest frame: a bounded queue
// of one, so a slow display never builds up latency.
#pragma once

#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

#ifdef __OBJC__
#import <CoreVideo/CoreVideo.h>
#import <Metal/Metal.h>
#endif

namespace lumivo::mac {

struct CaptureDeviceInfo {
    std::string id;     // AVCaptureDevice.uniqueID
    std::string name;   // "Elgato HD60 X", "USB3.0 Capture"
    bool external = false;
    std::string bestFormat; // "1920x1080 @ 60 fps"
};

struct SourceCounters {
    uint64_t framesIn = 0;      // frames the source delivered
    uint64_t framesDropped = 0; // frames the source reported dropped or overwritten before use
};

#ifdef __OBJC__

class FrameSource {
public:
    virtual ~FrameSource() = default;
    // Newest frame not yet taken, retained (+1): the caller releases it.
    // nullptr when nothing new arrived. hostTime: when to show it.
    virtual CVPixelBufferRef takeFrame(double hostTime) = 0;
    virtual SourceCounters counters() const = 0;
    virtual std::string title() const = 0;
    virtual bool isLive() const = 0;
    virtual std::string error() const = 0;
    // Files only; capture ignores them.
    virtual void setPaused(bool) {}
    virtual bool paused() const { return false; }
    virtual void seek(double) {}
    virtual double position() const { return 0; }
    virtual double duration() const { return 0; }
    virtual void setVolume(float) {}
};

std::vector<CaptureDeviceInfo> listCaptureDevices();
// Opens the file with AVPlayer; audio plays through AVPlayer and video is
// pulled at the host time the audio clock dictates, so A/V stay in sync.
std::unique_ptr<FrameSource> openFile(const std::string& path, std::string* error);
// Opens a capture device at its best format up to maxWidth x maxHeight at the
// highest frame rate, and monitors its audio (the matching audio device, or
// the default input) through AVCaptureAudioPreviewOutput.
std::unique_ptr<FrameSource> openCapture(const std::string& deviceId, int maxWidth, int maxHeight, std::string* error);

// CVPixelBuffer -> MTLTexture without copying. Keep the returned reference
// alive until the GPU has finished with the texture.
class TextureCache {
public:
    explicit TextureCache(id<MTLDevice> device);
    ~TextureCache();
    struct Frame {
        id<MTLTexture> texture = nil;
        CVMetalTextureRef ref = nullptr; // release with CFRelease when the GPU is done
    };
    Frame wrap(CVPixelBufferRef buffer);
    void flush();
private:
    CVMetalTextureCacheRef cache_ = nullptr;
};

#endif

} // namespace lumivo::mac
