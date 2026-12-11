// Lumivo for macOS: the Qt Quick interface (qml/LumivoMac, built from the shared
// Lumivo components) on Qt's Metal renderer, with the src/mac upscaling engine.
#import <Foundation/Foundation.h>

#include "mac/MacVideoItem.h"

#include <QDir>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTimer>
#include <QUrl>
#include <cstdio>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQuickWindow>
#include <QSGRendererInterface>

int main(int argc, char** argv) {
    // The engine shares Qt's MTLDevice and command queue: Metal is required.
    QQuickWindow::setGraphicsApi(QSGRendererInterface::Metal);
    QGuiApplication app(argc, argv);
    QGuiApplication::setOrganizationName(QStringLiteral("Lumivo"));
    QGuiApplication::setOrganizationDomain(QStringLiteral("ro1h.github.io"));
    QGuiApplication::setApplicationName(QStringLiteral("Lumivo"));
    QGuiApplication::setApplicationVersion(QStringLiteral(LUMIVO_VERSION));
    // Keep the app responsive (no App Nap, no timer coalescing) while it renders.
    static id<NSObject> activity = [[NSProcessInfo processInfo]
        beginActivityWithOptions:NSActivityUserInitiated | NSActivityLatencyCritical reason:@"Real-time video upscaling"];
    (void)activity;

    qmlRegisterType<MacVideoItem>("LumivoMacEngine", 1, 0, "MacVideoItem");

    QQmlApplicationEngine engine;
    // Inside Lumivo.app the QML lives in Contents/Resources/qml; in a build tree, next to the binary.
    const QDir appDir(QCoreApplication::applicationDirPath());
    for (const QString& candidate : {appDir.filePath(QStringLiteral("../Resources/qml")), appDir.filePath(QStringLiteral("qml"))}) {
        if (QDir(candidate).exists(QStringLiteral("Lumivo/qmldir"))) {
            engine.addImportPath(QDir(candidate).canonicalPath());
            break;
        }
    }

    // The shared components read a few values from the Windows player bridge
    // (slider key step, icon device generation, menu logging); this supplies them.
    QQmlComponent shim(&engine);
    shim.setData(R"qml(import QtQml
QtObject {
    property var preferences: ({ sliderKeyStep: 0.05 })
    property int uiDeviceGeneration: 0
    property bool running: false
    property bool exportRunning: false
    property bool captureRecovering: false
    function logUi(tag, text) {}
})qml", QUrl());
    QObject* bridge = shim.create();
    if (!bridge) qFatal("Lumivo: %s", qPrintable(shim.errorString()));
    bridge->setParent(&engine);
    engine.rootContext()->setContextProperty(QStringLiteral("lumivo"), bridge);

    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); },
                     Qt::QueuedConnection);
    engine.loadFromModule("LumivoMac", "Main");
    if (engine.rootObjects().isEmpty()) return 1;

    // End-to-end check used by CI on Apple Silicon runners:
    //   LUMIVO_SMOKE_TEST=<seconds> LUMIVO_SMOKE_OPEN=<video> [LUMIVO_SMOKE_ENGINE=0..2]
    // opens the video in the real interface, lets it play, prints what the
    // pipeline measured and exits 0 only if upscaled frames reached the screen.
    const int smokeSeconds = qEnvironmentVariableIntValue("LUMIVO_SMOKE_TEST");
    if (smokeSeconds > 0) {
        QObject* rootObject = engine.rootObjects().first();
        auto* video = rootObject->findChild<MacVideoItem*>(QStringLiteral("mac-video"));
        if (auto* window = qobject_cast<QQuickWindow*>(rootObject); !video && window)
            video = window->contentItem()->findChild<MacVideoItem*>(QStringLiteral("mac-video"));
        if (!video) { std::fprintf(stderr, "SMOKE no video item\n"); return 2; }
        // Through QML, so the window's bindings (engine, output size) do not undo it.
        const QStringList target = qEnvironmentVariable("LUMIVO_SMOKE_TARGET").split(QLatin1Char('x'));
        QMetaObject::invokeMethod(rootObject, "applySmokeSettings",
            Q_ARG(QVariant, qEnvironmentVariableIsSet("LUMIVO_SMOKE_ENGINE") ? qEnvironmentVariableIntValue("LUMIVO_SMOKE_ENGINE") : -1),
            Q_ARG(QVariant, target.size() == 2 ? target[0].toInt() : 0),
            Q_ARG(QVariant, target.size() == 2 ? target[1].toInt() : 0),
            Q_ARG(QVariant, qEnvironmentVariableIsSet("LUMIVO_SMOKE_COMPARE")));
        const QString file = qEnvironmentVariable("LUMIVO_SMOKE_OPEN");
        if (!file.isEmpty() && !video->openFile(QUrl::fromLocalFile(file))) {
            std::fprintf(stderr, "SMOKE cannot open %s: %s\n", qPrintable(file), qPrintable(video->error()));
            return 3;
        }
        QTimer::singleShot(smokeSeconds * 1000, &app, [video] {
            QJsonObject report = QJsonObject::fromVariantMap(video->stats());
            report.insert(QStringLiteral("hardware"), QJsonObject::fromVariantMap(video->hardware()));
            report.insert(QStringLiteral("error"), video->error());
            std::printf("SMOKE %s\n", QJsonDocument(report).toJson(QJsonDocument::Compact).constData());
            std::fflush(stdout);
            const bool ok = video->stats().value(QStringLiteral("processedFps")).toDouble() > 0
                && video->stats().value(QStringLiteral("outputWidth")).toInt() > 0;
            QCoreApplication::exit(ok ? 0 : 4);
        });
    }
    return app.exec();
}
