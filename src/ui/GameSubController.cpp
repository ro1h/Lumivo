// SPDX-License-Identifier: GPL-3.0-only
#include "GameSubController.h"
#include "GameSubDatabase.h"
#include "GameSubPaths.h"
#include "GameSubSubtitlePolicy.h"
#include "lumivo/ui/GameSubLayout.h"
#include "AsrAudioTap.h"
#include "AsrModels.h"
#include "AsrProtocol.h"
#include "lumivo/Log.h"

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonArray>
#include <QJsonObject>
#include <QProcess>
#include <QProcessEnvironment>
#include <QStringList>
#include <QTimer>
#include <algorithm>
#include <cstdlib>
#include <cmath>
#include <utility>

namespace lumivo::ui {
namespace {
constexpr int stopTimeoutMs = 1000;
constexpr int audioIdleMs = 750;
constexpr int idleNoticeMs = 1500;
constexpr int creditTimeoutMs = 3000;
// Match the worker's PCM segment boundary and forward gap tolerance.
constexpr qint64 discontinuityUs = 120000;
constexpr qint64 toleratedForwardGapUs = 300000;
constexpr qsizetype maxOutputBytes = 256 * 1024;
constexpr qsizetype maxStderrBytes = 2048;
constexpr qint64 maxPipeBytes = 256 * 1024;
constexpr uint32_t maxPcmBlockBytes = asr::AudioTap::blockFrames * sizeof(float);
}

struct GameSubController::Impl {
    explicit Impl(GameSubController& owner) : q(owner) {
        clock.start();
        timer.setInterval(20);
        process.setProcessChannelMode(QProcess::SeparateChannels);
#ifdef Q_OS_WIN
        process.setCreateProcessArgumentsModifier([](QProcess::CreateProcessArguments* args) {
            args->flags |= CREATE_NO_WINDOW | BELOW_NORMAL_PRIORITY_CLASS;
        });
#endif
        QObject::connect(&timer, &QTimer::timeout, &q, [this] { tick(); });
        QObject::connect(&process, &QProcess::started, &q, [this] {
            if (stopping || !enabled) quitWorker();
        });
        QObject::connect(&process, &QProcess::readyReadStandardOutput, &q, [this] { readOutput(); });
        QObject::connect(&process, &QProcess::readyReadStandardError, &q, [this] { readError(); });
        QObject::connect(&process, &QProcess::errorOccurred, &q, [this](QProcess::ProcessError e) {
            if (enabled && !stopping && !failed && e == QProcess::FailedToStart)
                fail(q.tr("Could not start radio/podcast subtitles: %1").arg(process.errorString()));
        });
        QObject::connect(&process, &QProcess::finished, &q, [this](int code, QProcess::ExitStatus) {
            const bool askedToStop = std::exchange(stopping, false);
            if (enabled && !failed && !askedToStop) {
                readError();
                readOutput(); // Keep the worker's diagnostic, if it sent one before exiting.
                if (!failed) {
                    const auto detail = QString::fromUtf8(stderrTail).simplified().right(200);
                    auto message = q.tr("Radio/podcast subtitle process exited (%1)").arg(code);
                    if (!detail.isEmpty()) message += QStringLiteral("\uFF1A") + detail;  // U+FF1A fullwidth colon (value unchanged)
                    fail(std::move(message));
                }
            }
            ready = false;
        });
    }

    ~Impl() {
        timer.stop();
        process.disconnect(&q);
        detachTap();
        if (process.state() != QProcess::NotRunning) {
            if (!stopping) quitWorker();
            if (!process.waitForFinished(200)) {
                process.kill();
                process.waitForFinished(200);
            }
        }
    }

    void setEnabled(bool value) {
        if (enabled == value) return;
        enabled = value;
        failed = false;
        if (enabled) {
            setStatus(q.tr("Loading subtitle resources…"));
            timer.start();
        } else {
            detachTap();
            resetStream();
            stopWorker();
            setStatus({});
        }
        emit q.changed();
    }

    void setPlaybackActive(bool value, quint64 session) {
        if (active == value && sessionId == session) return;
        active = value;
        sessionId = session;
        detachTap();
        resetStream();
        if (active && ready) attachTap();
        if (enabled && ready) setWaitingStatus();
    }

    void setOffsetMs(int value) {
        const int clamped = clampGameSubOffsetMs(value);
        if (offsetMs == clamped) return;
        offsetMs = clamped;
        configPending = true;
        // Keep the audio lock; only the cue for the old offset is invalid.
        setCaption({}, {}, {}, 0);
        clearMusic();
    }

    void setTraditionalChinese(bool value) {
        if (traditionalChinese == value) return;
        traditionalChinese = value;
        if (!enabled) {
            emit q.changed();
            return;
        }
        // Never mix captions or pending matches from two language libraries.
        detachTap();
        resetStream();
        stopWorker();
        setStatus(q.tr("Loading subtitle resources…"));
    }

    void setNpcMode(int value) {
        const int mode = value == 1 ? 1 : 0;
        if (npcMode == mode) return;
        npcMode = mode;
        ++npcModeRevision;
        configPending = true;
        // Reject queued captions from the previous policy without restarting audio.
        setCaption({}, {}, {}, 0);
    }

    void setSourceLabels(QString radio, QString podcast) {
        if (radioLabel == radio && podcastLabel == podcast) return;
        radioLabel = std::move(radio);
        podcastLabel = std::move(podcast);
        appearancePending = true;
    }

    GameSubPaths currentPaths() const {
        const auto player = QDir(QCoreApplication::applicationDirPath()).filesystemPath();
        const auto portableRoot = portable::rootFromVersionDirectory(player);
        return resolveGameSubPaths(player, portableRoot, traditionalChinese);
    }

    void startWorker() {
        const auto paths = currentPaths();
        const QDir root(paths.runtimeRoot);
        const auto python = root.absoluteFilePath(QStringLiteral("runtime/python.exe"));
        const auto database = QString::fromStdWString(paths.database.wstring());
        const auto resources = QString::fromStdWString(paths.resources.wstring());
        const bool multiResource = !resources.isEmpty();
        const auto config = root.absoluteFilePath(QStringLiteral("engine.json"));
        QStringList missing;
        if (QFileInfo::exists(root.filePath(QStringLiteral(".updates/transaction.json"))))
            missing << q.tr("A GameSub update has not finished recovering; please restart Lumivo");
        if (!QFileInfo(python).isFile())
            missing << q.tr("Missing subtitle runtime (GameSub/runtime/python.exe)");
        if (!multiResource && database.isEmpty())
            missing << q.tr("Missing subtitle resource manifest (GameSub/resources.json) or radio/podcast subtitle library (Radio_library_CHS.sqlite, Radio_library_CHT.sqlite, library.sqlite)");
        else if (!multiResource && !QFileInfo(config).isFile())
            missing << q.tr("Missing radio/podcast recognition config (GameSub/engine.json)");
        if (!missing.isEmpty()) {
            fail(missing.join(u'\n'));
            return;
        }
        auto environment = QProcessEnvironment::systemEnvironment();
        // Keep the recognition process from oversubscribing cores needed by playback.
        environment.insert(QStringLiteral("OPENBLAS_NUM_THREADS"), QStringLiteral("1"));
        environment.insert(QStringLiteral("OMP_NUM_THREADS"), QStringLiteral("1"));
        process.setProcessEnvironment(environment);
        process.setWorkingDirectory(root.absolutePath());
        log::info("gamesub", "caption resources=" + QFileInfo(multiResource ? resources : database).fileName().toStdString());
        stdoutLines.clear();
        stderrTail.clear();
        ready = false;
        reportsResourceStatus = false;
        firstResourceLoaded = false;
        legacyResourceIssues.clear();
        nativePcm = false;
        startupMs = -1;
        resetPending = true;
        configPending = true;
        inFlightBytes = 0;
        startedAtMs = clock.elapsed();
        QStringList arguments{QStringLiteral("-X"), QStringLiteral("utf8"), QStringLiteral("-u"),
            QStringLiteral("-m"), QStringLiteral("gamesub")};
        if (multiResource) {
            arguments << QStringLiteral("--resources") << resources << QStringLiteral("--language")
                      << (traditionalChinese ? QStringLiteral("zh-Hant") : QStringLiteral("zh-Hans"));
        } else {
            arguments << QStringLiteral("--db") << database << QStringLiteral("--config") << config;
        }
        arguments << QStringLiteral("lumivo-worker");
        process.start(python, arguments);
    }

    void quitWorker() {
        if (process.state() != QProcess::Running) return;
        const auto data = asr::frame(asr::FrameType::Quit, epoch, 0);
        process.write(data);
        process.closeWriteChannel();
    }

    void stopWorker() {
        ready = false;
        if (process.state() == QProcess::NotRunning || stopping) return;
        stopping = true;
        stopAtMs = clock.elapsed();
        quitWorker();
    }

    void fail(QString message) {
        if (failed) return;
        failed = true;
        enabled = false; // Release the supplemental caption slot; ordinary live captions can resume.
        log::warn("gamesub", message.toStdString());
        detachTap();
        resetStream();
        stopWorker();
        setStatus(std::move(message));
    }

    void attachTap() {
        if (tap) return;
        tap = std::make_shared<asr::AudioTap>();
        sink::addRecordingAudioSink(tap);
        lastPcmAtMs = clock.elapsed();
    }

    void detachTap() {
        if (!tap) return;
        sink::removeRecordingAudioSink(tap.get());
        tap.reset();
    }

    void setStatus(QString value) {
        if (status == value) return;
        status = std::move(value);
        emit q.changed();
    }

    QString resourceIssue(const QJsonObject& issue) {
        const auto id = issue.value("channel").toString();
        const auto part = issue.value("part").toString();
        const auto path = issue.value("path").toString();
        auto name = id == QLatin1String("radio") ? q.tr("Radio/Podcast") :
                    id == QLatin1String("npc") ? q.tr("Ambient NPC") :
                    id == QLatin1String("music") ? q.tr("Radio music") :
                    id == QLatin1String("police") ? q.tr("Police radio") :
                    id == QLatin1String("manifest") ? q.tr("Subtitle resource manifest (resources.json)") : id;
        if (name.isEmpty()) name = q.tr("Subtitle resources");
        if (!part.isEmpty()) {
            const auto item = part == QLatin1String("database") ? q.tr("fingerprint database") :
                              part == QLatin1String("subtitles") ? q.tr("subtitle library") :
                              part == QLatin1String("index") ? q.tr("fingerprint index") :
                              part == QLatin1String("config") ? q.tr("recognition config") :
                              part == QLatin1String("conversations") ? q.tr("dialogue folder") :
                              part == QLatin1String("references") ? q.tr("reference audio folder") :
                              part == QLatin1String("police_metadata") ? q.tr("police metadata library") : q.tr("resource file");
            return path.isEmpty() ? q.tr("%1: missing %2").arg(name, item)
                                  : q.tr("%1: missing %2 (%3)").arg(name, item, path);
        }
        return q.tr("%1: failed to load, %2").arg(name, issue.value("message").toString().simplified().left(240));
    }

    QStringList resourceIssues(const QJsonValue& value) {
        QStringList lines;
        for (const auto& issue : value.toArray())
            if (issue.isObject()) lines << resourceIssue(issue.toObject());
        return lines;
    }

    void updateResourceStatus(int loaded, int loading, const QStringList& issues) {
        QStringList lines;
        if (loading > 0) lines << q.tr("Loading subtitle resources…");
        else if (loaded > 0)
            lines << (issues.isEmpty() ? q.tr("Subtitles loaded, listening")
                                       : q.tr("Loaded subtitles are listening; the following resources are not ready"));
        lines << issues;
        setStatus(lines.join(u'\n'));
    }

    void setWaitingStatus() {
        setStatus(active ? q.tr("Waiting for Lumivo audio…") : q.tr("Play or connect a source to start matching."));
    }

    void setCaption(QString original, QString translation, QString id, qint64 untilUs, GameSubSource kind = GameSubSource::Unknown,
                    QVariantList channelText = {}, QList<qint64> channelEnds = {}) {
        keepCaptionAcrossGap = false;
        expiresUs = untilUs;
        captionChannelEnds = std::move(channelEnds);
        if (source == original && translated == translation && audioId == id && captionKind == kind && captions == channelText) return;
        source = std::move(original);
        translated = std::move(translation);
        audioId = std::move(id);
        captionKind = kind;
        captions = std::move(channelText);
        emit q.changed();
    }

    void expireCaption(qint64 nowUs) {
        if (expiresUs && nowUs >= expiresUs) {
            setCaption({}, {}, {}, 0);
            return;
        }
        bool changed = false;
        for (auto n = captionChannelEnds.size(); n > 0; --n) {
            if (captionChannelEnds[n - 1] > nowUs) continue;
            captionChannelEnds.removeAt(n - 1);
            captions.removeAt(n - 1);
            changed = true;
        }
        if (changed) emit q.changed();
    }

    void clearPolice() {
        if (policeState.isEmpty()) return;
        policeState.clear();
        emit q.changed();
    }

    void setPolice(const QJsonValue& value) {
        const auto next = value.toObject().toVariantMap();
        if (!next.isEmpty()) {
            const auto report = next.value("lastReport").toMap();
            // Status is accepted only from confirmed metadata in the current epoch.
            if (!report.value("confirmed").toBool()) return;
            const double at = report.value("updatedAt").toDouble();
            if (!std::isfinite(at) || at < 0 || at > double(sink::recordingClockUs())/1000000.0) return;
        }
        if (policeState == next) return;
        policeState = next;
        emit q.changed();
    }

    void clearMusic() {
        keepMusicAcrossGap = false;
        musicExpiresUs = 0;
        if (musicState.isEmpty()) return;
        musicState.clear();
        emit q.changed();
    }

    void setMusic(const QJsonValue& value) {
        const auto song = value.toObject();
        const auto until = song.value("valid_until_us").toInteger();
        const auto id = song.value("audio_id").toString();
        const auto title = song.value("title").toString();
        const int current = song.value("current_index").toInt(-1);
        const auto rows = song.value("cues").toArray();
        if (id.isEmpty() || title.isEmpty() || until <= sink::recordingClockUs()
                || current < -1 || rows.size() > 3) { clearMusic(); return; }
        QVariantList cues;
        bool foundCurrent = current == -1;
        for (const auto& row : rows) {
            const auto cue = row.toObject();
            const int index = cue.value("index").toInt(-1);
            const double start = cue.value("start_seconds").toDouble(-1);
            const double end = cue.value("end_seconds").toDouble(-1);
            if (index < 0 || start < 0 || end <= start) { clearMusic(); return; }
            foundCurrent |= index == current;
            cues.append(QVariantMap{{"index",index},{"startSeconds",start},{"endSeconds",end},
                {"original",cue.value("original").toString()},
                {"translation",cue.value("translation").toString()}});
        }
        if (!foundCurrent) { clearMusic(); return; }
        const QVariantMap next{{"visible",true},{"audioId",id},{"title",title},
            {"artist",song.value("artist").toString()},{"instrumental",song.value("instrumental").toBool()},
            {"currentIndex",current},{"cues",cues},{"validUntilUs",until},
            {"positionSeconds",song.value("position_seconds").toDouble()}};
        keepMusicAcrossGap = false;
        musicExpiresUs = until;
        if (musicState == next) return;
        musicState = next;
        emit q.changed();
    }

    void resetRecognition() {
        ++epoch;
        resetPending = true;
        configPending = true;
        resampler.reset();
        lastAudioEndUs = 0;
    }

    void resetStream() {
        resetRecognition();
        renderer = nullptr;
        setCaption({}, {}, {}, 0);
        clearMusic();
        clearPolice();
    }

    void keepConfirmedText() {
        keepCaptionAcrossGap = expiresUs != 0;
        keepMusicAcrossGap = musicExpiresUs != 0;
    }

    void invalidateGap(const char* reason) {
        // PCM history is no longer continuous. Fence off old recognition
        // results with a new epoch without discarding text already on screen.
        resetRecognition();
        keepConfirmedText();
        clearPolice();
        const auto now = clock.elapsed();
        if (now - lastGapLogMs >= 1000) {
            lastGapLogMs = now;
            log::info("gamesub", std::string("audio gap: ") + reason);
        }
    }

    bool writeFrame(asr::FrameType type, qint64 playoutUs, QByteArrayView payload = {}) {
        const auto data = asr::frame(type, epoch, playoutUs, payload,
            nativePcm ? asr::nativePcmMaxPayload : asr::maxPayload);
        if (!data.isEmpty() && process.write(data) == data.size()) return true;
        fail(q.tr("Could not send audio to the radio/podcast subtitle process."));
        return false;
    }

    bool sendMarker() {
        if (resetPending) {
            if (process.bytesToWrite() > maxPipeBytes - qint64(sizeof(asr::FrameHeader))) return false;
            if (!writeFrame(asr::FrameType::Reset, 0)) return false;
            resetPending = false;
        }
        if (configPending || appearancePending) {
            QJsonObject config{{QStringLiteral("protocol"), nativePcm ? asr::nativePcmProtocolVersion : asr::protocolVersion},
                {QStringLiteral("offset_ms"), offsetMs},
                {QStringLiteral("npc_mode"), npcMode == 1 ? QStringLiteral("completion") : QStringLiteral("precision")},
                {QStringLiteral("npc_mode_revision"), qint64(npcModeRevision)},
                {QStringLiteral("caption_size"), appearance.size},
                {QStringLiteral("caption_position"), static_cast<int>(appearance.position)}};
            if (nativePcm) {
                config.insert(QStringLiteral("sample_rate"), asr::inputRate);
                config.insert(QStringLiteral("channels"), int(format.channels));
                config.insert(QStringLiteral("channel_mask"), qint64(format.mask));
                config.insert(QStringLiteral("sample_format"), QStringLiteral("f32le"));
            }
            if (!radioLabel.isEmpty()) config.insert(QStringLiteral("radio_label"), radioLabel);
            if (!podcastLabel.isEmpty()) config.insert(QStringLiteral("podcast_label"), podcastLabel);
            const auto body = QJsonDocument(config).toJson(QJsonDocument::Compact);
            if (process.bytesToWrite() > maxPipeBytes - qint64(sizeof(asr::FrameHeader)) - body.size()) return false;
            if (!writeFrame(asr::FrameType::Config, 0, body)) return false;
            configPending = appearancePending = false;
        }
        return true;
    }

    void tick() {
        if (!policeState.isEmpty() && clock.elapsed() - policeClockMs >= 250) {
            policeClockMs = clock.elapsed();
            emit q.changed(); // Fact ages share the audio playout clock; silence preserves reports.
        }
        const auto now = clock.elapsed();
        if (stopping) {
            if (process.state() == QProcess::NotRunning) stopping = false;
            else {
                if (now - stopAtMs >= stopTimeoutMs) process.kill(); // Only this controller's child.
                return;
            }
        }
        if (!enabled || failed) {
            timer.stop();
            return;
        }
        if (process.state() == QProcess::NotRunning) {
            startWorker();
            return;
        }
        if (!ready || (reportsResourceStatus && !firstResourceLoaded)) {
            if (now - startedAtMs >= GameSubController::workerStartupTimeoutMs) {
                log::warn("gamesub", "caption worker ready timeout startup_ms=" + std::to_string(now - startedAtMs));
                fail(q.tr("Loading subtitle resources timed out"));
                return;
            }
        }
        if (!ready) return;
        if (inFlightBytes && now - lastCreditAtMs >= creditTimeoutMs) {
            fail(q.tr("The subtitle process could not keep up with the audio and stopped matching."));
            return;
        }
        const auto playoutNowUs = sink::recordingClockUs();
        expireCaption(playoutNowUs);
        if (musicExpiresUs && playoutNowUs >= musicExpiresUs) clearMusic();
        if (!active) {
            sendMarker();
            return;
        }
        attachTap();
        if (tap->takeDrops()) {
            // Discard the whole old ring when the consumer could not keep up;
            // the renderer resumes writing into a fresh bounded queue.
            detachTap();
            attachTap();
            invalidateGap("tap overflow");
        }
        if (!sendMarker()) return;

        asr::AudioTap::Block block;
        bool discardedOld = false;
        for (int i = 0; i < 12 && inFlightBytes + pcmBlockBytes() <= pcmCreditBytes() &&
             process.bytesToWrite() <= maxPipeBytes - pcmBlockBytes() - qint64(sizeof(asr::FrameHeader)) &&
             tap->pop(block); ++i) {
            if (sink::recordingClockUs() - block.playoutUs > asr::maxAudioAgeUs) {
                if (!discardedOld) invalidateGap("stale PCM");
                discardedOld = true;
                continue;
            }
            if ((renderer && renderer != block.renderer) ||
                ((renderer || nativePcm) && format != block.format)) resetStream();
            else if (lastAudioEndUs) {
                const auto gapUs = block.playoutUs - lastAudioEndUs;
                if (gapUs < -discontinuityUs || gapUs > toleratedForwardGapUs) {
                    invalidateGap("playout discontinuity");
                } else if (gapUs > discontinuityUs) {
                    // Forward the real timestamp in the same epoch. The worker
                    // splits the PCM window without resetting the match clock.
                    resampler.reset();
                    keepConfirmedText();
                }
            }
            format = block.format;
            if (!sendMarker()) return;
            renderer = block.renderer;
            lastAudioEndUs = block.playoutUs + qint64(block.frames) * 1000000 / asr::inputRate;
            lastPcmAtMs = now;
            if (nativePcm) {
                // AudioTap holds the source layout before output gain/mute.
                // Preserve every float and channel; query views are derived in
                // the matching process, independently of playback settings.
                samples.assign(block.pcm.begin(), block.pcm.begin() + block.frames * format.channels);
            } else if (!resampler.convert(block, samples)) {
                fail(q.tr("Audio resampling for subtitles failed."));
                return;
            }
            if (samples.empty()) continue;
            const QByteArrayView payload(reinterpret_cast<const char*>(samples.data()),
                                         qsizetype(samples.size() * sizeof(float)));
            if (payload.size() > pcmBlockBytes()) {
                fail(q.tr("The subtitle audio block exceeds the size limit."));
                return;
            }
            if (!inFlightBytes) lastCreditAtMs = now;
            inFlightBytes += uint32_t(payload.size());
            // The audio tap supplies the compensated playout time. Only the
            // user's subtitle trim is sent separately, in Config.
            if (!writeFrame(asr::FrameType::Audio, block.playoutUs, payload)) return;
        }
        if (lastAudioEndUs && now - lastPcmAtMs >= audioIdleMs) invalidateGap("PCM idle");
        if (!reportsResourceStatus || firstResourceLoaded) {
            if (now - lastPcmAtMs >= idleNoticeMs)
                setStatus(q.tr("The current source has no PCM audio to match."));
            else if (renderer && !reportsResourceStatus)
                setStatus(q.tr("Matching Lumivo audio…"));
        }
    }

    void readError() {
        stderrTail += process.readAllStandardError();
        if (stderrTail.size() > maxStderrBytes) stderrTail = stderrTail.last(maxStderrBytes);
    }

    void readOutput() {
        auto bytes = process.readAllStandardOutput();
        if (!enabled || stopping || failed || bytes.isEmpty()) return;
        stdoutLines += bytes;
        if (stdoutLines.size() > maxOutputBytes) {
            fail(q.tr("The subtitle process returned too much data."));
            return;
        }
        for (qsizetype end; (end = stdoutLines.indexOf('\n')) >= 0;) {
            const auto line = stdoutLines.first(end).trimmed();
            stdoutLines.remove(0, end + 1);
            if (line.isEmpty()) continue;
            const auto doc = QJsonDocument::fromJson(line);
            if (!doc.isObject()) {
                fail(q.tr("Could not read the data returned by the subtitle process."));
                return;
            }
            const auto event = doc.object();
            const auto type = event.value("event").toString();
            if (type == QLatin1String("error")) {
                auto issues = resourceIssues(event.value("issues"));
                if (!issues.isEmpty()) {
                    issues.prepend(q.tr("Subtitles failed to load"));
                    fail(issues.join(u'\n'));
                } else {
                    fail(q.tr("Subtitles: %1").arg(event.value("message").toString().simplified().left(240)));
                }
                return;
            }
            if (type == QLatin1String("resource_error")) {
                log::warn("gamesub", "resource=" + event.value("channel").toString().toStdString()
                          + " error=" + event.value("message").toString().simplified().left(240).toStdString());
                if (!reportsResourceStatus) {
                    const auto issue = resourceIssue(event);
                    if (!legacyResourceIssues.contains(issue)) legacyResourceIssues << issue;
                    updateResourceStatus(ready ? 1 : 0, ready ? 0 : 1, legacyResourceIssues);
                }
                continue;
            }
            if (type == QLatin1String("resource_status")) {
                if (ready && reportsResourceStatus) {
                    const auto loaded = event.value("loaded").toInt();
                    firstResourceLoaded |= loaded > 0;
                    updateResourceStatus(loaded, event.value("loading").toInt(), resourceIssues(event.value("issues")));
                }
                continue;
            }
            if (type == QLatin1String("resources_reloaded")) {
                if (ready && !reportsResourceStatus) {
                    legacyResourceIssues.clear();
                    updateResourceStatus(1, 0, {});
                }
                continue;
            }
            if (type == QLatin1String("ready") && !ready) {
                const auto protocol = event.value("protocol");
                // Already shipped workers omitted this field and use protocol 1.
                if (!protocol.isUndefined() && (!protocol.isDouble() || protocol.toDouble() != asr::protocolVersion)) {
                    fail(q.tr("Subtitle backend API is incompatible; install a version supporting audio API %1").arg(asr::protocolVersion));
                    return;
                }
                for (const auto capability : event.value("audio_protocols").toArray()) {
                    if (capability.isDouble() && capability.toDouble() == asr::nativePcmProtocolVersion)
                        nativePcm = true;
                }
                reportsResourceStatus = event.value("reports_resource_status").toBool();
                configPending = true;
                ready = true;
                startupMs = clock.elapsed() - startedAtMs;
                if (active) attachTap();
                updateResourceStatus(reportsResourceStatus ? 0 : 1, reportsResourceStatus ? 1 : 0, legacyResourceIssues);
                log::info("gamesub", "caption worker ready startup_ms=" + std::to_string(startupMs));
                continue;
            }
            if (type == QLatin1String("credit")) {
                const auto consumed = event.value("bytes").toInteger();
                if (consumed <= 0 || consumed > inFlightBytes) {
                    fail(q.tr("The subtitle process returned an invalid audio acknowledgement."));
                    return;
                }
                inFlightBytes -= uint32_t(consumed);
                lastCreditAtMs = clock.elapsed();
                continue;
            }
            if ((type != QLatin1String("caption") && type != QLatin1String("music") &&
                 type != QLatin1String("police")) || !ready || !active ||
                event.value("epoch").toInteger() != qint64(epoch)) continue;
            // All results, including queued cues for an older offset, share
            // this playback epoch. The worker echoes the offset it used.
            if (configPending || event.value("offset_ms").toInteger(gameSubOffsetLimitMs + 1) != offsetMs) continue;
            if (event.value("npc_mode").toString(QStringLiteral("precision")) !=
                    (npcMode == 1 ? QStringLiteral("completion") : QStringLiteral("precision"))) continue;
            if (event.value("npc_mode_revision").toInteger() != qint64(npcModeRevision)) continue;
            if (type == QLatin1String("police")) {
                setPolice(event.value("status"));
                continue;
            }
            if (type == QLatin1String("music")) {
                const auto music = event.value("music");
                if (!keepMusicAcrossGap || music.toObject().value("valid_until_us").toInteger() > sink::recordingClockUs())
                    setMusic(music);
                continue;
            }
            // The worker may detect a gap itself, for example when a block
            // arrives stale after writing it to the pipe.
            const auto reason = event.value("reason").toString();
            if (reason == QLatin1String("gap") || reason == QLatin1String("stale_pcm"))
                keepConfirmedText();
            const auto original = event.value("source").toString();
            const auto translation = event.value("translation").toString();
            auto untilUs = event.value("valid_until_us").toInteger();
            if (original.isEmpty() && translation.isEmpty()) {
                if (!keepCaptionAcrossGap) setCaption({}, {}, {}, 0);
            }
            else {
                const auto kind = event.value("source_kind").toString();
                QVariantList channels;
                QList<qint64> channelEnds;
                const auto nowUs = sink::recordingClockUs();
                const auto entries = event.value("channels").toArray();
                for (const auto& entry : entries) {
                    const auto channel = entry.toObject();
                    const auto endUs = channel.value("valid_until_us").toInteger();
                    if (endUs <= nowUs) continue;
                    const auto channelOriginal = channel.value("source_text").toString();
                    const auto channelTranslation = channel.value("translated_text").toString();
                    if (channelOriginal.isEmpty() && channelTranslation.isEmpty()) continue;
                    channelEnds.append(endUs);
                    channels.append(QVariantMap{{"visible",true},
                        {"original",channelOriginal},{"translation",channelTranslation},
                        {"source",channel.value("source_kind").toString()},
                        {"channel",channel.value("channel").toString()},
                        {"presentationId",channel.value("presentation_id").toString()},
                        {"speakerRole",channel.value("speaker_role").toString(channel.value("speaker").toString())},
                        {"audioId",channel.value("audio_id").toString()}});
                }
                if (!entries.isEmpty()) {
                    if (channels.isEmpty()) continue;
                    untilUs = *std::max_element(channelEnds.cbegin(), channelEnds.cend());
                }
                if (untilUs <= nowUs) continue;
                if (channels.isEmpty() && (kind == QLatin1String("police") || kind == QLatin1String("music"))) {
                    channels.append(QVariantMap{{"visible",true},{"source",kind},
                        {"original",original},{"translation",translation},
                        {"audioId",event.value("audio_id").toString()},
                        {"speakerRole",event.value("speaker_role").toString(event.value("speaker").toString())},
                        {"presentationId",event.value("presentation_id").toString()}});
                }
                setCaption(original, translation, event.value("audio_id").toString(), untilUs,
                           (kind == QLatin1String("radio") || kind == QLatin1String("music")) ? GameSubSource::Radio :
                           kind == QLatin1String("podcast") ? GameSubSource::Podcast :
                           kind == QLatin1String("police") ? GameSubSource::Police :
                           kind == QLatin1String("npc") ? GameSubSource::Npc : GameSubSource::Unknown,
                           std::move(channels), std::move(channelEnds));
            }
        }
    }

    uint32_t pcmBlockBytes() const {
        return nativePcm ? uint32_t(asr::AudioTap::blockFrames * format.channels * sizeof(float)) : maxPcmBlockBytes;
    }

    uint32_t pcmCreditBytes() const {
        // Retain the original 128 ms credit duration at the negotiated format.
        return nativePcm ? uint32_t(asr::inputRate * format.channels * sizeof(float) * 128 / 1000)
                         : asr::audioCreditBytes;
    }

    GameSubController& q;
    QProcess process;
    QTimer timer;
    QElapsedTimer clock;
    QByteArray stdoutLines, stderrTail;
    QString source, translated, audioId, status;
    QString radioLabel, podcastLabel;
    QStringList legacyResourceIssues;
    QVariantList captions;
    QList<qint64> captionChannelEnds;
    QVariantMap musicState;
    QVariantMap policeState;
    qint64 policeClockMs = 0;
    GameSubSource captionKind = GameSubSource::Unknown;
    bool enabled = false, active = false, ready = false, stopping = false, failed = false;
    bool traditionalChinese = false;
    bool resetPending = true, keepCaptionAcrossGap = false, keepMusicAcrossGap = false;
    bool configPending = true;
    bool nativePcm = false;
    bool reportsResourceStatus = false;
    bool firstResourceLoaded = false;
    bool appearancePending = false;  // Browser presentation changes do not invalidate pending matches.
    GameSubAppearance appearance;
    int offsetMs = 0;
    int npcMode = 1;
    quint64 npcModeRevision = 0;
    quint64 sessionId = 0, epoch = 1;
    qint64 expiresUs = 0, startedAtMs = 0, startupMs = -1, stopAtMs = 0, lastCreditAtMs = 0;
    qint64 musicExpiresUs = 0;
    qint64 lastAudioEndUs = 0, lastPcmAtMs = 0;
    qint64 lastGapLogMs = -1000;
    uint32_t inFlightBytes = 0;
    const void* renderer = nullptr;
    sink::AudioFormat format;
    std::shared_ptr<asr::AudioTap> tap;
    asr::Resampler resampler;
    std::vector<float> samples;
};

GameSubController::GameSubController(QObject* parent) : QObject(parent), impl_(std::make_unique<Impl>(*this)) {}
GameSubController::~GameSubController() = default;
void GameSubController::setEnabled(bool enabled) { impl_->setEnabled(enabled); }
void GameSubController::setTraditionalChinese(bool value) { impl_->setTraditionalChinese(value); }
void GameSubController::setSourceLabels(QString radio, QString podcast) {
    impl_->setSourceLabels(std::move(radio), std::move(podcast));
}
void GameSubController::setOffsetMs(int offsetMs) { impl_->setOffsetMs(offsetMs); }
void GameSubController::setNpcMode(int mode) { impl_->setNpcMode(mode); }
void GameSubController::setAppearance(GameSubAppearance appearance) {
    if (impl_->appearance == appearance) return;
    impl_->appearance = appearance;
    impl_->appearancePending = true;
}
void GameSubController::setPlaybackActive(bool active, quint64 sessionId) { impl_->setPlaybackActive(active, sessionId); }
bool GameSubController::enabled() const { return impl_->enabled; }
QString GameSubController::sourceText() const { return impl_->source; }
QString GameSubController::translatedText() const { return impl_->translated; }
GameSubSource GameSubController::captionSource() const { return impl_->captionKind; }
QString GameSubController::audioId() const { return impl_->audioId; }
QVariantList GameSubController::channelCaptions() const { return impl_->captions; }
QVariantMap GameSubController::music() const { return impl_->musicState; }
QVariantMap GameSubController::police() const {
    return {{"status",impl_->policeState},{"timeSeconds",double(sink::recordingClockUs())/1000000.0}};
}
QString GameSubController::statusText() const { return impl_->status; }
QString GameSubController::directory() const {
    return QDir::toNativeSeparators(QString::fromStdWString(impl_->currentPaths().userRoot.wstring()));
}
QString GameSubController::databaseName() const {
    const auto paths = impl_->currentPaths();
    const auto file = paths.resources.empty() ? paths.database : paths.resources;
    return file.empty() ? QString{} : QString::fromStdWString(file.filename().wstring());
}
qint64 GameSubController::workerStartupMs() const { return impl_->startupMs; }
bool GameSubController::hasFailed() const { return impl_->failed; }

}
