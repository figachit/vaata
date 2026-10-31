#include <QCommandLineParser>
#include <QDir>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QTimer>
#include <clocale>

#include "ScreenInhibitor.h"
#include "core/AppSettings.h"
#include "core/Library.h"
#include "input/CecDevice.h"
#include "input/GamepadSdl.h"
#include "input/KeyInjector.h"
#include "subs/OpenSubtitlesClient.h"

namespace {

// Test hook: --script "wait 1500; key Down; shot /tmp/a.png; quit"
void runScript(const QStringList &steps, int index, KeyInjector *keys, QQmlApplicationEngine *engine)
{
    if (index >= steps.size())
        return;
    const QString step = steps[index].trimmed();
    const QString cmd = step.section(' ', 0, 0);
    const QString arg = step.section(' ', 1);
    int delay = 250;
    if (cmd == "wait") {
        delay = arg.toInt();
    } else if (cmd == "key") {
        static const QHash<QString, int> names{
            {"Up", Qt::Key_Up}, {"Down", Qt::Key_Down}, {"Left", Qt::Key_Left}, {"Right", Qt::Key_Right},
            {"Return", Qt::Key_Return}, {"Escape", Qt::Key_Escape}, {"F1", Qt::Key_F1}, {"F2", Qt::Key_F2},
            {"F3", Qt::Key_F3}, {"Menu", Qt::Key_Menu}, {"PageUp", Qt::Key_PageUp}, {"PageDown", Qt::Key_PageDown},
            {"Space", Qt::Key_Space},
        };
        keys->tap(names.value(arg, Qt::Key_unknown));
    } else if (cmd == "activate") {
        if (auto *w = qobject_cast<QQuickWindow *>(engine->rootObjects().value(0)))
            w->requestActivate();
    } else if (cmd == "focus") {
        if (auto *w = qobject_cast<QQuickWindow *>(engine->rootObjects().value(0)))
        {
            QStringList chain;
            for (QQuickItem *i = w->activeFocusItem(); i; i = i->parentItem())
                chain << QString::fromLatin1(i->metaObject()->className());
            qInfo().noquote() << "focus:" << chain.join(" < ");
        }
    } else if (cmd == "shot") {
        if (auto *w = qobject_cast<QQuickWindow *>(engine->rootObjects().value(0)))
            w->grabWindow().save(arg);
    } else if (cmd == "quit") {
        QCoreApplication::quit();
        return;
    }
    QTimer::singleShot(delay, [=]() { runScript(steps, index + 1, keys, engine); });
}

} // namespace

int main(int argc, char *argv[])
{
    // In Gaming Mode run under Xwayland like other games: Steam's overlay and
    // input focus handling expect X11 clients there.
    if (qEnvironmentVariableIsSet("GAMESCOPE_WAYLAND_DISPLAY") && qEnvironmentVariableIsEmpty("QT_QPA_PLATFORM"))
        qputenv("QT_QPA_PLATFORM", "xcb");
    // Hardware decoding interop needs EGL on X11.
    if (qEnvironmentVariableIsEmpty("QT_XCB_GL_INTEGRATION"))
        qputenv("QT_XCB_GL_INTEGRATION", "xcb_egl");
    qputenv("QT_QUICK_CONTROLS_STYLE", "Basic");
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);

    QGuiApplication app(argc, argv);
    app.setApplicationName("Kinazal");
    app.setOrganizationName("kinazal");
    app.setApplicationVersion(QStringLiteral(KINAZAL_VERSION));
    app.setDesktopFileName("org.kinazal.Kinazal");

    // libmpv requires the C numeric locale.
    std::setlocale(LC_NUMERIC, "C");

    QCommandLineParser cli;
    cli.addHelpOption();
    cli.addVersionOption();
    QCommandLineOption windowed("windowed", "Run in a window instead of fullscreen.");
    QCommandLineOption addRoot("add-folder", "Add a library folder.", "path");
    QCommandLineOption script("script", "Run a test script (developer use).", "steps");
    cli.addOptions({windowed, addRoot, script});
    cli.process(app);

    const QString dataDir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    const QString cacheDir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);

    AppSettings settings;
    for (const QString &p : cli.values(addRoot))
        settings.addRoot(QDir(p).absolutePath(), "auto");

    Library library(&settings, dataDir, cacheDir);
    KeyInjector keys;
    GamepadSdl gamepad(&keys);
    CecDevice cec(&keys);
    ScreenInhibitor inhibitor;
    OpenSubtitlesClient opensubs(&settings);

    if (settings.cecEnabled())
        cec.start();
    QObject::connect(&settings, &AppSettings::cecEnabledChanged, &cec, [&]() {
        settings.cecEnabled() ? cec.start() : cec.stop();
    });

    QQmlApplicationEngine engine;
    QQmlContext *ctx = engine.rootContext();
    ctx->setContextProperty("settings", &settings);
    ctx->setContextProperty("library", &library);
    ctx->setContextProperty("gamepad", &gamepad);
    ctx->setContextProperty("cec", &cec);
    ctx->setContextProperty("inhibitor", &inhibitor);
    ctx->setContextProperty("opensubs", &opensubs);
    ctx->setContextProperty("startFullScreen", !cli.isSet(windowed));
    ctx->setContextProperty("appVersion", app.applicationVersion());

    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app,
                     []() { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Kinazal", "Main");

    library.rescan();

    if (cli.isSet(script))
        runScript(cli.value(script).split(';', Qt::SkipEmptyParts), 0, &keys, &engine);

    return app.exec();
}
