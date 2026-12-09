// Interface language runtime (UiLanguage.h) against the real catalog.
// English is the source language: catalog entries are keyed by their English
// text and "en" installs no translator.
#include "lumivo/ui/UiLanguage.h"

#include <QCoreApplication>
#include <QLocale>
#include <cstdio>

namespace {
int failures = 0;
void expect(const QString& got, const QString& want, const char* what) {
    if (got == want) return;
    ++failures;
    std::printf("FAIL %s\n  got:  %s\n  want: %s\n", what, got.toUtf8().constData(), want.toUtf8().constData());
}
} // namespace

int main(int argc, char** argv) {
    QCoreApplication app(argc, argv);
    using namespace lumivo::ui;

    const struct { const char* code; const char* play; } languages[] = {
        {"es", "Reproducir"}, {"fr", "Lire"}, {"de", "Abspielen"},
        {"pt-BR", "Reproduzir"}, {"ru", "Воспроизвести"}, {"tr", "Oynat"}
    };
    for (const auto& language : languages) {
        const auto code = QString::fromLatin1(language.code);
        expect(i18n::resolve(code), code, "explicit language");
        if (!i18n::apply(code)) return 1;
        expect(QCoreApplication::translate("Player", "Play"), QString::fromUtf8(language.play), "localized playback action");
    }

    expect(i18n::resolve(QStringLiteral("ja")), QStringLiteral("ja"), "explicit choice kept");
    // Chinese is not an interface language: a stored zh-* choice resolves to English.
    expect(i18n::resolve(QStringLiteral("zh-CN")), QStringLiteral("en"), "zh-CN resolves to English");
    expect(i18n::resolve(QStringLiteral("zh-TW")), QStringLiteral("en"), "zh-TW resolves to English");

    // The source language installs no translator: text comes back as written.
    if (!i18n::apply(QStringLiteral("en"))) { std::printf("FAIL source language did not apply\n"); return 1; }
    expect(i18n::current(), QStringLiteral("en"), "source language active");
    expect(QCoreApplication::translate("Any", "Export finished"), QStringLiteral("Export finished"), "source via translator");
    expect(i18n::text(QStringLiteral("Export finished")), QStringLiteral("Export finished"), "source text()");

    if (!i18n::apply(QStringLiteral("de"))) { std::printf("FAIL catalog did not load\n"); return 1; }
    expect(i18n::current(), QStringLiteral("de"), "German language active");
    // Exact entry, through Qt's own translate() as qsTr()/tr() use it.
    expect(QCoreApplication::translate("Any", "Export finished"), QStringLiteral("Export abgeschlossen"), "exact via translator");
    expect(i18n::text(QStringLiteral("Export finished")), QStringLiteral("Export abgeschlossen"), "exact via text()");
    // Disambiguated entry ("On" as a switch state), and the plain one beside it.
    expect(QCoreApplication::translate("Any", "On", "on"), QStringLiteral("Ein"), "disambiguation");
    expect(QCoreApplication::translate("Any", "On"), QStringLiteral("An"), "plain entry next to a disambiguated one");
    // std::format message from the engine: slots carried across.
    expect(i18n::text(QStringLiteral("Host search hit an error (5); details in the log. You can enter the IP by hand.")),
           QStringLiteral("Host-Suche traf einen Fehler (5); Details im Protokoll. Sie können die IP von Hand eingeben."), "format pattern");
    // A message that ends in ": " is followed by a path or a reason, which stays as it is.
    expect(i18n::text(QStringLiteral("Image saved: D:/Videos/shot 01.png")),
           QStringLiteral("Bild gespeichert: D:/Videos/shot 01.png"), "prefix pattern");
    // A message built from pieces joined by the fullwidth semicolon (U+FF1B); Latin targets glue with "; ".
    expect(i18n::text(QStringLiteral("HDR video automatically uses HEVC Main10\uFF1BVideo export finished")),
           QStringLiteral("HDR Video automatisch verwendet HEVC Main10; Videoexport fertig"), "segments");
    // Lines are translated one by one.
    expect(i18n::text(QStringLiteral("Export finished\nVideo export finished")),
           QStringLiteral("Export abgeschlossen\nVideoexport fertig"), "line pieces");
    // A capture format label with a technical tag at the end.
    expect(i18n::text(QStringLiteral("1920 x 1080 @ 120.00 fps · NV12 · Native · low latency [format 16]")),
           QStringLiteral("1920 x 1080 @ 120.00 fps · NV12 · Nativ · niedrige Latenz [format 16]"), "tagged segment");
    // The presentation status (VideoPresenter) joins its pieces with " · "; each is its own entry.
    expect(i18n::text(QStringLiteral("NVIDIA Low Latency: Off · Display sync: auto · no tearing and no VSync wait (lowest latency)")),
           QStringLiteral("NVIDIA Niedrige Latenz: Aus · Display-Synchronisierung: auto · kein Reißen und keine VSync-Wartezeit (niedrigste Latenz)"),
           "presentation status pieces");
    expect(i18n::text(QStringLiteral("NVIDIA Low Latency unavailable; using low queue depth (see the log) · Output cap: off · VSync: 1-frame display queue, waits for refresh before reading a frame · Display sync: VSync")),
           QStringLiteral("NVIDIA Niedrige Latenz nicht verfügbar; Verwendung niedriger Warteschlangentiefe (siehe Protokoll) · Ausgabeobergrenze: ausgeschaltet · VSync: 1-Frame-Display-Warteschlange, wartet auf die Aktualisierung, bevor ein Frame gelesen wird · Display Sync: VSync"),
           "presentation fallback status pieces");
    // Unknown text and paths come back unchanged.
    expect(i18n::text(QStringLiteral("D:/Videos/My Holiday Clip.mkv")), QStringLiteral("D:/Videos/My Holiday Clip.mkv"), "path untouched");

    expect(i18n::resolve(QStringLiteral("ko")), QStringLiteral("ko"), "explicit Korean choice kept");
    if (QLocale::system().language() == QLocale::Korean)
        expect(i18n::resolve(QStringLiteral("auto")), QStringLiteral("ko"), "Korean system language detected");
    if (!i18n::apply(QStringLiteral("ko"))) { std::printf("FAIL Korean catalog did not load\n"); return 1; }
    expect(i18n::current(), QStringLiteral("ko"), "Korean language active");
    // Korean expectations are written as \u escapes (values from i18n/catalog.json).
    expect(QCoreApplication::translate("Any", "Export finished"), QStringLiteral("\uB0B4\uBCF4\uB0B4\uAE30 \uC644\uB8CC"), "Korean exact translation");
    expect(QCoreApplication::translate("Any", "On", "on"), QStringLiteral("\uCF1C\uAE30"), "Korean on disambiguation");
    expect(QCoreApplication::translate("Any", "Close"), QStringLiteral("\uB2EB\uAE30"), "Korean close");
    expect(i18n::text(QStringLiteral("Host search hit an error (5); details in the log. You can enter the IP by hand.")),
           QStringLiteral("\uD638\uC2A4\uD2B8 \uAC80\uC0C9 \uC911 \uC624\uB958\uAC00 \uBC1C\uC0DD\uD588\uC2B5\uB2C8\uB2E4(5). \uC790\uC138\uD55C \uB0B4\uC6A9\uC740 \uB85C\uADF8\uB97C \uD655\uC778\uD558\uC138\uC694. IP\uB97C \uC9C1\uC811 \uC785\uB825\uD560 \uC218 \uC788\uC2B5\uB2C8\uB2E4."), "Korean format pattern");
    expect(i18n::text(QStringLiteral("HDR video automatically uses HEVC Main10\uFF1BVideo export finished")),
           QStringLiteral("HDR \uB3D9\uC601\uC0C1\uC740 \uC790\uB3D9\uC73C\uB85C HEVC Main10\uC73C\uB85C \uC778\uCF54\uB529\uB429\uB2C8\uB2E4; \uB3D9\uC601\uC0C1 \uB0B4\uBCF4\uB0B4\uAE30 \uC644\uB8CC"), "Korean status pieces");
    expect(i18n::text(QStringLiteral("D:/Videos/My Holiday Clip.mkv")), QStringLiteral("D:/Videos/My Holiday Clip.mkv"), "Korean leaves unknown paths untouched");
    i18n::apply(QStringLiteral("en"));
    expect(QCoreApplication::translate("Any", "Export finished"), QStringLiteral("Export finished"), "switching back from Korean");
    expect(i18n::text(QStringLiteral("Export finished")), QStringLiteral("Export finished"), "text() after switching back");

    // A stored Chinese choice applies as English, the source language.
    if (!i18n::apply(i18n::resolve(QStringLiteral("zh-CN")))) { std::printf("FAIL zh-CN did not fall back to English\n"); return 1; }
    expect(i18n::current(), QStringLiteral("en"), "zh-CN falls back to English");
    expect(QCoreApplication::translate("Any", "Export finished"), QStringLiteral("Export finished"), "source language");
    expect(i18n::text(QStringLiteral("Export finished")), QStringLiteral("Export finished"), "source language text()");

    std::printf("ui i18n tests: %d failures\n", failures);
    return failures ? 1 : 0;
}
