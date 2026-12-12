#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include "MacVideoItem.h"
#include "MacHardware.h"
#include "MacUpscaler.h"
#include "MacVideoSource.h"

#include <QQuickWindow>
#include <QRunnable>
#include <QScreen>
#include <QSGSimpleRectNode>
#include <QSGSimpleTextureNode>
#include <QtQuick/qsgtexture_platform.h>

#include <mach/mach.h>
#include <algorithm>
#include <cmath>

using namespace lumivo::mac;

namespace lumivo::mac {

struct StatsSink {
    QMutex mutex;
    double gpuMsSum = 0, latencyMsSum = 0;
    uint64_t samples = 0, processed = 0;
    double gpuMsSmoothed = 0; // for adaptive quality
    QString description, note, error;
    int inW = 0, inH = 0, outW = 0, outH = 0, effectiveQuality = 1;
};

struct RenderState {
    id<MTLDevice> device = nil;
    id<MTLCommandQueue> queue = nil;
    std::unique_ptr<TextureCache> cache;
    std::unique_ptr<Upscaler> upscaler, bilinear;
    std::string key;
    // Triple-buffered: the scene graph may still sample the last two pictures.
    id<MTLTexture> out[3] = {nil, nil, nil}, before[3] = {nil, nil, nil};
    QSGTexture* qsgOut[3] = {nullptr, nullptr, nullptr};
    QSGTexture* qsgBefore[3] = {nullptr, nullptr, nullptr};
    int next = 0, shown = -1;
    bool shownHasBefore = false;
    // Adaptive quality: steps below the chosen preset, and since when the GPU was slow / fast.
    int qualityStep = 0;
    double slowSince = 0, fastSince = 0;
    ~RenderState() {
        for (int i = 0; i < 3; ++i) { delete qsgOut[i]; delete qsgBefore[i]; }
    }
};

} // namespace lumivo::mac

namespace {

class RenderStateCleanup : public QRunnable {
public:
    explicit RenderStateCleanup(std::shared_ptr<RenderState> state) : state_(std::move(state)) {}
    void run() override { state_.reset(); }
private:
    std::shared_ptr<RenderState> state_;
};

QString qs(const std::string& text) { return QString::fromStdString(text); }

uint64_t memoryFootprint() {
    task_vm_info_data_t info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, reinterpret_cast<task_info_t>(&info), &count) != KERN_SUCCESS) return 0;
    return info.phys_footprint;
}

id<MTLTexture> ensureTexture(id<MTLDevice> device, id<MTLTexture> current, int w, int h, QSGTexture** wrapper) {
    if (current && int(current.width) == w && int(current.height) == h) return current;
    delete *wrapper;
    *wrapper = nullptr;
    return makeOutputTexture(device, w, h);
}

} // namespace

MacVideoItem::MacVideoItem(QQuickItem* parent) : QQuickItem(parent), sink_(std::make_shared<StatsSink>()) {
    setFlag(ItemHasContents, true);
    const MacHardware hw = detectHardware(MTLCreateSystemDefaultDevice());
    hardware_ = {
        {QStringLiteral("chip"), qs(hw.chip)}, {QStringLiteral("gpu"), qs(hw.gpu)},
        {QStringLiteral("macos"), qs(hw.osVersion)}, {QStringLiteral("appleSilicon"), hw.appleSilicon},
        {QStringLiteral("rosetta"), hw.rosetta}, {QStringLiteral("unifiedMemory"), hw.unifiedMemory},
        {QStringLiteral("performanceCores"), hw.performanceCores}, {QStringLiteral("efficiencyCores"), hw.efficiencyCores},
        {QStringLiteral("memoryGB"), double(hw.memoryBytes) / (1024.0 * 1024 * 1024)},
        {QStringLiteral("appleGpuFamily"), hw.appleGpuFamily}, {QStringLiteral("metal3"), hw.metal3},
        {QStringLiteral("metalFx"), hw.metalFx}, {QStringLiteral("coreMl"), coreMlAvailable()},
        {QStringLiteral("osSupported"), hw.osAtLeast14}};
    statsTimer_.setInterval(500);
    connect(&statsTimer_, &QTimer::timeout, this, &MacVideoItem::refreshStats);
    connect(this, &QQuickItem::windowChanged, this, &MacVideoItem::onWindowChanged);
}

MacVideoItem::~MacVideoItem() {
    if (render_ && window()) window()->scheduleRenderJob(new RenderStateCleanup(std::move(render_)), QQuickWindow::NoStage);
}

void MacVideoItem::releaseResources() {
    if (render_ && window()) window()->scheduleRenderJob(new RenderStateCleanup(std::move(render_)), QQuickWindow::NoStage);
    render_.reset();
}

void MacVideoItem::onWindowChanged(QQuickWindow* win) {
    disconnect(swapConnection_);
    if (!win) return;
    // One new picture per displayed frame: the display's refresh paces the loop.
    swapConnection_ = connect(win, &QQuickWindow::frameSwapped, this, [this] {
        if (!source_) return;
        ++renderedFrames_;
        update();
    }, Qt::QueuedConnection);
}

#define LUMIVO_SETTER(name, member, type, fix) \
    void MacVideoItem::name(type value) { value = fix; if (member == value) return; member = value; emit settingsChanged(); update(); }
LUMIVO_SETTER(setEngine, engine_, int, std::clamp(value, 0, 3))
LUMIVO_SETTER(setQuality, quality_, int, std::clamp(value, 0, 3))
LUMIVO_SETTER(setSharpness, sharpness_, qreal, std::clamp(value, 0.0, 1.0))
LUMIVO_SETTER(setTargetWidth, targetWidth_, int, std::clamp(value, 0, 7680))
LUMIVO_SETTER(setTargetHeight, targetHeight_, int, std::clamp(value, 0, 4320))
LUMIVO_SETTER(setAdaptive, adaptive_, bool, value)
LUMIVO_SETTER(setCompare, compare_, bool, value)
LUMIVO_SETTER(setComparePosition, comparePosition_, qreal, std::clamp(value, 0.0, 1.0))
#undef LUMIVO_SETTER

bool MacVideoItem::hasSource() const { return source_ != nullptr; }
bool MacVideoItem::live() const { return source_ && source_->isLive(); }
QString MacVideoItem::title() const { return source_ ? qs(source_->title()) : QString(); }
bool MacVideoItem::paused() const { return source_ && source_->paused(); }
qreal MacVideoItem::position() const { return source_ ? source_->position() : 0; }
qreal MacVideoItem::duration() const { return source_ ? source_->duration() : 0; }

QString MacVideoItem::error() const {
    if (source_) {
        const std::string sourceError = source_->error();
        if (!sourceError.empty()) return qs(sourceError);
    }
    QMutexLocker lock(&sink_->mutex);
    return sink_->error;
}

QString MacVideoItem::note() const {
    QMutexLocker lock(&sink_->mutex);
    return sink_->note;
}

void MacVideoItem::attachSource(std::unique_ptr<FrameSource> source) {
    source_ = std::move(source);
    lastIn_ = lastRendered_ = lastProcessed_ = 0;
    renderedFrames_ = 0;
    {
        QMutexLocker lock(&sink_->mutex);
        sink_->gpuMsSum = sink_->latencyMsSum = 0;
        sink_->samples = sink_->processed = 0;
        sink_->error.clear();
    }
    statsClock_.restart();
    if (source_) statsTimer_.start(); else statsTimer_.stop();
    emit sourceChanged();
    refreshStats();
    update();
}

bool MacVideoItem::openFile(const QUrl& url) {
    std::string error;
    auto source = lumivo::mac::openFile(url.isLocalFile() ? url.toLocalFile().toStdString() : url.toString().toStdString(), &error);
    if (!source) {
        QMutexLocker lock(&sink_->mutex);
        sink_->error = qs(error);
        emit statsChanged();
        return false;
    }
    attachSource(std::move(source));
    return true;
}

bool MacVideoItem::openCapture(const QString& deviceId) {
    std::string error;
    // Up to 4K: capture cards pass 1080p60 for PS5 / Xbox; 4K30 where offered.
    auto source = lumivo::mac::openCapture(deviceId.toStdString(), 3840, 2160, &error);
    if (!source) {
        QMutexLocker lock(&sink_->mutex);
        sink_->error = qs(error);
        emit statsChanged();
        return false;
    }
    attachSource(std::move(source));
    return true;
}

void MacVideoItem::close() { attachSource(nullptr); }
void MacVideoItem::togglePause() { if (source_) { source_->setPaused(!source_->paused()); refreshStats(); } }
void MacVideoItem::seek(qreal seconds) { if (source_) source_->seek(seconds); }
void MacVideoItem::setVolume(qreal volume) { if (source_) source_->setVolume(float(std::clamp(volume, 0.0, 1.0))); }

QVariantList MacVideoItem::captureDevices() const {
    QVariantList list;
    for (const CaptureDeviceInfo& device : listCaptureDevices())
        list.append(QVariantMap{{QStringLiteral("id"), qs(device.id)}, {QStringLiteral("name"), qs(device.name)},
                                {QStringLiteral("external"), device.external}, {QStringLiteral("format"), qs(device.bestFormat)}});
    return list;
}

void MacVideoItem::refreshStats() {
    const double seconds = std::max(0.001, statsClock_.restart() / 1000.0);
    QVariantMap next;
    if (source_) {
        const SourceCounters counters = source_->counters();
        const uint64_t rendered = renderedFrames_.load();
        QMutexLocker lock(&sink_->mutex);
        next[QStringLiteral("inputFps")] = double(counters.framesIn - std::min(lastIn_, counters.framesIn)) / seconds;
        next[QStringLiteral("outputFps")] = double(rendered - std::min(lastRendered_, rendered)) / seconds;
        next[QStringLiteral("processedFps")] = double(sink_->processed - std::min(lastProcessed_, sink_->processed)) / seconds;
        next[QStringLiteral("droppedFrames")] = qulonglong(counters.framesDropped);
        next[QStringLiteral("inputWidth")] = sink_->inW;
        next[QStringLiteral("inputHeight")] = sink_->inH;
        next[QStringLiteral("outputWidth")] = sink_->outW;
        next[QStringLiteral("outputHeight")] = sink_->outH;
        next[QStringLiteral("engine")] = sink_->description;
        next[QStringLiteral("effectiveQuality")] = sink_->effectiveQuality;
        next[QStringLiteral("gpuMs")] = sink_->samples ? sink_->gpuMsSum / sink_->samples : 0.0;
        next[QStringLiteral("latencyMs")] = sink_->samples ? sink_->latencyMsSum / sink_->samples : 0.0;
        sink_->gpuMsSum = sink_->latencyMsSum = 0;
        sink_->samples = 0;
        lastIn_ = counters.framesIn;
        lastRendered_ = rendered;
        lastProcessed_ = sink_->processed;
    }
    next[QStringLiteral("memoryMB")] = double(memoryFootprint()) / (1024.0 * 1024.0);
    next[QStringLiteral("thermal")] = qs(thermalStateNow());
    stats_ = next;
    emit statsChanged();
}

QSGNode* MacVideoItem::updatePaintNode(QSGNode* old, UpdatePaintNodeData*) {
    QQuickWindow* win = window();
    if (!win || !source_) {
        delete old;
        return nullptr;
    }
    QSGRendererInterface* ri = win->rendererInterface();
    if (ri->graphicsApi() != QSGRendererInterface::Metal) {
        QMutexLocker lock(&sink_->mutex);
        sink_->error = QStringLiteral("The picture needs Qt's Metal renderer");
        delete old;
        return nullptr;
    }
    if (!render_) render_ = std::make_shared<RenderState>();
    RenderState& rs = *render_;
    if (!rs.device) {
        rs.device = (__bridge id<MTLDevice>)ri->getResource(win, QSGRendererInterface::DeviceResource);
        rs.queue = (__bridge id<MTLCommandQueue>)ri->getResource(win, QSGRendererInterface::CommandQueueResource);
        if (!rs.device || !rs.queue) { delete old; return nullptr; }
        rs.cache = std::make_unique<TextureCache>(rs.device);
    }

    const double now = CACurrentMediaTime();
    const double refresh = win->screen() && win->screen()->refreshRate() > 1 ? win->screen()->refreshRate() : 60.0;
    // Ask for the frame due when this picture reaches the screen: one refresh from now.
    CVPixelBufferRef buffer = source_->takeFrame(now + 1.0 / refresh);
    if (buffer) {
        TextureCache::Frame frame = rs.cache->wrap(buffer);
        if (!frame.texture) {
            CVPixelBufferRelease(buffer);
        } else {
            const int inW = int(frame.texture.width), inH = int(frame.texture.height);
            int boxW = targetWidth_, boxH = targetHeight_;
            if (boxW <= 0 || boxH <= 0) {
                const qreal dpr = win->effectiveDevicePixelRatio();
                boxW = std::max(2, int(std::lround(width() * dpr)));
                boxH = std::max(2, int(std::lround(height() * dpr)));
            }
            // Keep the aspect ratio (landscape and portrait) inside the target box.
            const double scale = std::min(double(boxW) / inW, double(boxH) / inH);
            const int outW = std::max(2, int(std::lround(inW * scale)) & ~1);
            const int outH = std::max(2, int(std::lround(inH * scale)) & ~1);

            // Adaptive performance: step the preset down while the GPU work takes more
            // than 75% of a refresh or the Mac reports serious heat; step back up after
            // eight seconds well inside the budget.
            const double budgetMs = 1000.0 / refresh;
            double smoothed = 0;
            { QMutexLocker lock(&sink_->mutex); smoothed = sink_->gpuMsSmoothed; }
            const std::string thermal = thermalStateNow();
            const bool hot = thermal == "serious" || thermal == "critical";
            if (!adaptive_) {
                rs.qualityStep = 0;
            } else if (smoothed > 0.75 * budgetMs || hot) {
                rs.fastSince = 0;
                if (rs.slowSince == 0) rs.slowSince = now;
                if (now - rs.slowSince > 1.5 && rs.qualityStep < quality_) { ++rs.qualityStep; rs.slowSince = 0; }
            } else if (smoothed < 0.35 * budgetMs) {
                rs.slowSince = 0;
                if (rs.fastSince == 0) rs.fastSince = now;
                if (now - rs.fastSince > 8.0 && rs.qualityStep > 0) { --rs.qualityStep; rs.fastSince = 0; }
            } else {
                rs.slowSince = rs.fastSince = 0;
            }
            const int effectiveQuality = std::max(0, quality_ - rs.qualityStep);

            UpscaleSettings settings{Backend(engine_), Quality(effectiveQuality), float(sharpness_)};
            const std::string key = std::to_string(engine_) + "/" + std::to_string(effectiveQuality) + "/"
                + std::to_string(int(sharpness_ * 1000)) + "/" + std::to_string(inW) + "x" + std::to_string(inH) + "/"
                + std::to_string(outW) + "x" + std::to_string(outH);
            if (key != rs.key || !rs.upscaler) {
                std::string note;
                rs.upscaler = makeUpscaler(rs.device, settings, inW, inH, outW, outH, MTLPixelFormatBGRA8Unorm, &note);
                rs.key = key;
                QMutexLocker lock(&sink_->mutex);
                sink_->note = qs(note);
                sink_->description = rs.upscaler ? qs(rs.upscaler->description()) : QString();
                sink_->error = rs.upscaler ? QString() : qs(note);
            }
            if (compare_ && !rs.bilinear) rs.bilinear = makeBilinearScaler(rs.device, nullptr);

            const int slot = rs.next;
            rs.next = (rs.next + 1) % 3;
            rs.out[slot] = ensureTexture(rs.device, rs.out[slot], outW, outH, &rs.qsgOut[slot]);
            id<MTLCommandBuffer> cb = [rs.queue commandBuffer];
            cb.label = @"Lumivo upscale";
            bool ok = rs.upscaler && rs.upscaler->encode(cb, frame.texture, rs.out[slot]);
            bool withBefore = false;
            if (ok && compare_ && rs.bilinear) {
                rs.before[slot] = ensureTexture(rs.device, rs.before[slot], outW, outH, &rs.qsgBefore[slot]);
                withBefore = rs.bilinear->encode(cb, frame.texture, rs.before[slot]);
            }
            // The camera / decoder buffer stays alive until the GPU has read it.
            CVMetalTextureRef textureRef = frame.ref;
            CVPixelBufferRef held = buffer;
            std::shared_ptr<StatsSink> sink = sink_;
            const bool counted = ok;
            // Core ML time (Neural Engine) is outside the GPU timestamps: add it.
            const double extraMs = ok && rs.upscaler ? rs.upscaler->lastExtraMs() : 0.0;
            [cb addCompletedHandler:^(id<MTLCommandBuffer> done) {
                CFRelease(textureRef);
                CVPixelBufferRelease(held);
                if (!counted || done.status != MTLCommandBufferStatusCompleted) return;
                const double gpuMs = (done.GPUEndTime - done.GPUStartTime) * 1000.0 + extraMs;
                QMutexLocker lock(&sink->mutex);
                sink->gpuMsSum += gpuMs;
                sink->latencyMsSum += (CACurrentMediaTime() - now) * 1000.0;
                sink->gpuMsSmoothed = sink->gpuMsSmoothed <= 0 ? gpuMs : sink->gpuMsSmoothed * 0.9 + gpuMs * 0.1;
                ++sink->samples;
                ++sink->processed;
            }];
            // Committed before Qt commits this frame on the same queue, so it runs first.
            [cb commit];
            if (ok) {
                rs.shown = slot;
                rs.shownHasBefore = withBefore;
                QMutexLocker lock(&sink_->mutex);
                sink_->inW = inW; sink_->inH = inH; sink_->outW = outW; sink_->outH = outH;
                sink_->effectiveQuality = effectiveQuality;
            }
        }
    }
    if (rs.shown < 0) {
        delete old;
        return nullptr;
    }

    auto* root = old;
    QSGSimpleTextureNode* main = nullptr;
    QSGSimpleTextureNode* before = nullptr;
    QSGSimpleRectNode* divider = nullptr;
    if (!root) {
        root = new QSGNode;
        main = new QSGSimpleTextureNode;
        before = new QSGSimpleTextureNode;
        divider = new QSGSimpleRectNode;
        divider->setColor(QColor(255, 255, 255, 200));
        root->appendChildNode(main);
        root->appendChildNode(before);
        root->appendChildNode(divider);
    } else {
        main = static_cast<QSGSimpleTextureNode*>(root->childAtIndex(0));
        before = static_cast<QSGSimpleTextureNode*>(root->childAtIndex(1));
        divider = static_cast<QSGSimpleRectNode*>(root->childAtIndex(2));
    }

    const int s = rs.shown;
    const QSize picture(int(rs.out[s].width), int(rs.out[s].height));
    if (!rs.qsgOut[s]) rs.qsgOut[s] = QNativeInterface::QSGMetalTexture::fromNative(rs.out[s], win, picture);
    main->setTexture(rs.qsgOut[s]);
    main->setFiltering(QSGTexture::Linear);
    // Letterbox / pillarbox: the picture keeps its aspect ratio in the item.
    const double fit = std::min(width() / picture.width(), height() / picture.height());
    const QSizeF shown(picture.width() * fit, picture.height() * fit);
    const QRectF rect((width() - shown.width()) / 2, (height() - shown.height()) / 2, shown.width(), shown.height());
    main->setRect(rect);

    if (compare_ && rs.shownHasBefore && rs.before[s]) {
        if (!rs.qsgBefore[s]) rs.qsgBefore[s] = QNativeInterface::QSGMetalTexture::fromNative(rs.before[s], win, picture);
        before->setTexture(rs.qsgBefore[s]);
        before->setFiltering(QSGTexture::Linear);
        const double split = comparePosition_;
        before->setRect(QRectF(rect.x(), rect.y(), rect.width() * split, rect.height()));
        before->setSourceRect(QRectF(0, 0, picture.width() * split, picture.height()));
        divider->setRect(QRectF(rect.x() + rect.width() * split - 1, rect.y(), 2, rect.height()));
    } else {
        before->setTexture(rs.qsgOut[s]);
        before->setRect(QRectF());
        divider->setRect(QRectF());
    }
    return root;
}
