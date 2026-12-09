// QML bridge: RemotePlay responsibilities.
#include "../QmlPlayerBridge_p.h"
#include "lumivo/remoteplay/GamepadButtonMap.h"

#include <array>

namespace lumivo::ui {
namespace {
QVariantList identityGamepadTargets() {
    QVariantList list;
    for (const auto bit : remoteplay::GamepadButtonMap::identity().targets()) list.push_back(int(bit));
    return list;
}
remoteplay::GamepadButtonMap gamepadMapFromList(const QVariantList& list) {
    using Map = remoteplay::GamepadButtonMap;
    if (list.size() != Map::Count) return Map::identity();
    std::array<uint32_t, Map::Count> targets{};
    for (int i = 0; i < list.size(); ++i) {
        bool ok = false;
        const int n = list.at(i).toInt(&ok);
        if (!ok || n < 0) return Map::identity();
        targets[size_t(i)] = uint32_t(n);
    }
    return Map::fromTargets(targets).value_or(Map::identity());
}
}
// --- PS5 Remote Play (P4-e) ---------------------------------------------------
namespace {
constexpr uint32_t kPs5Bitrates[] = {5000, 10000, 15000, 20000, 30000, 50000, 80000, 100000};
#ifdef LUMIVO_ENABLE_REMOTEPLAY
std::filesystem::path ps5Settings() { return remoteplay::profileDirectory() / L"settings.ini"; }
QString ps5EndMessage(const engine::EngineController::RemoteStreamEndStatus& state) {
    if (state.ending) return state.standby ? QmlPlayerBridge::tr("Sending Rest Mode request to console, please wait…") : QmlPlayerBridge::tr("Disconnecting stream…");
    if (!state.requested || !state.finished) return {};
    if (state.error && state.disconnected) return QmlPlayerBridge::tr("Stream ended; the console state request did not complete (error %1).").arg(state.error);
    if (state.error) return QmlPlayerBridge::tr("Failed to send Rest Mode request (error %1). You can retry or just disconnect the stream.").arg(state.error);
    if (state.disconnected) return state.standby ? QmlPlayerBridge::tr("Console rest mode request sent; stream disconnected.") : QmlPlayerBridge::tr("Stream disconnected; console remains running.");
    return {};
}
#endif
}
QVariantMap QmlPlayerBridge::ps5() const {
    QVariantMap out = impl_->ps5Form;
    out["status"] = impl_->ps5Status;
    out["busy"] = impl_->ps5Busy;
    out["profile"] = QString::fromStdWString(impl_->ps5Profile);
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    out["available"] = true;
    const auto& s = impl_->snapshot;
    const bool pending = impl_->openingSource && impl_->ps5OpenGen == impl_->liveOpenGen;
    const bool opening = (s.remotePlay && s.transport == engine::TransportState::Opening) || (impl_->ps5Watching && impl_->openingSource);
    out["active"] = pending || (s.remotePlay && (s.running || s.transport == engine::TransportState::Opening || s.transport == engine::TransportState::Stopping));
    out["state"] = s.remotePlay && s.failed ? QStringLiteral("failed")
        : s.remotePlay && s.remoteRecovering ? QStringLiteral("recovering")
        : opening ? QStringLiteral("starting")
        : ps5VideoActive() ? QStringLiteral("connected") : QStringLiteral("off");
    const auto ending = impl_->engine.remotePlayEndStatus();
    out["canEndStream"] = ending.canEnd;
    out["canStandby"] = ending.canEnd && ending.connected;
    out["ending"] = ending.ending;
    out["endMessage"] = ps5EndMessage(ending);
    const auto c = impl_->controller.capabilities();
    out["controller"] = c.connected;
    out["pad"] = c.connected ? QString::fromStdString(c.name) : QString{};
    out["gyro"] = c.gyro && c.accel;
    out["calibrating"] = c.calibrating;
    out["touchpadPressOnly"] = impl_->prefBool("ps5TouchpadPressOnly",false);
    out["micMuted"] = impl_->ps5MicMuted;
#else
    out["available"] = false;
    out["canEndStream"] = false;
    out["canStandby"] = false;
    out["ending"] = false;
    out["endMessage"] = QString();
#endif
    return out;
}
QVariantList QmlPlayerBridge::ps5Profiles() const { return impl_->ps5ProfileList; }
QObject* QmlPlayerBridge::psnModel() const {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    return impl_->psn.get();
#else
    return nullptr;
#endif
}

bool QmlPlayerBridge::ps5VideoActive() const {
    const auto& snapshot = impl_->snapshot;
    return snapshot.remotePlay && snapshot.running && !snapshot.failed &&
           snapshot.transport != engine::TransportState::Stopping;
}

QVariantMap QmlPlayerBridge::ps5StreamStatistics() const {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    if (ps5VideoActive()) {
        const auto& snapshot = impl_->snapshot;
        const auto& stream = snapshot.remoteStream;
        const auto& requested = stream.requestedProfile;
        const auto codec = requested.codec == remoteplay::Codec::H264 ? QStringLiteral("H.264") : QStringLiteral("H.265");
        QVariantMap result{
            {"width", snapshot.sourceWidth}, {"height", snapshot.sourceHeight},
            {"codec", stream.decodeConfirmed ? codec : QString()},
            {"hdr", snapshot.sourceHdrLabel != L"SDR" && !snapshot.sourceHdrLabel.empty()},
            {"hardware", stream.hardwareDecode}, {"decodeConfirmed", stream.decodeConfirmed},
            {"decodeMs", stream.decodeMeanMs.value_or(0.0)},
            {"videoMbps", stream.ratesReady ? stream.videoMbps : 0.0},
            {"requestedMbps", double(requested.bitrateKbps) / 1000.0},
            {"receivedFps", stream.ratesReady ? stream.receivedFps : 0.0},
            {"decodedFps", stream.ratesReady ? stream.decodedFps : 0.0},
            {"submitFps", snapshot.submissionFps.value_or(0.0)},
            {"dropped", qulonglong(snapshot.remoteIngressDropped + snapshot.remotePlaySkipped)}
        };
        if (stream.packetWindow) {
            result["packets"] = qulonglong(stream.packetWindow->received);
            result["lost"] = qulonglong(stream.packetWindow->lost);
        }
        return result;
    }
#endif
    return {};
}

// --- PC streaming (Moonlight / Sunshine) -----------------------------------------------------------
QObject* QmlPlayerBridge::moonlightModel() const {
#ifdef LUMIVO_ENABLE_MOONLIGHT
    return impl_->moonlight.get();
#else
    return nullptr;
#endif
}
bool QmlPlayerBridge::moonlightCaptured() const {
#ifdef LUMIVO_ENABLE_MOONLIGHT
    return impl_->streamInput && impl_->streamInput->captured();
#else
    return false;
#endif
}
bool QmlPlayerBridge::moonlightStatsVisible() const {
    return impl_->streamStatsVisible;
}
void QmlPlayerBridge::setMoonlightStatsVisible(bool visible) {
    if (impl_->streamStatsVisible == visible) return;
    impl_->streamStatsVisible = visible;
    emit moonlightUiChanged();
}
void QmlPlayerBridge::openMoonlightDialog() { emit navigate(QStringLiteral("moonlight")); }

// --- Xbox home streaming (unofficial) ------------------------------------------------------------------
QObject* QmlPlayerBridge::xboxModel() const {
#ifdef LUMIVO_ENABLE_XBOX
    return impl_->xbox.get();
#else
    return nullptr;
#endif
}
void QmlPlayerBridge::openXboxDialog() { emit navigate(QStringLiteral("xbox")); }
void QmlPlayerBridge::xboxDisconnect() {
#ifdef LUMIVO_ENABLE_XBOX
    if (impl_->snapshot.xboxActive) stopPlayback();
#endif
}
QVariantMap QmlPlayerBridge::xboxControl() const {
    QVariantMap out;
#ifdef LUMIVO_ENABLE_XBOX
    out = impl_->xboxControlState;
    out["available"] = true;
    out["enabled"] = impl_->prefBool("xboxCaptureControl", false);
    out["background"] = impl_->prefBool("xboxControlBackground", false);
    out["host"] = impl_->prefs.value("xboxControlHost");
    if (!out.contains("transportEngine")) {
        const bool v2 = xboxControlV2();
        out["transportEngine"] = v2 ? 2 : 1;
        out["v2"] = v2;
    }
#endif
    return out;
}
bool QmlPlayerBridge::xboxControlV2() const {
#ifdef LUMIVO_ENABLE_XBOX
    const auto& i = *impl_;
    const auto& s = i.snapshot;
    if (s.xboxActive && (s.running || s.transport == engine::TransportState::Opening)) {
        if (s.xbox.transportEngine == 1 || s.xbox.transportEngine == 2) return s.xbox.transportEngine == 2;
    }
    const auto control = i.engine.xboxControlStatus();
    if (control.requested && (control.stream.transportEngine == 1 || control.stream.transportEngine == 2))
        return control.stream.transportEngine == 2;
    if (i.xbox) return i.xbox->state().value("transportEngine", 1).toInt() == 2;
#endif
    return false;
}
bool QmlPlayerBridge::resyncXboxGamepad() {
#ifdef LUMIVO_ENABLE_XBOX
    return impl_->engine.xboxResyncGamepad();
#else
    return false;
#endif
}
uint64_t QmlPlayerBridge::xboxInputTarget() const {
#ifdef LUMIVO_ENABLE_XBOX
    const auto& i = *impl_;
    if (i.snapshot.xboxActive || captureCardLive()) return i.engine.xboxInputTarget();
#endif
    return 0;
}
bool QmlPlayerBridge::xboxCaptureKeyboard() {
#ifdef LUMIVO_ENABLE_XBOX
    auto& i = *impl_;
    if (i.streamInput && i.videoWindow && xboxInputTarget()) {
        i.streamInput->setWindow(GetAncestor(i.videoWindow, GA_ROOT), i.videoWindow);
        return i.streamInput->captureXbox(true);
    }
#endif
    return false;
}
void QmlPlayerBridge::xboxControlSet(const QString& key, const QVariant& value) {
#ifdef LUMIVO_ENABLE_XBOX
    auto& i = *impl_;
    const QString pref = key == "enabled" ? QStringLiteral("xboxCaptureControl") :
        key == "background" ? QStringLiteral("xboxControlBackground") :
        key == "host" ? QStringLiteral("xboxControlHost") : QString{};
    if (pref.isEmpty()) return;
    const bool enabling = key == "enabled" && value.toBool();
    if (enabling && i.snapshot.xboxActive && (i.snapshot.running || i.snapshot.transport == engine::TransportState::Opening)) {
        emit notice(tr("Disconnect full Xbox streaming before enabling capture-card controller mode."), true);
        emit xboxControlChanged();
        return;
    }
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    if (enabling && i.engine.remoteControlRequested()) {
        emit notice(tr("Disconnect the active PS5 controller session first."), true);
        emit xboxControlChanged();
        return;
    }
#endif
    const auto previous = i.prefs;
    i.prefs[pref] = key == "host" ? QVariant(value.toString()) : QVariant(value.toBool());
    if (!i.savePrefs()) {
        i.prefs = previous;
        emit notice(tr("Could not save Xbox controller settings."), true);
        emit xboxControlChanged();
        return;
    }
    if ((key == "enabled" && !enabling) || key == "host") {
        if (i.streamInput && i.streamInput->xboxCaptured()) i.streamInput->releasePs5();
        i.engine.stopXboxControl();
    }
    if (key != "background") i.xboxStatsTicks = 15;
    emit xboxControlChanged();
    tickXbox();
#else
    (void)key;
    (void)value;
#endif
}

#ifdef LUMIVO_ENABLE_XBOX
void QmlPlayerBridge::setupXbox() {
    auto& i = *impl_;
    i.xbox = std::make_unique<ui::XboxModel>();
    connect(i.xbox.get(), &ui::XboxModel::notice, this, &QmlPlayerBridge::notice);
    connect(i.xbox.get(), &ui::XboxModel::changed, this, [this, lastEngine = 1]() mutable {
        const int engine = impl_->xbox ? impl_->xbox->state().value("transportEngine", 1).toInt() : 1;
        if (engine != lastEngine) {
            lastEngine = engine;
            emit xboxControlChanged();
        }
    });
    i.xboxTimer = new QTimer(this);
    i.xboxTimer->setTimerType(Qt::PreciseTimer);
    connect(i.xboxTimer, &QTimer::timeout, this, [this] {
        auto& j = *impl_;
        const auto target = xboxInputTarget();
        const bool focused = QGuiApplication::focusWindow() != nullptr ||
            ((target & 1) && j.prefBool("xboxControlBackground", false));
        j.engine.xboxController(j.controller.poll(focused));
        j.controller.feedback(j.engine.xboxFeedback(), focused);
    });
    i.xbox->setLaunchHandler([this](ui::XboxModel::Launch launch) -> bool {
        auto& j = *impl_;
        const bool startupFullscreen = launch.startupFullscreen;
        if (!acceptSourceRequest(startupFullscreen) || !j.videoWindow) return false;
        if (j.engine.xboxControlStatus().requested) {
            j.engine.stopXboxControl();
            emit notice(tr("Xbox controller mode closed. Connecting full streaming."), false);
        }
        rememberPosition(true);
        emit mediaOpenRequested();
        j.openingSource = true;
        j.openingSessionId = 0;
        j.sourceLabel = L"Xbox · " + launch.label.toStdWString();
        j.resumeSession = 0;
        j.screenFillActive = false;
        const bool pad = launch.desc.gamepad;
        const QString label = launch.label;
        auto request = std::make_shared<source::XboxConnectDesc>(std::move(launch.desc));
        openAfterLivePage(tr("Connecting to Xbox · %1").arg(label), [this, request, pad, startupFullscreen] {
            auto& k = *impl_;
            if (k.preOpen) k.preOpen();
            k.engine.previewView({});
            k.engine.openXbox(k.videoWindow, std::move(*request), k.options);
            bindOpeningSession(startupFullscreen);
            refreshSubtitles({});
            // The protocol sender is independent. The timer supplies the SDL state.
            if (pad) {
                if (!k.acquirePad(Impl::PadXbox)) lumivo::log::warn("xbox-input", "SDL gamepad initialization failed");
                k.xboxTimer->start(4);
            } else {
                if (k.xboxTimer) k.xboxTimer->stop();
                k.releasePad(Impl::PadXbox);
            }
        }, QStringLiteral("min"), startupFullscreen);
        rememberSource(QStringLiteral("xbox"), label);
        return true;
    });
}

void QmlPlayerBridge::tickXbox() {
    auto& i = *impl_;
    if (!i.xbox) return;
    const auto& s = i.snapshot;
    const bool active = s.xboxActive && (s.running || s.transport == engine::TransportState::Opening);
    if (!active && !captureCardLive() && i.xboxTimer->isActive()) {
        i.xboxTimer->stop();
        i.releasePad(Impl::PadXbox);
    }
    const bool periodic = ++i.xboxStatsTicks >= 15;
    if (periodic) i.xboxStatsTicks = 0;
    if (active != i.xboxWasActive) {
        i.xboxWasActive = active;
        i.xbox->updateStream(active, s.xbox);
        emit xboxControlChanged();
    } else if (active && periodic) {
        i.xbox->updateStream(true, s.xbox);
    }
    if (!periodic) return;
    const auto host = i.prefs.value("xboxControlHost").toString();
    const bool enabled = i.prefBool("xboxCaptureControl", false);
    const bool signedIn = i.xbox->state().value("signedIn").toBool();
    bool otherController = false;
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    otherController = i.engine.remoteControlRequested();
#endif
    auto control = i.engine.xboxControlStatus();
    const bool live = captureCardLive();
    if ((!live || !signedIn || !enabled || otherController) && control.requested) {
        if (i.streamInput->xboxCaptured()) i.streamInput->releasePs5();
        i.engine.stopXboxControl();
        control = {};
    }
    if (live && enabled && signedIn && !host.isEmpty() && !control.requested && !otherController) {
        if (auto request = i.xbox->controlRequest(host); request && i.engine.startXboxControl(std::move(*request)))
            control = i.engine.xboxControlStatus();
    }
    QString state = QStringLiteral("off");
    using State = source::XboxStats::State;
    if (enabled && active) state = QStringLiteral("full");
    else if (enabled && otherController) state = QStringLiteral("ps5");
    else if (enabled && !signedIn) state = QStringLiteral("signin");
    else if (enabled && host.isEmpty()) state = QStringLiteral("host");
    else if (control.reconnecting) state = QStringLiteral("retry");
    else if (control.requested) {
        state = control.stream.state == State::Streaming ? QStringLiteral("connected") :
            control.stream.state == State::Failed || control.stream.state == State::Ended ? QStringLiteral("failed") :
            QStringLiteral("starting");
        if (state == QLatin1String("connected") && !i.xboxTimer->isActive()) {
            i.acquirePad(Impl::PadXbox);
            i.xboxTimer->start(4);
        }
    } else if (enabled) state = QStringLiteral("waiting");
    if (!active && state != QLatin1String("connected") && i.xboxTimer->isActive()) {
        i.xboxTimer->stop();
        i.releasePad(Impl::PadXbox);
    }
    const auto c = i.controller.capabilities();
    const int transportEngine = (control.requested && (control.stream.transportEngine == 1 || control.stream.transportEngine == 2))
        ? control.stream.transportEngine
        : i.xbox->state().value("transportEngine", 1).toInt();
    const QVariantMap next{{"state", state}, {"keepaliveFps", control.stream.receivedFps},
        {"message", i18n::text(control.stream.message)},
        {"transportEngine", transportEngine}, {"v2", transportEngine == 2},
        {"pad", (i.padUsers & Impl::PadXbox) && c.connected ? QString::fromStdString(c.name) : QString{}}};
    if (i.xboxControlState != next) {
        i.xboxControlState = next;
        emit xboxControlChanged();
    }
}
#else
void QmlPlayerBridge::tickXbox() {}
#endif

QObject* QmlPlayerBridge::ps5Input() const {
#if defined(LUMIVO_ENABLE_REMOTEPLAY) || defined(LUMIVO_ENABLE_XBOX)
    return impl_->streamInput.get();
#else
    return nullptr;
#endif
}

uint64_t QmlPlayerBridge::ps5InputTarget() const {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    const auto& i = *impl_;
    const auto& s = i.snapshot;
    if (s.remotePlay)
        return s.running && i.controllerTimer && i.controllerTimer->isActive() ? (s.sessionId << 1) : 0;
    if (!i.ps5ControlTimer || !i.ps5ControlTimer->isActive() || !captureCardLive()) return 0;
    const auto st = i.engine.remoteControlStatus();
    if (st.requested && st.alive && st.connected && !st.recovering && !st.pinRequired)
        return (s.sessionId << 1) | 1;
#endif
    return 0;
}

bool QmlPlayerBridge::ps5CaptureKeyboard() {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    auto& i = *impl_;
    if (i.streamInput && i.videoWindow && ps5InputTarget()) {
        i.streamInput->setWindow(GetAncestor(i.videoWindow, GA_ROOT), i.videoWindow);
        return i.streamInput->capturePs5(true);
    }
#endif
    return false;
}

void QmlPlayerBridge::moonlightCapture(bool on) {
#ifdef LUMIVO_ENABLE_MOONLIGHT
    auto& i = *impl_;
    if (!i.streamInput) return;
    if (!on) {
        i.moonlightWantCapture = false;
        i.streamInput->capture(false);
        return;
    }
    if (!i.snapshot.moonlightActive || !i.videoWindow) return;
    i.streamInput->setWindow(GetAncestor(i.videoWindow, GA_ROOT));
    // The tick keeps trying until the window is in the foreground (right after connecting it may not be yet).
    i.moonlightWantCapture = !i.streamInput->capture(true);
#else
    (void)on;
#endif
}

void QmlPlayerBridge::moonlightDisconnect() {
#ifdef LUMIVO_ENABLE_MOONLIGHT
    moonlightCapture(false);
    if (impl_->snapshot.moonlightActive) stopPlayback();
#endif
}

#ifdef LUMIVO_ENABLE_MOONLIGHT
void QmlPlayerBridge::setupMoonlight() {
    auto& i = *impl_;
    i.moonlight = std::make_unique<ui::MoonlightModel>();
    connect(i.streamInput.get(), &ui::StreamInputCapture::capturedChanged, this, [this](bool) { emit moonlightUiChanged(); });
    connect(i.streamInput.get(), &ui::StreamInputCapture::releaseRequested, this, [this] {
        impl_->moonlightWantCapture = false;
        emit notice(tr("Keyboard and mouse released (click the picture to capture again)"), false);
    });
    connect(i.streamInput.get(), &ui::StreamInputCapture::quitRequested, this, [this] { moonlightDisconnect(); });
    connect(i.streamInput.get(), &ui::StreamInputCapture::statsRequested, this, [this] { setMoonlightStatsVisible(!moonlightStatsVisible()); });
    connect(i.moonlight.get(), &ui::MoonlightModel::notice, this, &QmlPlayerBridge::notice);
    connect(i.moonlight.get(), &ui::MoonlightModel::manualOpenRequested, this, [this] { impl_->startupFullscreen.cancel(); });
    i.moonlight->setLaunchHandler([this](ui::MoonlightModel::Launch launch) -> bool {
        auto& j = *impl_;
        const bool startupFullscreen = launch.startupFullscreen;
        if (!acceptSourceRequest(startupFullscreen) || !j.videoWindow) return false;
        rememberPosition(true);
        emit mediaOpenRequested();
        j.openingSource = true;
        j.openingSessionId = 0;
        j.sourceLabel = L"PC · " + launch.label.toStdWString();
        j.resumeSession = 0;
        j.screenFillActive = false;
        const bool pad = (launch.desc.options.gamepadMask & 1) != 0;
        j.moonlightWantCapture = launch.captureInput;
        const QString label = launch.label;
        auto request = std::make_shared<source::MoonlightConnectDesc>(std::move(launch.desc));
        openAfterLivePage(tr("Connecting to %1").arg(label), [this, request, pad, startupFullscreen] {
            auto& k = *impl_;
            if (k.preOpen) k.preOpen();
            k.engine.previewView({});
            k.engine.openMoonlight(k.videoWindow, std::move(*request), k.options);
            bindOpeningSession(startupFullscreen);
            refreshSubtitles({});
#ifdef LUMIVO_ENABLE_REMOTEPLAY
            // The pad is polled on the UI thread at 250 Hz and sent only when it changes.
            if (pad) {
                if (!k.acquirePad(Impl::PadMoonlight)) lumivo::log::warn("moonlight-input", "SDL gamepad initialization failed");
                if (!k.moonlightTimer) {
                    k.moonlightTimer = new QTimer(this);
                    k.moonlightTimer->setTimerType(Qt::PreciseTimer);
                    connect(k.moonlightTimer, &QTimer::timeout, this, [this] {
                        auto& m = *impl_;
                        if (!m.snapshot.moonlightActive) { m.releasePad(Impl::PadMoonlight); m.moonlightTimer->stop(); return; }
                        const bool focused = QGuiApplication::focusWindow() != nullptr;
                        m.engine.moonlightController(m.controller.poll(focused));
                        m.controller.feedback(m.engine.moonlightFeedback(), focused);
                    });
                }
                k.moonlightTimer->start(4);
            } else {
                if (k.moonlightTimer) k.moonlightTimer->stop();
                k.releasePad(Impl::PadMoonlight);
            }
#else
            (void)pad;
#endif
        }, QStringLiteral("min"), startupFullscreen);
        rememberSource(QStringLiteral("moonlight"), label);
        return true;
    });
}

void QmlPlayerBridge::tickMoonlight() {
    auto& i = *impl_;
    if (!i.moonlight) return;
    const auto& s = i.snapshot;
    const bool active = s.moonlightActive;
    if (active != i.moonlightWasActive) {
        i.moonlightWasActive = active;
        if (!active) {
            i.moonlightWantCapture = false;
            if (i.streamInput) i.streamInput->capture(false);
        }
        i.moonlight->updateStream(active, s.moonlight);
    } else if (active && ++i.moonlightStatsTicks >= 15) {
        i.moonlightStatsTicks = 0;
        i.moonlight->updateStream(true, s.moonlight);
    }
    // Take the keyboard and mouse as soon as the picture is up (and again when the window comes to the front).
    if (active && i.moonlightWantCapture && s.moonlight.state == source::MoonlightStats::State::Streaming) moonlightCapture(true);
}
#else
void QmlPlayerBridge::tickMoonlight() {}
#endif
void QmlPlayerBridge::ps5Load() {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    auto& i = *impl_;
    try {
        const auto directory = remoteplay::profileDirectory();
        if (!i.psn) {
            i.psn = std::make_unique<PsnService>(directory);
            connect(i.psn.get(), &PsnService::changed, this, &QmlPlayerBridge::psnChanged);
            emit psnChanged();
        }
        if (i.ps5Profile.empty()) {
            wchar_t last[80]{};
            GetPrivateProfileStringW(L"RemotePlay", L"LastProfile", L"", last, 80, ps5Settings().c_str());
            const std::wstring name = last;
            if (!name.empty() && name.find_first_of(L"/\\:") == std::wstring::npos) i.ps5Profile = name;
        }
        i.ps5ProfileList.clear();
        unsigned failures = 0;
        auto add = [&](const std::filesystem::path& path) {
            remoteplay::ProfileLoadError error{};
            auto saved = remoteplay::loadProfile(path, &error);
            if (saved) i.ps5ProfileList << QVariantMap{{"id", QString::fromStdWString(path.filename().wstring())},
                                                      {"label", QString::fromStdString(saved->host)}};
            else if (error != remoteplay::ProfileLoadError::Missing) ++failures;
        };
        add(directory / "remoteplay-profile.dat");
        std::error_code ec; size_t scanned = 0;
        for (std::filesystem::directory_iterator it(directory, ec), end; !ec && it != end && i.ps5ProfileList.size() < 64 && scanned < 256; it.increment(ec), ++scanned) {
            const auto id = it->path().stem().wstring();
            if (it->path().extension() == ".dat" && id.size() == 32 &&
                std::all_of(id.begin(), id.end(), [](wchar_t c) { return (c >= L'0' && c <= L'9') || (c >= L'a' && c <= L'f'); }))
                add(it->path());
        }
        // A pairing made or found in the PS5 dialog lets a waiting PS5 controller mode start.
        if (!i.ps5ProfileList.isEmpty()) i.ps5ControlNoPair = false;
        bool known = false;
        for (const auto& p : i.ps5ProfileList) known = known || p.toMap().value("id").toString() == QString::fromStdWString(i.ps5Profile);
        if (!known) i.ps5Profile = i.ps5ProfileList.isEmpty() ? std::wstring{} : i.ps5ProfileList.front().toMap().value("id").toString().toStdWString();
        // Form defaults, then the selected pairing's own values. Only when the
        // pairing changed: the same pairing keeps edits not yet saved by a connect.
        if (i.ps5FormProfile != i.ps5Profile) {
            i.ps5FormProfile = i.ps5Profile;
            wchar_t savedMode[16]{};
            GetPrivateProfileStringW(L"RemotePlay", L"ConnectionMode", L"", savedMode, 16, ps5Settings().c_str());
            QString connectionMode = QString::fromWCharArray(savedMode);
            if (connectionMode != QLatin1String("psn") && connectionMode != QLatin1String("local")) connectionMode.clear();
            wchar_t savedDuid[80]{};
            GetPrivateProfileStringW(L"RemotePlay", L"PsnDuid", L"", savedDuid, 80, ps5Settings().c_str());
            QString psnDuid = QString::fromWCharArray(savedDuid).toLower();
            if (psnDuid.size() != 64 || !std::all_of(psnDuid.begin(), psnDuid.end(), [](QChar c) {
                    return (c >= QLatin1Char('0') && c <= QLatin1Char('9')) || (c >= QLatin1Char('a') && c <= QLatin1Char('f'));
                })) psnDuid.clear();
            const QString effectiveMode = connectionMode.isEmpty() ? (i.ps5Profile.empty() ? QStringLiteral("psn") : QStringLiteral("local")) : connectionMode;
            i.ps5Form = QVariantMap{{"host", QString()}, {"account", QString()}, {"quality", 3}, {"codec", 0}, {"bitrate", 2}, {"viewOnly", false},
                {"connection", effectiveMode},
                {"psnDuid", psnDuid},
                {"decode", int(std::min(2u, GetPrivateProfileIntW(L"RemotePlay", L"DecodeMode", 0, ps5Settings().c_str())))},
                {"sampling", int(std::min(1u, GetPrivateProfileIntW(L"RemotePlay", L"FineSampling", 1, ps5Settings().c_str())))},
                {"mic", GetPrivateProfileIntW(L"RemotePlay", L"Microphone", 0, ps5Settings().c_str()) != 0}};
            if (!i.ps5Profile.empty())
                if (auto saved = remoteplay::loadProfile(directory / i.ps5Profile)) {
                    i.ps5Form["host"] = QString::fromStdString(saved->host);
                    i.ps5Form["account"] = QString::fromStdString(remoteplay::accountIdToBase64(saved->credentials.accountId));
                    i.ps5Form["quality"] = (saved->video.height == 1080 ? 2 : 0) + (saved->video.fps == 60 ? 1 : 0);
                    i.ps5Form["codec"] = int(saved->video.codec);
                    const auto found = std::find(std::begin(kPs5Bitrates), std::end(kPs5Bitrates), saved->video.bitrateKbps);
                    i.ps5Form["bitrate"] = found == std::end(kPs5Bitrates) ? 2 : int(found - std::begin(kPs5Bitrates));
                    i.ps5Form["viewOnly"] = saved->viewOnly;
                }
            if (connectionMode == QLatin1String("psn")) {
                i.ps5Form["quality"] = int(std::min(3u, GetPrivateProfileIntW(L"RemotePlay", L"PsnQuality", 3, ps5Settings().c_str())));
                i.ps5Form["codec"] = int(std::min(2u, GetPrivateProfileIntW(L"RemotePlay", L"PsnCodec", 0, ps5Settings().c_str())));
                i.ps5Form["bitrate"] = int(std::min(7u, GetPrivateProfileIntW(L"RemotePlay", L"PsnBitrate", 2, ps5Settings().c_str())));
                i.ps5Form["decode"] = int(std::min(2u, GetPrivateProfileIntW(L"RemotePlay", L"PsnDecode", 0, ps5Settings().c_str())));
                i.ps5Form["sampling"] = int(std::min(1u, GetPrivateProfileIntW(L"RemotePlay", L"PsnSampling", 1, ps5Settings().c_str())));
                i.ps5Form["viewOnly"] = GetPrivateProfileIntW(L"RemotePlay", L"PsnViewOnly", 0, ps5Settings().c_str()) != 0;
            }
        }
        if (i.ps5Status.isEmpty())
            i.ps5Status = failures ? tr("A pairing record cannot be read or decrypted; details in the log. Use the original Windows account and do not delete the original.")
                        : !i.ps5Profile.empty() ? tr("Loaded the saved host; just click Connect, no need to enter the 8-digit pairing code again.")
                        : tr("For first-time use, choose PSN and sign in to connect directly to a Remote Play-enabled PS5 or primary PS4; LAN pairing remains available.");
        lumivo::log::info("remoteplay-ui", std::format("profiles={} readFailures={}", i.ps5ProfileList.size(), failures));
    } catch (...) {
        impl_->ps5Status = tr("Could not read the Remote Play folder; existing pairing files are left untouched.");
    }
#else
    impl_->ps5Status = tr("This version does not include the PS5 Remote Play component.");
#endif
    emit ps5Changed();
}
bool QmlPlayerBridge::ps5Set(const QString& key, const QVariant& value) {
    static const QHash<QString, std::pair<int, int>> ranges{{"quality", {0, 3}}, {"codec", {0, 2}}, {"bitrate", {0, 7}}, {"decode", {0, 2}}, {"sampling", {0, 1}}};
    if (ranges.contains(key)) {
        bool ok = false; const int n = value.toInt(&ok); const auto [low, high] = ranges.value(key);
        if (!ok || n < low || n > high) return false;
        impl_->ps5Form[key] = n;
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    } else if(key==QLatin1String("touchpadPressOnly")){
        const auto before=impl_->prefs;
        const bool enabled=value.toBool();
        impl_->prefs[QStringLiteral("ps5TouchpadPressOnly")]=enabled;
        if(!impl_->savePrefs()){
            impl_->prefs=before;
            emit notice(tr("Could not save settings. Check the log."),true);
            return false;
        }
        impl_->engine.setRemotePlayTouchpadPressOnly(enabled);
#endif
    } else if (key == QLatin1String("viewOnly") || key == QLatin1String("mic")) impl_->ps5Form[key] = value.toBool();
    else if (key == QLatin1String("connection")) {
        const auto mode = value.toString();
        if (mode != QLatin1String("local") && mode != QLatin1String("psn")) return false;
        impl_->ps5Form[key] = mode;
        impl_->ps5Status.clear();
    } else if (key == QLatin1String("psnDuid")) {
        const auto id = value.toString().toLower();
        if (id.size() != 64 || !std::all_of(id.begin(), id.end(), [](QChar c) {
                return (c >= QLatin1Char('0') && c <= QLatin1Char('9')) || (c >= QLatin1Char('a') && c <= QLatin1Char('f'));
            })) return false;
        impl_->ps5Form[key] = id;
    }
    else if (key == QLatin1String("host") || key == QLatin1String("account")) impl_->ps5Form[key] = value.toString().trimmed();
    else return false;
    emit ps5Changed();
    return true;
}
QVariantList QmlPlayerBridge::gamepadButtonMap() const {
    const auto stored = impl_->prefs.value(QStringLiteral("gamepadButtonMap")).toList();
    if (stored.size() != remoteplay::GamepadButtonMap::Count) return identityGamepadTargets();
    QVariantList list;
    for (const auto bit : gamepadMapFromList(stored).targets()) list.push_back(int(bit));
    return list;
}
void QmlPlayerBridge::applySavedGamepadButtonMap() {
#if defined(LUMIVO_ENABLE_REMOTEPLAY) || defined(LUMIVO_ENABLE_XBOX)
    impl_->controller.setButtonMap(gamepadMapFromList(impl_->prefs.value(QStringLiteral("gamepadButtonMap")).toList()));
#else
    (void)impl_;
#endif
}
bool QmlPlayerBridge::commitGamepadButtonMap(const QVariantList& targets) {
    using Map = remoteplay::GamepadButtonMap;
    if (targets.size() != Map::Count) return false;
    std::array<uint32_t, Map::Count> raw{};
    for (int i = 0; i < targets.size(); ++i) {
        bool ok = false;
        const int n = targets.at(i).toInt(&ok);
        if (!ok || n < 0) return false;
        raw[size_t(i)] = uint32_t(n);
    }
    const auto parsed = Map::fromTargets(raw);
    if (!parsed) return false;
    QVariantList stored;
    for (const auto bit : parsed->targets()) stored.push_back(int(bit));
    const auto before = impl_->prefs;
    impl_->prefs[QStringLiteral("gamepadButtonMap")] = stored;
    if (!impl_->savePrefs()) {
        impl_->prefs = before;
        emit notice(tr("Could not save settings. Check the log."), true);
        return false;
    }
#if defined(LUMIVO_ENABLE_REMOTEPLAY) || defined(LUMIVO_ENABLE_XBOX)
    impl_->controller.setButtonMap(*parsed);
#endif
    emit gamepadButtonMapChanged();
    return true;
}
bool QmlPlayerBridge::setGamepadButton(int source, int target) {
    if (target < 0) return false;
    auto map = gamepadMapFromList(impl_->prefs.value(QStringLiteral("gamepadButtonMap")).toList());
    if (!map.set(source, uint32_t(target))) return false;
    QVariantList stored;
    for (const auto bit : map.targets()) stored.push_back(int(bit));
    return commitGamepadButtonMap(stored);
}
bool QmlPlayerBridge::resetGamepadButtonMap() {
    return commitGamepadButtonMap(identityGamepadTargets());
}
void QmlPlayerBridge::ps5SelectProfile(const QString& id) {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    if (impl_->ps5Busy) return;
    impl_->ps5Profile = id.toStdWString();
    WritePrivateProfileStringW(L"RemotePlay", L"LastProfile", impl_->ps5Profile.c_str(), ps5Settings().c_str());
    impl_->ps5Status.clear();
    ps5Load();
    if (impl_->engine.remoteControlRequested()) startPs5Control(true);
#else
    Q_UNUSED(id);
#endif
}
#ifdef LUMIVO_ENABLE_REMOTEPLAY
namespace {
remoteplay::VideoProfile ps5Video(const QVariantMap& f) {
    remoteplay::VideoProfile p; const int q = f.value("quality").toInt();
    p.width = q < 2 ? 1280 : 1920; p.height = q < 2 ? 720 : 1080; p.fps = (q == 0 || q == 2) ? 30 : 60;
    p.codec = static_cast<remoteplay::Codec>(std::clamp(f.value("codec").toInt(), 0, 2));
    p.bitrateKbps = kPs5Bitrates[std::clamp(f.value("bitrate").toInt(), 0, 7)];
    return p;
}
std::string asciiOnly(const QString& s) {
    std::string out;
    for (const QChar c : s) { if (c.unicode() > 127) return {}; out.push_back(char(c.unicode())); }
    return out;
}
}
#endif
// One worker at a time, as the 1.4.4 panel; results are picked up in tickPs5().
#define LUMIVO_PS5_LAUNCH(body) \
    do { if (impl_->ps5Busy) return; \
         impl_->ps5Status = tr("Processing… you can cancel at any time"); \
         impl_->startPs5Worker(std::move(body)); emit ps5Changed(); } while (0)
void QmlPlayerBridge::ps5Scan() {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    if (impl_->ps5Busy) return;
    impl_->ps5Form.remove(QStringLiteral("discoveredHosts"));
    auto work = [](std::stop_token stop) {
        Impl::Ps5Outcome out; auto report = remoteplay::discoverLocalPs5(stop);
        for (const auto& line : report.diagnostics) lumivo::log::info("remoteplay-discovery", line);
        for (auto& h : report.hosts) {
            std::string id = h.consoleId;
            std::transform(id.begin(), id.end(), id.begin(), [](unsigned char c) { return char(std::tolower(c)); });
            out.hosts.push_back({h.host, id});
        }
        out.message = stop.stop_requested() ? L"Search cancelled" : out.hosts.empty()
            ? (report.error ? std::format(L"Host search hit an error ({}); details in the log. You can enter the IP by hand.", report.error) : L"Search finished; no PS5 found. Make sure it is on the same LAN, or enter the IP by hand.")
            : std::format(L"Found {} PS5 consoles.", out.hosts.size());
        return out;
    };
    LUMIVO_PS5_LAUNCH(work);
#endif
}
void QmlPlayerBridge::ps5Pair(const QString& pinText) {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    auto host = asciiOnly(impl_->ps5Form.value("host").toString()), id = asciiOnly(impl_->ps5Form.value("account").toString()), pin = asciiOnly(pinText);
    auto account = remoteplay::accountIdFromBase64(id); if (!account) account = remoteplay::accountIdFromDecimal(id);
    if (!remoteplay::validHost(host) || !account || !remoteplay::parsePairingPin(pin)) {
        impl_->ps5Status = tr("Enter a valid host address, Account ID and 8-digit pairing code."); emit ps5Changed(); return;
    }
    // Same host + account reuses its file; otherwise a fresh random name.
    std::filesystem::path target;
    for (const auto& p : impl_->ps5ProfileList) {
        const auto path = remoteplay::profileDirectory() / p.toMap().value("id").toString().toStdWString();
        if (auto saved = remoteplay::loadProfile(path); saved && saved->host == host && saved->credentials.accountId == *account) target = path;
    }
    if (target.empty()) {
        GUID guid{}; if (FAILED(CoCreateGuid(&guid))) { impl_->ps5Status = tr("Could not allocate the pairing record; try again."); emit ps5Changed(); return; }
        std::string name; const auto* bytes = reinterpret_cast<const unsigned char*>(&guid);
        for (size_t k = 0; k < sizeof(guid); ++k) name += std::format("{:02x}", bytes[k]);
        target = remoteplay::profileDirectory() / (name + ".dat");
    }
    const auto format = ps5Video(impl_->ps5Form);
    auto work = [host = std::move(host), account = *account, pin = std::move(pin), format, target](std::stop_token stop) mutable {
        auto result = remoteplay::pairLocalPs5(host, account, pin, stop); SecureZeroMemory(pin.data(), pin.size());
        Impl::Ps5Outcome out;
        if (result.result.ok && !stop.stop_requested()) {
            remoteplay::NativeConnectRequest request; request.host = host; request.video = format; request.credentials = std::move(result.credentials);
            for (auto byte : result.mac) request.consoleId += std::format("{:02x}", byte);
            if (request.consoleId == "000000000000") request.consoleId.clear();
            if (remoteplay::saveProfile(target, request)) { out.savedPath = target.filename().wstring(); out.message = L"Paired and saved encrypted; you can connect now."; }
            else out.message = L"Paired, but saving failed; check the user folder permissions.";
        } else out.message = result.canceled || stop.stop_requested() ? L"Pairing cancelled" : std::format(L"Pairing failed ({}); check the PS5 pairing code, Account ID and network.", result.result.code);
        return out;
    };
    LUMIVO_PS5_LAUNCH(work);
#else
    Q_UNUSED(pinText);
#endif
}
bool QmlPlayerBridge::ps5Connect() { return ps5Connect(false); }

bool QmlPlayerBridge::ps5Connect(bool startupFullscreen) {
    if (impl_->ps5Busy) return false;
    if (!acceptSourceRequest(startupFullscreen)) return false;
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    auto& i = *impl_;
    const bool psnMode = i.ps5Form.value("connection").toString() == QLatin1String("psn");
    std::optional<remoteplay::NativeConnectRequest> saved;
    QString consoleLabel;
    if (psnMode) {
        if (!i.psn) { i.ps5Status = tr("Please sign in to PSN and select a console first."); emit ps5Changed(); return false; }
        saved.emplace();
        saved->video = ps5Video(i.ps5Form);
        saved->viewOnly = i.ps5Form.value("viewOnly").toBool();
        const auto duid = i.ps5Form.value("psnDuid").toString();
        if (!i.psn->prepareConnection(duid, *saved)) {
            i.ps5Status = i.psn->property("status").toString(); emit ps5Changed(); return false;
        }
        for (const auto& entry : i.psn->property("consoles").toList()) {
            const auto console = entry.toMap();
            if (console.value("id").toString() == duid) { consoleLabel = console.value("label").toString(); break; }
        }
        if (consoleLabel.isEmpty()) consoleLabel = saved->ps5 ? tr("PS5") : tr("Primary PS4");
        if (!saved->ps5) saved->video.codec = remoteplay::Codec::H264;
    } else {
        const auto path = i.ps5Profile.empty() ? std::filesystem::path{} : remoteplay::profileDirectory() / i.ps5Profile;
        saved = path.empty() ? std::nullopt : remoteplay::loadProfile(path);
        const auto host = asciiOnly(i.ps5Form.value("host").toString());
        if (!saved || !remoteplay::validHost(host)) { i.ps5Status = tr("Finish pairing and enter a valid host address first."); emit ps5Changed(); return false; }
        saved->host = host; saved->video = ps5Video(i.ps5Form); saved->viewOnly = i.ps5Form.value("viewOnly").toBool();
        if (!remoteplay::saveProfile(path, *saved)) { i.ps5Status = tr("Could not save the connection settings; check folder permissions."); emit ps5Changed(); return false; }
        consoleLabel = QString::fromStdString(host);
    }
    source::RemotePlayConnectDesc desc; desc.request = std::move(*saved);
    const int decode = std::clamp(i.ps5Form.value("decode").toInt(), 0, 2);
    desc.decodeMode = static_cast<source::RemotePlayConnectDesc::DecodeMode>(decode);
    desc.highQualitySampling = i.ps5Form.value("sampling").toInt() == 1;
    // Voice chat uses the microphone chosen for recording (empty: Windows default).
    desc.microphone = i.ps5Form.value("mic").toBool();
    desc.microphoneId = recordingMicrophoneId().toStdWString();
    // This contains only the transport choice, console ID and video preferences.
    // These are dialog defaults only; the authoritative resume tuple is saved
    // atomically with lastSource before opening any connection below.
    WritePrivateProfileStringW(L"RemotePlay", L"ConnectionMode", psnMode ? L"psn" : L"local", ps5Settings().c_str());
    WritePrivateProfileStringW(L"RemotePlay", L"Microphone", desc.microphone ? L"1" : L"0", ps5Settings().c_str());
    if (psnMode) {
        WritePrivateProfileStringW(L"RemotePlay", L"PsnDuid", i.ps5Form.value("psnDuid").toString().toStdWString().c_str(), ps5Settings().c_str());
        WritePrivateProfileStringW(L"RemotePlay", L"PsnQuality", std::to_wstring(i.ps5Form.value("quality").toInt()).c_str(), ps5Settings().c_str());
        WritePrivateProfileStringW(L"RemotePlay", L"PsnCodec", std::to_wstring(i.ps5Form.value("codec").toInt()).c_str(), ps5Settings().c_str());
        WritePrivateProfileStringW(L"RemotePlay", L"PsnBitrate", std::to_wstring(i.ps5Form.value("bitrate").toInt()).c_str(), ps5Settings().c_str());
        WritePrivateProfileStringW(L"RemotePlay", L"PsnDecode", std::to_wstring(decode).c_str(), ps5Settings().c_str());
        WritePrivateProfileStringW(L"RemotePlay", L"PsnSampling", desc.highQualitySampling ? L"1" : L"0", ps5Settings().c_str());
        WritePrivateProfileStringW(L"RemotePlay", L"PsnViewOnly", desc.request.viewOnly ? L"1" : L"0", ps5Settings().c_str());
    } else {
        WritePrivateProfileStringW(L"RemotePlay", L"DecodeMode", std::to_wstring(decode).c_str(), ps5Settings().c_str());
        WritePrivateProfileStringW(L"RemotePlay", L"FineSampling", desc.highQualitySampling ? L"1" : L"0", ps5Settings().c_str());
    }
    const bool viewOnly = desc.request.viewOnly;
    if (!rememberSource(QStringLiteral("ps5"), consoleLabel)) {
        if (startupFullscreen) i.startupFullscreen.cancel();
        i.ps5Status = tr("Failed to save connection target. Please check config directory permissions and try again.");
        emit ps5Changed();
        return false;
    }
    // The console has one Remote Play slot; the engine ends PS5 controller mode first.
    if (i.engine.remoteControlRequested()) emit notice(tr("PS5 controller control ended: a PS5 allows one Remote Play connection at a time"), false);
    rememberPosition(true);
    // The session id is cleared with the flag: the previous session's id left over here
    // ended "opening" on the next snapshot while the old source still ran.
    emit mediaOpenRequested();
    i.openingSource = true; i.openingSessionId = 0; i.sourceLabel = L"PlayStation · " + consoleLabel.toStdWString(); i.resumeSession = 0; i.screenFillActive = false;
    auto request = std::make_shared<source::RemotePlayConnectDesc>(std::move(desc));
    auto open = [this, request, viewOnly, startupFullscreen] {
        auto& i = *impl_;
        if (i.preOpen) i.preOpen();
        i.engine.previewView({});
        i.engine.openRemotePlay(i.videoWindow, std::move(*request), i.options);
        bindOpeningSession(startupFullscreen);
        refreshSubtitles({});
        // Controller forwarding at 4 ms with a precise timer, matching Xbox and
        // Moonlight. poll() keeps the latest sticks and buttons and queues the
        // motion samples from this interval; the session still sends one state
        // per 4 ms. View-only leaves the pad to the PS5.
        // Started with the session: the poll stops the pad when no session runs.
        if (!viewOnly) {
            if (!i.acquirePad(Impl::PadPs5)) lumivo::log::warn("remoteplay-input", "SDL gamepad initialization failed");
            if (!i.controllerTimer) {
                i.controllerTimer = new QTimer(this);
                i.controllerTimer->setTimerType(Qt::PreciseTimer);
                connect(i.controllerTimer, &QTimer::timeout, this, [this] {
                    auto& j = *impl_;
                    if (j.engine.remotePlayInputActive()) {
                        const bool focused = QGuiApplication::focusWindow() != nullptr;
                        const auto physical = j.controller.poll(focused);
                        if (j.pollGyroCalibration(physical)) emit ps5GyroAimChanged();
                        j.engine.remotePlayController(physical);
                        j.controller.feedback(j.engine.remotePlayFeedback(), focused);
                    } else {
                        j.engine.remotePlayController({}); j.releasePad(Impl::PadPs5); j.controllerTimer->stop();
                    }
                });
            }
            i.controllerTimer->start(4);
        } else {
            if (i.controllerTimer) i.controllerTimer->stop();
            i.releasePad(Impl::PadPs5);
        }
    };
    auto startStream = [this, open = std::move(open), consoleLabel, startupFullscreen] {
        auto& i = *impl_;
        i.ps5OpenGen = i.liveOpenGen + 1;
        openAfterLivePage(tr("Connecting to PlayStation · %1").arg(consoleLabel), open, QStringLiteral("min"), startupFullscreen);
        i.ps5MicMuted = false; // a new session starts unmuted
        i.ps5Watching = true;
        i.ps5Status = tr("Connection started. If the console asks for a login PIN, an input dialog will pop up automatically. Closing this settings panel will not stop the stream.");
    };
    lumivo::log::info("remoteplay-ui", std::format("connect mode={} quality={} codec={} bitrate={} decode={} viewOnly={} mic={}",
        psnMode ? "psn" : "local", i.ps5Form.value("quality").toInt(), i.ps5Form.value("codec").toInt(), i.ps5Form.value("bitrate").toInt(), decode, viewOnly, request->microphone));
    if (psnMode) {
        startStream();
    } else {
        i.ps5OpenGen = ++i.liveOpenGen;
        i.ps5OpenAfterDiscovery = std::move(startStream);
        i.ps5WakePending = false;
        i.ps5Watching = false;
        i.pendingLiveText = i.ps5Status = tr("Establishing PlayStation connection…");
        i.startPs5Worker([&i, request](std::stop_token stop) {
            Impl::Ps5Outcome out;
            using Result = remoteplay::LocalPs5Preparation;
            switch (remoteplay::prepareLocalPs5(request->request, stop, [&i] {
                lumivo::log::info("remoteplay-wake", "standby confirmed, waking PS5");
                i.ps5WakePending = true;
            })) {
            case Result::Ready:
                lumivo::log::info("remoteplay-wake", "PS5 reported ready");
                out.readyToConnect = true;
                break;
            case Result::Undiscovered:
                lumivo::log::info("remoteplay-wake", "PS5 discovery unavailable, connecting directly");
                out.readyToConnect = true;
                break;
            case Result::WakeFailed:
                out.message = L"Could not send the wake request to the PS5. Check the network and try again.";
                break;
            case Result::WakeTimedOut:
                out.message = L"The PS5 did not wake in time. Check the console or turn it on manually and try again.";
                break;
            case Result::Canceled:
                break;
            }
            return out;
        });
        emit snapshotChanged();
    }
    emit ps5Changed();
    return true;
#else
    return false;
#endif
}
void QmlPlayerBridge::ps5Wake() {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    auto saved = impl_->ps5Profile.empty() ? std::nullopt : remoteplay::loadProfile(remoteplay::profileDirectory() / impl_->ps5Profile);
    if (!saved) { impl_->ps5Status = tr("Pairing is needed before waking."); emit ps5Changed(); return; }
    saved->host = asciiOnly(impl_->ps5Form.value("host").toString());
    auto work = [request = std::move(*saved)](std::stop_token stop) {
        Impl::Ps5Outcome out; if (stop.stop_requested()) { out.message = L"Wake cancelled"; return out; }
        auto r = remoteplay::wakeLocalPs5(request);
        out.message = r.ok ? L"Wake request sent; connect once the PS5 has started." : std::format(L"Wake failed ({}); make sure the PS5 is in rest mode, not powered off.", r.code);
        return out;
    };
    LUMIVO_PS5_LAUNCH(work);
#endif
}
void QmlPlayerBridge::ps5Forget() {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    if (impl_->ps5Busy || impl_->ps5Profile.empty()) return;
    std::error_code ec;
    const bool removed = std::filesystem::remove(remoteplay::profileDirectory() / impl_->ps5Profile, ec);
    impl_->ps5Status = removed ? tr("Pairing removed. The current stream is kept; next time choose another host or pair again.") : tr("Delete failed; check folder permissions.");
    if (removed) impl_->ps5Profile.clear();
    ps5Load();
#endif
}
void QmlPlayerBridge::ps5OpenAccountChecker() {
    // Opens Lumivo's own guide to getting the Account ID through Sony's sign-in
    // (chiaki-ng). Never a third-party lookup site: those ask for the NPSSO session cookie.
    // Fixed public URL; no account IDs, pairing credentials or login tokens leave Lumivo.
    const bool opened=QDesktopServices::openUrl(QUrl(QStringLiteral("https://github.com/ro1h/Lumivo/blob/main/docs/PSN_ACCOUNT_ID.md")));
    impl_->ps5Status=opened
        ? tr("Copy the PSN Account ID from the website into the pairing field, then enter the console’s 8-digit pairing code.")
        : tr("Could not open the browser; check the default browser setting.");
    emit ps5Changed();
}
QVariantMap QmlPlayerBridge::ps5LoginPrompt() const {
    const auto& prompt=impl_->ps5Prompt;
    if(!prompt.requestId)return {};
    return {{"requestId",QString::number(qulonglong(prompt.requestId))},
            {"incorrect",prompt.incorrect},{"pending",prompt.pending},
            {"submitFailed",prompt.submitFailed},{"controlOnly",impl_->ps5PromptControlOnly}};
}
bool QmlPlayerBridge::ps5SendLoginPin(const QString& requestId,const QString& pin) {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    auto& i=*impl_;
    bool valid=false;
    const auto id=requestId.toULongLong(&valid);
    if(!valid||!id||id!=i.ps5Prompt.requestId||pin.size()!=4||
       !std::all_of(pin.begin(),pin.end(),[](QChar c){return c.unicode()>='0'&&c.unicode()<='9';}))return false;
    std::array<char,4> digits;
    std::transform(pin.begin(),pin.end(),digits.begin(),[](QChar c){return char(c.unicode());});
    const bool queued=i.engine.remotePlayLoginPin(id,{digits.data(),digits.size()});
    SecureZeroMemory(digits.data(),digits.size());
    if(queued){
        i.ps5Prompt.pending=true;i.ps5Prompt.submitFailed=false;
        if(i.ps5PromptControlOnly)i.ps5ControlPrompt=i.ps5Prompt;
        emit ps5LoginPromptChanged();
    }
    return queued;
#else
    (void)requestId;(void)pin;
    return false;
#endif
}
bool QmlPlayerBridge::ps5SubmitLoginPin(const QString& pin,const QString& requestId) {
    return ps5SendLoginPin(requestId, pin);
}
bool QmlPlayerBridge::ps5CancelLoginPin(const QString& requestId) {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    auto& i=*impl_;
    bool valid=false;
    const auto id=requestId.toULongLong(&valid);
    if(!valid||!id||id!=i.ps5Prompt.requestId)return false;
    bool controllerOnly=false;
    if(!i.engine.cancelRemotePlayLoginPin(id,controllerOnly))return false;
    if(controllerOnly){
        // Suspend only this capture session. The user's saved enable setting is
        // unchanged; an explicit retry or a new capture can start it again.
        i.ps5ControlPinCanceledSession=i.snapshot.sessionId;
        i.ps5ControlProfile.clear();
        i.ps5ControlPrompt={};
        if(i.ps5ControlTimer)i.ps5ControlTimer->stop();
        i.releasePad(Impl::PadPs5Control);
        tickPs5Control(true);
    }else{
        ++i.liveOpenGen;i.pendingLiveText.clear();
        i.openingSource=false;i.openingSessionId=0;
    }
    i.ps5Prompt={};i.ps5PromptControlOnly=false;
    emit ps5LoginPromptChanged();
    i.ps5Status=tr("PlayStation sign-in connection canceled.");
    emit ps5Changed();
    return true;
#else
    (void)requestId;
    return false;
#endif
}
bool QmlPlayerBridge::ps5EndStream(bool standby) {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    if(!impl_->engine.endRemotePlay(standby)){
        emit notice(tr("This action cannot be performed for the current stream; please wait for the connection state to update."),false);
        return false;
    }
    impl_->ps5Status=standby?tr("Sending Rest Mode request to console, please wait…"):tr("Disconnecting stream…");
    emit ps5Changed();
    emit notice(impl_->ps5Status,false);
    return true;
#else
    (void)standby;
    return false;
#endif
}
void QmlPlayerBridge::ps5ToggleMicMute() {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    auto& i = *impl_;
    if (!i.ps5Form.value("mic").toBool() || !i.snapshot.remotePlay) return;
    i.ps5MicMuted = !i.ps5MicMuted;
    i.engine.remotePlayMicrophoneMuted(i.ps5MicMuted);
    emit notice(i.ps5MicMuted ? tr("PS5 microphone muted") : tr("PS5 microphone enabled"), false);
    emit ps5Changed();
#endif
}
void QmlPlayerBridge::ps5Cancel() {
    const auto& s = impl_->snapshot;
    const bool pending = impl_->openingSource && impl_->ps5OpenGen == impl_->liveOpenGen;
    const bool active = s.remotePlay && (s.running || s.transport == engine::TransportState::Opening || s.transport == engine::TransportState::Stopping);
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    if (impl_->ps5OpenAfterDiscovery) {
        impl_->ps5Worker.request_stop();
        if (pending) {
            ++impl_->liveOpenGen;
            impl_->pendingLiveText.clear();
            impl_->openingSource = false;
            impl_->startupFullscreen.cancel();
            emit snapshotChanged();
        }
        return;
    }
#endif
    // Also invalidate a deferred open waiting for the Home-page animation.
    if (pending || active) { stopPlayback(); return; }
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    if (impl_->psn && (impl_->psn->busy() || impl_->psn->awaitingRedirect())) {
        impl_->psn->cancel(); return;
    }
#endif
    if (impl_->ps5Busy && impl_->ps5Worker.joinable()) { impl_->ps5Worker.request_stop(); return; }
}
void QmlPlayerBridge::ps5Calibrate() {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    const bool ok = impl_->controller.calibrate();
    impl_->ps5Status = ok ? tr("Lay the controller flat and keep it still: 120 steady samples complete the calibration; if it is not steady within 10 seconds the old calibration is kept.")
                          : tr("Connect the stream and a PC controller with a gyro first. View-only mode does not use the PC controller.");
    emit notice(ok ? tr("Gyro still calibration started. Place the controller flat on a desk for 1 second without moving.")
                   : tr("No controller with a gyroscope detected; cannot calibrate."), !ok);
    emit ps5Changed();
#endif
}
void QmlPlayerBridge::tickPs5() {
    auto& i = *impl_;
    bool changed = false;
    bool pairSaved = false;
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    if (i.ps5OpenAfterDiscovery) {
        if (i.ps5OpenGen != i.liveOpenGen) i.ps5Worker.request_stop();
        else if (i.ps5WakePending.exchange(false)) {
            i.pendingLiveText = i.ps5Status = tr("PS5 is in Rest Mode. Waking it up…");
            if (i.currentPage == QLatin1String("home") || i.currentPage.isEmpty())
                emit notice(i.ps5Status, false);
            emit snapshotChanged();
            changed = true;
        }
    }
#endif
    if (i.ps5Busy && i.ps5Done.load()) {
        if (i.ps5Worker.joinable()) i.ps5Worker.join();
        i.ps5Busy = false;
        Impl::Ps5Outcome r; { std::lock_guard lock(i.ps5Mutex); r = std::move(i.ps5Outcome); }
        i.ps5Status = lumivo::ui::i18n::text(r.message);
#ifdef LUMIVO_ENABLE_REMOTEPLAY
        if (i.ps5OpenAfterDiscovery) {
            auto open = std::move(i.ps5OpenAfterDiscovery);
            i.ps5OpenAfterDiscovery = {};
            if (i.ps5OpenGen == i.liveOpenGen) {
                i.pendingLiveText.clear();
                if (r.readyToConnect) {
                    open();
                } else {
                    i.openingSource = false;
                    i.startupFullscreen.cancel();
                    if (!i.ps5Status.isEmpty()) emit notice(i.ps5Status, true);
                }
                emit snapshotChanged();
            } else {
                i.ps5Status = tr("Connection canceled.");
            }
        }
        if (!r.savedPath.empty()) {
            i.ps5Profile = r.savedPath;
            WritePrivateProfileStringW(L"RemotePlay", L"LastProfile", i.ps5Profile.c_str(), ps5Settings().c_str());
            i.ps5FormProfile.reset();  // reload the form from the pairing just saved
            const auto status = i.ps5Status; ps5Load(); i.ps5Status = status;
            pairSaved = true;
        }
        if (!r.hosts.empty()) {
            // Also offer discovery results when adding a second console. The existing
            // selected profile still only changes address when its ID matches.
            QStringList hosts;
            for (const auto& entry : r.hosts) {
                const auto address = QString::fromStdString(entry.first);
                if (hosts.size() == 16) break;
                if (!hosts.contains(address)) hosts.push_back(address);
            }
            i.ps5Form[QStringLiteral("discoveredHosts")] = hosts;
            // A found console updates the selected pairing's address only when its
            // id matches (or the legacy profile had no id and the same host).
            const auto path = i.ps5Profile.empty() ? std::filesystem::path{} : remoteplay::profileDirectory() / i.ps5Profile;
            auto selected = path.empty() ? std::nullopt : remoteplay::loadProfile(path);
            bool matched = false;
            if (selected) for (const auto& [host, id] : r.hosts) {
                if ((!selected->consoleId.empty() && selected->consoleId == id) || (selected->consoleId.empty() && selected->host == host)) {
                    selected->host = host; if (id.size() == 12) selected->consoleId = id;
                    if (remoteplay::saveProfile(path, *selected)) { i.ps5Form["host"] = QString::fromStdString(host); matched = true; }
                    break;
                }
            }
            if (!selected && r.hosts.size() == 1) i.ps5Form["host"] = QString::fromStdString(r.hosts.front().first);
            else if (selected && !matched) i.ps5Status = tr("A host was found, but it cannot be confirmed as the paired one. The old address is kept; check it and change it by hand if needed.");
            else if (!selected && r.hosts.size() > 1) i.ps5Status = tr("Several PS5 consoles found; enter the IP of the one to pair so the wrong console is not picked.");
        }
#endif
        changed = true;
    }
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    if (i.ps5Watching && !i.ps5Busy) {
        const auto& s = i.snapshot;
        const bool pending = i.openingSource && i.ps5OpenGen == i.liveOpenGen;
        const bool active = pending || (s.remotePlay && (s.running || s.transport == engine::TransportState::Opening || s.transport == engine::TransportState::Stopping));
        QString message = pending && !s.remotePlay ? tr("Establishing PlayStation connection…")
                          : lumivo::ui::i18n::text(s.failed ? s.status : s.remoteRecovering ? s.remoteRecoveryMessage
                          : s.remotePlay && s.running ? std::wstring(L"The PS5 picture is playing; closing this panel does not stop streaming.") : active ? s.status : std::wstring(L"PS5 streaming stopped; you can reconnect."));
        if (s.remotePlay && s.running && !s.failed && !s.remoteRecovering) {
            const auto& r = s.remoteStream; const auto& p = r.requestedProfile;
            message = lumivo::ui::i18n::text(std::format(L"Active: {}p / {} fps / {} / requested {} Mbps · video received {:.1f} Mbps", p.height, p.fps,
                p.codec == remoteplay::Codec::H264 ? L"H.264" : p.codec == remoteplay::Codec::H265Hdr ? L"H.265 HDR" : L"H.265", p.bitrateKbps / 1000, r.videoMbps));
            const auto c = i.controller.capabilities();
            if (i.ps5Form.value("viewOnly").toBool()) message += tr("\nView only: PC input is off and the PS5 handles the controller.");
            else if (!c.connected) message += tr("\nNo PC controller detected.");
            else message += lumivo::ui::i18n::text(std::format(L"\nGyro {} · Touchpad {} · Triggers {} · Haptics {}{}", c.gyro && c.accel ? L"on" : L"unavailable",
                c.touch ? L"available" : L"unavailable", c.triggers ? L"connected" : L"unavailable", c.haptics ? L"endpoint open" : L"not open", c.calibrating ? L" · calibrating" : L""));
        }
        if (message != i.ps5Status) { i.ps5Status = message; changed = true; }
        if (!active && !s.remotePlay) i.ps5Watching = false;
    }
    const auto ending = i.engine.remotePlayEndStatus();
    const QVariantMap endState{{"session", QVariant::fromValue<qulonglong>(ending.sessionId)}, {"attempt", ending.attempt},
        {"canEnd", ending.canEnd}, {"connected", ending.connected}, {"ending", ending.ending}, {"finished", ending.finished}, {"error", ending.error}};
    if (endState != i.ps5LastEndStatus) {
        i.ps5LastEndStatus = endState;
        changed = true;
        const auto message = ps5EndMessage(ending);
        if (!message.isEmpty()) i.ps5Status = message;
        if (ending.finished && ending.attempt) {
            const auto key = QString::number(ending.sessionId) + QLatin1Char(':') + QString::number(ending.attempt);
            if (key != i.ps5EndNoticed) {
                i.ps5EndNoticed = key;
                if (!message.isEmpty()) emit notice(message, ending.error != 0);
            }
        }
    }
#endif
    if (changed) emit ps5Changed();
    if (pairSaved) emit ps5PairSaved();
    tickPs5Control();
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    const auto& s=i.snapshot;
    remoteplay::SessionInbox::LoginPinPrompt prompt;
    bool controlOnly=false;
    if(!s.failed&&s.transport!=engine::TransportState::Stopping){
        if(s.remotePlay)prompt=s.remoteStream.loginPin;
        else if(i.ps5ControlPrompt.requestId&&captureCardLive()&&i.prefBool("ps5CaptureControl",false)){
            prompt=i.ps5ControlPrompt;controlOnly=true;
        }
    }
    if(prompt!=i.ps5Prompt||controlOnly!=i.ps5PromptControlOnly){
        i.ps5Prompt=prompt;i.ps5PromptControlOnly=controlOnly;
        emit ps5LoginPromptChanged();
    }
#endif
}

// --- PS5 controller mode (capture card dialog) ----------------------------------------
QVariantMap QmlPlayerBridge::ps5Control() const {
    QVariantMap out = impl_->ps5ControlState;
    if (!out.contains(QStringLiteral("state"))) out[QStringLiteral("state")] = QStringLiteral("off");
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    out[QStringLiteral("available")] = true;
#else
    out[QStringLiteral("available")] = false;
#endif
    out[QStringLiteral("enabled")] = impl_->prefBool("ps5CaptureControl", false);
    out[QStringLiteral("background")] = impl_->prefBool("ps5ControlBackground", false);
    return out;
}
QVariantMap QmlPlayerBridge::ps5GyroAim() const {
    QVariantMap out;
#if defined(LUMIVO_ENABLE_REMOTEPLAY) || defined(LUMIVO_ENABLE_XBOX)
    if (!impl_->gyroToStickSynced) const_cast<Impl*>(impl_.get())->syncGyroToStick();
    const auto& c = impl_->gyroToStick.config();
    out[QStringLiteral("mode")] = c.mode;
    out[QStringLiteral("sensX")] = c.sensitivityX;
    out[QStringLiteral("sensY")] = c.sensitivityY;
    out[QStringLiteral("deadzone")] = c.gameDeadzone;
    out[QStringLiteral("curve")] = c.gameCurve;
    out[QStringLiteral("tightening")] = c.tightening;
    out[QStringLiteral("invertY")] = c.invertY;
    out[QStringLiteral("playerSpace")] = c.playerSpace;
    out[QStringLiteral("calStatus")] = impl_->l2AutoCalStatus;
#endif
    return out;
}
void QmlPlayerBridge::ps5L2AutoCalibrate() {
#if defined(LUMIVO_ENABLE_REMOTEPLAY) || defined(LUMIVO_ENABLE_XBOX)
    impl_->l2AutoCalStage = 1;
    impl_->l2AutoCalSamples = 0;
    impl_->l2AutoCalPeakNoise = 0.0;
    impl_->l2AutoCalStatus = tr("Hold L2 to aim and keep the controller steady for 1.5 s (release L2 to cancel)…");
    emit ps5GyroAimChanged();
#endif
}
void QmlPlayerBridge::ps5GyroAimSet(const QString& key, const QVariant& value) {
#if defined(LUMIVO_ENABLE_REMOTEPLAY) || defined(LUMIVO_ENABLE_XBOX)
    static const QHash<QString, QString> prefMap{
        {QStringLiteral("mode"), QStringLiteral("ps5GyroAimMode")},
        {QStringLiteral("sensX"), QStringLiteral("ps5GyroAimSensX")},
        {QStringLiteral("sensY"), QStringLiteral("ps5GyroAimSensY")},
        {QStringLiteral("deadzone"), QStringLiteral("ps5GyroAimDeadzone")},
        {QStringLiteral("curve"), QStringLiteral("ps5GyroAimCurve")},
        {QStringLiteral("tightening"), QStringLiteral("ps5GyroAimTightening")},
        {QStringLiteral("invertY"), QStringLiteral("ps5GyroAimInvertY")},
        {QStringLiteral("playerSpace"), QStringLiteral("ps5GyroAimPlayerSpace")},
    };
    const QString prefKey = prefMap.value(key);
    if (prefKey.isEmpty()) return;
    const auto previous = impl_->prefs;
    if (key == QLatin1String("mode")) {
        bool ok = false;
        const int mode = value.toInt(&ok);
        if (!ok) return;
        impl_->prefs[prefKey] = mode;
    } else if (key == QLatin1String("invertY") || key == QLatin1String("playerSpace")) {
        impl_->prefs[prefKey] = value.toBool();
    } else {
        bool ok = false;
        const double num = value.toDouble(&ok);
        if (!ok || !std::isfinite(num)) return;
        impl_->prefs[prefKey] = num;
    }
    if (!impl_->savePrefs()) {
        impl_->prefs = previous;
        emit notice(tr("Could not save settings. Check the log."), true);
        emit ps5GyroAimChanged();
        return;
    }
    impl_->syncGyroToStick();
    emit ps5GyroAimChanged();
#else
    (void)key; (void)value;
#endif
}
// liveKind is "ps5", "screen", "moonlight" or "xbox" for those sources; a file
// leaves it alone but does not set snapshot.capture.
bool QmlPlayerBridge::captureCardLive() const {
    const auto& s = impl_->snapshot;
    // Not while Stopping: after Disconnect the run keeps `running` until it has torn
    // down, and the tick would start PS5 controller mode again in that window.
    const bool playing = s.running && !s.image && !s.remotePlay &&
                         (s.transport == engine::TransportState::Playing || s.transport == engine::TransportState::Paused);
    // Tests only: any playing source stands in for the capture card (no card needed).
    if (playing && qEnvironmentVariableIsSet("LUMIVO_TEST_PS5_CONTROL_ANY_SOURCE")) return true;
    return playing && s.capture && impl_->liveKind == QLatin1String("capture");
}
void QmlPlayerBridge::ps5ControlSet(const QString& key, const QVariant& value) {
    static const QHash<QString, QString> keys{{QStringLiteral("enabled"), QStringLiteral("ps5CaptureControl")},
                                              {QStringLiteral("background"), QStringLiteral("ps5ControlBackground")}};
    if (!keys.contains(key)) return;
    const bool on = value.toBool();
#ifdef LUMIVO_ENABLE_XBOX
    if (key == "enabled" && on && impl_->engine.xboxControlStatus().requested) {
        emit notice(tr("The Xbox controller session is still disconnecting. Try again shortly."), true);
        emit ps5ControlChanged();
        return;
    }
#endif
    const auto previous = impl_->prefs;
    impl_->prefs[keys.value(key)] = on;
    if (!impl_->savePrefs()) { impl_->prefs = previous; emit notice(tr("PS5 controller control setting could not be saved"), true); emit ps5ControlChanged(); return; }
    lumivo::log::info("remoteplay-control", std::format("ui {}={}", key.toStdString(), on));
    if (key == QLatin1String("enabled")) {
        impl_->ps5ControlPinCanceledSession = 0;
        impl_->ps5ControlNoPair = false;
        if (!on) stopPs5Control();
        else if (captureCardLive()) startPs5Control(false);
        tickPs5Control(true);
    }
    emit ps5ControlChanged();
}
void QmlPlayerBridge::ps5ControlRestart() {
    impl_->ps5ControlPinCanceledSession = 0;
    if (impl_->prefBool("ps5CaptureControl", false) && captureCardLive()) startPs5Control(true);
}
void QmlPlayerBridge::startPs5Control(bool restart) {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    auto& i = *impl_;
    if (restart) i.ps5ControlPinCanceledSession = 0;
    if (i.ps5ControlPinCanceledSession && i.ps5ControlPinCanceledSession == i.snapshot.sessionId) return;
#ifdef LUMIVO_ENABLE_XBOX
    if (i.engine.xboxControlStatus().requested) return;
#endif
    source::RemotePlayConnectDesc desc;
    std::wstring profile;
    // Tests only: a dummy pairing to this host (an unroutable test address); the
    // saved pairings are not read, so no real console is ever contacted.
    const QString testHost = qEnvironmentVariable("LUMIVO_TEST_PS5_CONTROL_HOST");
    if (!testHost.isEmpty()) {
        desc.request.host = testHost.toStdString();
        profile = L"test:" + testHost.toStdWString();
    } else {
        if (i.ps5Profile.empty()) ps5Load();
        auto saved = i.ps5Profile.empty() ? std::nullopt : remoteplay::loadProfile(remoteplay::profileDirectory() / i.ps5Profile);
        if (!saved) {
            i.engine.stopRemoteControl();
            if (!i.ps5ControlNoPair) emit notice(tr("No PS5 is paired. Pair one in the controller panel."), true);
            i.ps5ControlNoPair = true;
            tickPs5Control(true);
            return;
        }
        desc.request = std::move(*saved);
        profile = i.ps5Profile;
    }
    const auto running = i.engine.remoteControlStatus();
    if (!restart && running.requested && (running.alive || running.starting) && profile == i.ps5ControlProfile) {
        if (!(i.padUsers & Impl::PadPs5Control)) i.acquirePad(Impl::PadPs5Control);
        if (i.ps5ControlTimer && !i.ps5ControlTimer->isActive()) i.ps5ControlTimer->start(4);
        return;
    }
    // Keepalive profile, the lightest the console accepts. Never written back to the pairing.
    remoteplay::VideoProfile keepalive;
    keepalive.width = 1280; keepalive.height = 720; keepalive.fps = 30; keepalive.bitrateKbps = 5000; keepalive.codec = remoteplay::Codec::H264;
    desc.request.video = keepalive;
    lumivo::log::info("remoteplay-control", std::format("start host={} restart={} background={}", desc.request.host, restart, i.prefBool("ps5ControlBackground", false)));
    i.ps5ControlProfile = profile;
    i.ps5ControlNoticed.clear();
    i.ps5ControlNoPair = false;
    if (i.streamInput) i.streamInput->releasePs5();
    i.engine.startRemoteControl(std::move(desc));
    // The pad is read on the UI thread every 4 ms with a precise timer, as for the PS5 stream.
    // The session still sends one state per 4 ms; motion samples queued by one poll
    // stay queued and are merged with the next poll when the edges match.
    if (!i.acquirePad(Impl::PadPs5Control)) lumivo::log::warn("remoteplay-input", "SDL gamepad initialization failed");
    if (!i.ps5ControlTimer) {
        i.ps5ControlTimer = new QTimer(this);
        i.ps5ControlTimer->setTimerType(Qt::PreciseTimer);
        connect(i.ps5ControlTimer, &QTimer::timeout, this, [this] {
            auto& j = *impl_;
            // A PS5 stream polls the pad with its own timer and takes the slot.
            if (j.snapshot.remotePlay || !j.engine.remoteControlRequested()) {
                j.ps5ControlTimer->stop(); j.releasePad(Impl::PadPs5Control); return;
            }
            const bool focused = QGuiApplication::focusWindow() != nullptr || j.prefBool("ps5ControlBackground", false);
            const auto physical = j.controller.poll(focused);
            if (j.pollGyroCalibration(physical)) emit ps5GyroAimChanged();
            j.engine.remotePlayController(physical);
            j.controller.feedback(j.engine.remotePlayFeedback(), focused);
        });
    }
    i.ps5ControlTimer->start(4);
    tickPs5Control(true);
#else
    (void)restart;
#endif
}
void QmlPlayerBridge::stopPs5Control() {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    auto& i = *impl_;
    if (!i.engine.remoteControlRequested()) return;
    lumivo::log::info("remoteplay-control", "stop");
    if (i.streamInput) i.streamInput->releasePs5();
    i.engine.stopRemoteControl();
    i.ps5ControlProfile.clear();
    tickPs5Control(true);
#endif
}
void QmlPlayerBridge::tickPs5Control(bool force) {
#ifdef LUMIVO_ENABLE_REMOTEPLAY
    auto& i = *impl_;
    if (!force && ++i.ps5ControlTicks % 15) return; // ~4 Hz from the 60 Hz poll
    // Switched on while the capture card was still opening, or the capture came
    // back by itself: start once it is live. A failed session stays requested
    // until the user restarts it, so this never loops.
    if (!force && !i.ps5ControlNoPair && i.ps5ControlPinCanceledSession != i.snapshot.sessionId && i.prefBool("ps5CaptureControl", false) && captureCardLive() && !i.engine.remoteControlRequested())
        startPs5Control(false);
    const auto st = i.engine.remoteControlStatus();
    i.ps5ControlPrompt=st.loginPin;
    QString state = QStringLiteral("off");
    if (i.ps5ControlNoPair && !st.requested) state = QStringLiteral("nopair");
    else if (st.requested) {
        state = st.pinRequired ? QStringLiteral("pin")
              : st.recovering ? QStringLiteral("recovering")
              : st.alive && st.connected ? QStringLiteral("connected")
              : !st.alive && !st.starting ? QStringLiteral("failed")
              : QStringLiteral("starting");
    }
    // Tests only: show a state no console is available to produce here.
    if (const QString forced = qEnvironmentVariable("LUMIVO_TEST_PS5_CONTROL_STATE"); !forced.isEmpty() && st.requested) state = forced;
    QVariantMap next;
    next[QStringLiteral("state")] = state;
    next[QStringLiteral("message")] = state == QLatin1String("nopair") ? tr("No PS5 is paired. Pair one in the controller panel.") : uiText(st.message);
    next[QStringLiteral("keepaliveFps")] = st.keepaliveReady ? std::round(st.keepaliveFps) : -1.0;
    const auto c = i.controller.capabilities();
    next[QStringLiteral("pad")] = (i.padUsers & Impl::PadPs5Control) && c.connected ? QString::fromStdString(c.name) : QString();
    next[QStringLiteral("gyro")] = c.gyro && c.accel;
    next[QStringLiteral("touch")] = c.touch;
    if (next == i.ps5ControlState) return;
    i.ps5ControlState = next;
    if (state != i.ps5ControlNoticed) {
        if (state == QLatin1String("connected")) emit notice(tr("PS5 controller control connected"), false);
        else if (state == QLatin1String("pin")) emit notice(tr("PS5 is asking for a sign-in PIN. Enter it in the controller panel."), false);
        else if (state == QLatin1String("failed")) {
            const QString reason = next.value(QStringLiteral("message")).toString();
            emit notice(reason.isEmpty() ? tr("PS5 controller control stopped") : reason, true);
        }
        if (state == QLatin1String("connected") || state == QLatin1String("pin") || state == QLatin1String("failed")) i.ps5ControlNoticed = state;
    }
    emit ps5ControlChanged();
#else
    (void)force;
#endif
}

// --- ps5 dialog --------------------------------------------------------------
QString QmlPlayerBridge::remotePlayHost() const { return impl_->remotePlayHost; }
void QmlPlayerBridge::setRemotePlayHost(const QString& value) {
    impl_->remotePlayHost = value;
    emit settingsChanged();
}
QString QmlPlayerBridge::remotePlayPin() const { return impl_->remotePlayPin; }
void QmlPlayerBridge::setRemotePlayPin(const QString& value) {
    // Held only until the connect command runs; it is never written to the session
    // file, and the engine keeps PSN credentials encrypted in the user data
    // directory rather than here.
    impl_->remotePlayPin = value;
    emit settingsChanged();
}



} // namespace lumivo::ui
