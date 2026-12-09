#include "lumivo/ui/UpdateChecker.h"
#include <QCoreApplication>
#include <QDesktopServices>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QVersionNumber>
#include <QDebug>
#include <algorithm>
#include <optional>

namespace lumivo::ui {
namespace {
constexpr qsizetype maxBody = 128 * 1024;
// The Beta channel reads the release list, which carries every release's notes.
constexpr qsizetype maxListBody = 1024 * 1024;
// Semantic version: X.Y.Z core plus an optional pre-release tag (alpha, beta.2, rc.1).
struct SemVer {
    QVersionNumber core;
    QString pre;
    bool valid() const { return core.segmentCount() == 3; }
};
SemVer semVer(const QString& text, bool local) {
    static const QRegularExpression remote(QStringLiteral("^v?([0-9]+\\.[0-9]+\\.[0-9]+)(?:-([0-9A-Za-z]+(?:\\.[0-9A-Za-z]+)*))?$"));
    static const QRegularExpression installed(QStringLiteral("^v?([0-9]+\\.[0-9]+\\.[0-9]+)(?:\\.0)?(?:-([0-9A-Za-z.-]+))?$"));
    const auto match = (local ? installed : remote).match(text);
    if (!match.hasMatch()) return {};
    return {QVersionNumber::fromString(match.captured(1)), match.captured(2)};
}
// SemVer 2.0 precedence: 0.1.0-alpha < 0.1.0-beta < 0.1.0-beta.2 < 0.1.0.
int compareSemVer(const SemVer& a, const SemVer& b) {
    if (const int c = QVersionNumber::compare(a.core, b.core)) return c < 0 ? -1 : 1;
    if (a.pre.isEmpty() || b.pre.isEmpty()) return int(a.pre.isEmpty()) - int(b.pre.isEmpty());
    const auto x = a.pre.split(u'.'), y = b.pre.split(u'.');
    for (qsizetype i = 0; i < std::min(x.size(), y.size()); ++i) {
        bool xn = false, yn = false;
        const auto xv = x[i].toULongLong(&xn), yv = y[i].toULongLong(&yn);
        if (xn && yn) { if (xv != yv) return xv < yv ? -1 : 1; continue; }
        if (xn != yn) return xn ? -1 : 1;
        if (const int c = x[i].compare(y[i])) return c < 0 ? -1 : 1;
    }
    return x.size() == y.size() ? 0 : (x.size() < y.size() ? -1 : 1);
}
}
UpdateChecker::UpdateChecker(QString currentVersion, QObject* parent, QUrl endpoint, int timeoutMs)
    : QObject(parent), currentVersion_(std::move(currentVersion)), endpoint_(std::move(endpoint)), timeoutMs_(timeoutMs),
      portable_(currentVersion_) {
    connect(this, &UpdateChecker::releaseChanged, &portable_, [this] { portable_.selectRelease(latestVersion_); });
    connect(&portable_, &PortableUpdate::notice, this, &UpdateChecker::notice);
    deadline_.setSingleShot(true);
    connect(&deadline_, &QTimer::timeout, this, [this] {
        if (reply_) { failure_ = QStringLiteral("timeout"); reply_->abort(); }
    });
}
UpdateChecker::~UpdateChecker() {
    deadline_.stop();
    if (reply_) {
        reply_->disconnect(this);
        reply_->abort();
    }
}
void UpdateChecker::startAutomaticCheck() {
    if (currentVersion_.endsWith(QLatin1String("-RadioSub")) || currentVersion_.contains(QLatin1String("-GameSub-"))) return;
    if (automaticScheduled_ || QCoreApplication::arguments().contains(QStringLiteral("--portable-update-probe"))) return;
    automaticScheduled_ = true;
    QTimer::singleShot(2500, this, [this] {
        // A manual check made during startup already fulfils this run's check.
        if (!checking() && !manual_) check(false);
    });
}
void UpdateChecker::setDownloadRoute(lumivo::portable::DownloadRoute route) {
    route_ = route;
    portable_.setDownloadRoute(route);
}
void UpdateChecker::check(bool manual) {
    // A private player must not be replaced by an official update without GameSub.
    if (currentVersion_.endsWith(QLatin1String("-RadioSub")) || currentVersion_.contains(QLatin1String("-GameSub-"))) return;
    if (checking()) { manual_ = manual_ || manual; return; }
    manual_ = manual;
    QUrl url = endpoint_ == lumivo::portable::releaseApiUrl() ? lumivo::portable::releaseApiUrl(route_) : endpoint_;
    if (includePrereleases_ && endpoint_ == lumivo::portable::releaseApiUrl()) {
        // /releases/latest never returns a pre-release; the list does (newest first).
        auto text = url.toString();
        text.replace(QStringLiteral("/releases/latest"), QStringLiteral("/releases?per_page=10"));
        url = QUrl(text);
    }
    request(url);
    emit checkingChanged();
}
void UpdateChecker::request(const QUrl& url) {
    usingMirror_ = url != endpoint_;
    body_.clear(); failure_.clear();
    QNetworkRequest request(url);
    request.setRawHeader("Accept", "application/vnd.github+json");
    request.setRawHeader("User-Agent", "Lumivo-Update-Check");
    request.setRawHeader("X-GitHub-Api-Version", "2022-11-28");
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, usingMirror_
        ? QNetworkRequest::ManualRedirectPolicy : QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setMaximumRedirectsAllowed(3);
    request.setTransferTimeout(timeoutMs_);
    reply_ = network_.get(request);
    qInfo().noquote() << "[update-check-start]" << (manual_ ? "manual" : "automatic") << url.host();
    const qsizetype limit = includePrereleases_ ? maxListBody : maxBody;
    reply_->setReadBufferSize(limit + 1);
    connect(reply_, &QIODevice::readyRead, this, [this, limit] {
        body_ += reply_->read(limit + 1 - body_.size());
        if (body_.size() > limit) { failure_ = QStringLiteral("response-too-large"); reply_->abort(); }
    });
    connect(reply_, &QNetworkReply::finished, this, &UpdateChecker::finish);
    deadline_.start(timeoutMs_);
}
void UpdateChecker::finish() {
    deadline_.stop();
    auto* reply = reply_;
    const qsizetype limit = includePrereleases_ ? maxListBody : maxBody;
    if (reply->isOpen()) body_ += reply->read(limit + 1 - body_.size());
    if (body_.size() > limit) failure_ = QStringLiteral("response-too-large");
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (failure_.isEmpty() && (reply->error() != QNetworkReply::NoError || status != 200))
        failure_ = QStringLiteral("http-%1-network-%2").arg(status).arg(int(reply->error()));
    reply_ = nullptr;
    reply->deleteLater();
    QString result;
    if (failure_.isEmpty()) {
        QJsonParseError error;
        const auto document = QJsonDocument::fromJson(body_, &error);
        const auto local = semVer(currentVersion_, true);
        // A release qualifies when it is published, points at this repository and, on the
        // Stable channel, is neither flagged nor tagged as a pre-release.
        struct Candidate { SemVer version; QString name; QUrl url; };
        const auto candidate = [this](const QJsonObject& obj) -> std::optional<Candidate> {
            const auto tag = obj.value(QStringLiteral("tag_name")).toString();
            const auto remote = semVer(tag, false);
            const QUrl url(obj.value(QStringLiteral("html_url")).toString());
            const bool validUrl = url.scheme() == QStringLiteral("https") && url.host() == QStringLiteral("github.com")
                && url.userInfo().isEmpty() && url.port(-1) == -1 && !url.hasQuery() && !url.hasFragment()
                && url.path() == QStringLiteral("/ro1h/Lumivo/releases/tag/") + tag;
            const auto draft = obj.value(QStringLiteral("draft")), pre = obj.value(QStringLiteral("prerelease"));
            if (!draft.isBool() || draft.toBool() || !pre.isBool() || !remote.valid() || !validUrl) return std::nullopt;
            if (!includePrereleases_ && (pre.toBool() || !remote.pre.isEmpty())) return std::nullopt;
            const auto name = remote.core.toString() + (remote.pre.isEmpty() ? QString{} : u'-' + remote.pre);
            return Candidate{remote, name, url};
        };
        std::optional<Candidate> best;
        if (error.error == QJsonParseError::NoError && document.isObject()) {
            best = candidate(document.object());
        } else if (error.error == QJsonParseError::NoError && document.isArray() && includePrereleases_) {
            for (const auto& value : document.array()) {
                const auto c = value.isObject() ? candidate(value.toObject()) : std::nullopt;
                if (c && (!best || compareSemVer(c->version, best->version) > 0)) best = c;
            }
        }
        if (!local.valid() || !best) {
            failure_ = QStringLiteral("invalid-release");
        } else if (compareSemVer(best->version, local) > 0) {
            latestVersion_ = best->name; releaseUrl_ = best->url;
            emit releaseChanged();
            emit updateAvailable(latestVersion_);
            result = QStringLiteral("available");
        } else {
            latestVersion_.clear(); releaseUrl_.clear(); emit releaseChanged();
            if (manual_) emit notice(tr("You are up to date"), false);
            result = QStringLiteral("current");
        }
    }
    if (!failure_.isEmpty() && usingMirror_) {
        qInfo().noquote() << "[update-check] mirror fallback" << failure_;
        request(endpoint_);
        return;
    }
    if (!failure_.isEmpty()) {
        if (manual_) emit notice(tr("Could not check for updates. Check your connection and try again."), true);
        result = failure_;
    }
    body_.clear();
    qInfo().noquote() << "[update-check]" << result;
    emit checkingChanged();
    emit completed(result);
}
void UpdateChecker::openRelease() {
    if (!releaseUrl_.isEmpty()) QDesktopServices::openUrl(releaseUrl_);
}
}
