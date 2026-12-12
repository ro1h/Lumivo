// The macOS picture: a Qt Quick item that pulls the newest frame from a
// FrameSource, upscales it with the selected engine on Qt's own Metal device
// and queue, and shows the result as a scene-graph texture. No CPU copies,
// no extra window: what OBS window capture sees is exactly this item.
#pragma once

#include <QElapsedTimer>
#include <QMutex>
#include <QQuickItem>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

#include <atomic>
#include <memory>

namespace lumivo::mac { class FrameSource; struct RenderState; struct StatsSink; }

class MacVideoItem : public QQuickItem {
    Q_OBJECT
    // 0 Automatic, 1 MetalFX, 2 Metal, 3 Core ML AI
    Q_PROPERTY(int engine READ engine WRITE setEngine NOTIFY settingsChanged)
    // 0 Performance, 1 Balanced, 2 Quality, 3 Ultra Quality
    Q_PROPERTY(int quality READ quality WRITE setQuality NOTIFY settingsChanged)
    Q_PROPERTY(qreal sharpness READ sharpness WRITE setSharpness NOTIFY settingsChanged)
    // Target picture size; 0 x 0 follows the item's size in device pixels.
    // The picture keeps its aspect ratio inside the target.
    Q_PROPERTY(int targetWidth READ targetWidth WRITE setTargetWidth NOTIFY settingsChanged)
    Q_PROPERTY(int targetHeight READ targetHeight WRITE setTargetHeight NOTIFY settingsChanged)
    Q_PROPERTY(bool adaptive READ adaptive WRITE setAdaptive NOTIFY settingsChanged)
    Q_PROPERTY(bool compare READ compare WRITE setCompare NOTIFY settingsChanged)
    Q_PROPERTY(qreal comparePosition READ comparePosition WRITE setComparePosition NOTIFY settingsChanged)
    Q_PROPERTY(bool hasSource READ hasSource NOTIFY sourceChanged)
    Q_PROPERTY(bool live READ live NOTIFY sourceChanged)
    Q_PROPERTY(QString title READ title NOTIFY sourceChanged)
    Q_PROPERTY(QString error READ error NOTIFY statsChanged)
    Q_PROPERTY(QString note READ note NOTIFY statsChanged)
    Q_PROPERTY(bool paused READ paused NOTIFY statsChanged)
    Q_PROPERTY(qreal position READ position NOTIFY statsChanged)
    Q_PROPERTY(qreal duration READ duration NOTIFY statsChanged)
    Q_PROPERTY(QVariantMap stats READ stats NOTIFY statsChanged)
    Q_PROPERTY(bool metalFxAvailable READ metalFxAvailable NOTIFY hardwareChanged)
    Q_PROPERTY(bool aiAvailable READ aiAvailable NOTIFY hardwareChanged)
    Q_PROPERTY(QVariantMap hardware READ hardware NOTIFY hardwareChanged)

public:
    explicit MacVideoItem(QQuickItem* parent = nullptr);
    ~MacVideoItem() override;

    int engine() const { return engine_; }
    void setEngine(int value);
    int quality() const { return quality_; }
    void setQuality(int value);
    qreal sharpness() const { return sharpness_; }
    void setSharpness(qreal value);
    int targetWidth() const { return targetWidth_; }
    void setTargetWidth(int value);
    int targetHeight() const { return targetHeight_; }
    void setTargetHeight(int value);
    bool adaptive() const { return adaptive_; }
    void setAdaptive(bool value);
    bool compare() const { return compare_; }
    void setCompare(bool value);
    qreal comparePosition() const { return comparePosition_; }
    void setComparePosition(qreal value);

    bool hasSource() const;
    bool live() const;
    QString title() const;
    QString error() const;
    QString note() const;
    bool paused() const;
    qreal position() const;
    qreal duration() const;
    QVariantMap stats() const { return stats_; }
    bool metalFxAvailable() const { return hardware_.value(QStringLiteral("metalFx")).toBool(); }
    bool aiAvailable() const { return hardware_.value(QStringLiteral("coreMl")).toBool(); }
    QVariantMap hardware() const { return hardware_; }

    Q_INVOKABLE bool openFile(const QUrl& url);
    Q_INVOKABLE bool openCapture(const QString& deviceId);
    Q_INVOKABLE void close();
    Q_INVOKABLE void togglePause();
    Q_INVOKABLE void seek(qreal seconds);
    Q_INVOKABLE void setVolume(qreal volume);
    Q_INVOKABLE QVariantList captureDevices() const;

signals:
    void settingsChanged();
    void sourceChanged();
    void statsChanged();
    void hardwareChanged();

protected:
    QSGNode* updatePaintNode(QSGNode* old, UpdatePaintNodeData*) override;
    void releaseResources() override;

private:
    void attachSource(std::unique_ptr<lumivo::mac::FrameSource> source);
    void refreshStats();
    void onWindowChanged(QQuickWindow* window);

    int engine_ = 0, quality_ = 1, targetWidth_ = 0, targetHeight_ = 0;
    qreal sharpness_ = 0.35, comparePosition_ = 0.5;
    bool adaptive_ = true, compare_ = false;

    // Owned by the GUI thread; the render thread reads it only while the GUI
    // thread is blocked in updatePaintNode (the scene-graph sync point).
    std::shared_ptr<lumivo::mac::FrameSource> source_;
    // Render-thread objects (Metal textures, upscaler, texture cache).
    std::shared_ptr<lumivo::mac::RenderState> render_;

    // Written by the render thread and Metal completion handlers, read by the
    // stats timer on the GUI thread.
    std::shared_ptr<lumivo::mac::StatsSink> sink_;
    std::atomic<uint64_t> renderedFrames_{0};

    QTimer statsTimer_;
    QElapsedTimer statsClock_;
    uint64_t lastIn_ = 0, lastRendered_ = 0, lastProcessed_ = 0;
    QVariantMap stats_, hardware_;
    QMetaObject::Connection swapConnection_;
};
