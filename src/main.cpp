#include <QCommandLineParser>
#include <QDir>
#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QMouseEvent>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickWindow>
#include <QScreen>
#include <QStandardPaths>
#include <QTimer>
#include <QtConcurrent>
#include <clocale>

#include "ScreenInhibitor.h"
#include "SteamArtwork.h"
#include "UiSounds.h"
#include "core/AppSettings.h"
#include "core/Library.h"
#include "input/CecDevice.h"
#include "input/GamepadSdl.h"
#include "input/KeyInjector.h"
#include "player/TrailerResolver.h"
#include "subs/OpenSubtitlesClient.h"

namespace {

// Test hook: --script "wait 1500; key Down; shot /tmp/a.png; quit"
// "hold Right 2000" holds a controller button (with auto-repeat) for 2 s.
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
    } else if (cmd == "hold") {
        static const QHash<QString, int> dirs{{"Up", Qt::Key_Up},
                                              {"Down", Qt::Key_Down},
                                              {"Left", Qt::Key_Left},
                                              {"Right", Qt::Key_Right},
                                              {"Return", Qt::Key_Return}};
        const int key = dirs.value(arg.section(' ', 0, 0), Qt::Key_unknown);
        const int ms = arg.section(' ', 1, 1).toInt();
        keys->press(key, true);
        QTimer::singleShot(ms, keys, [keys, key]() { keys->release(key); });
    } else if (cmd == "key" || cmd == "pad" || cmd == "real" || cmd == "dup" || cmd == "dupr") {
        static const QHash<QString, int> names{
            {"Up", Qt::Key_Up},         {"Down", Qt::Key_Down},     {"Left", Qt::Key_Left},     {"Right", Qt::Key_Right},
            {"Return", Qt::Key_Return}, {"Escape", Qt::Key_Escape}, {"F1", Qt::Key_F1},         {"F2", Qt::Key_F2},
            {"F3", Qt::Key_F3},         {"Menu", Qt::Key_Menu},     {"PageUp", Qt::Key_PageUp}, {"PageDown", Qt::Key_PageDown},
            {"Space", Qt::Key_Space},   {"F10", Qt::Key_F10},       {"F11", Qt::Key_F11},       {"Backspace", Qt::Key_Backspace},
        };
        // Single characters are typed as text ("real h").
        const bool isChar = arg.size() == 1;
        const int key = isChar ? int(arg.toUpper().at(0).unicode()) : names.value(arg, Qt::Key_unknown);
        const QString text = isChar ? arg : key == Qt::Key_Space ? QStringLiteral(" ") : QString();
        auto *win = qobject_cast<QQuickWindow *>(engine->rootObjects().value(0));
        auto postReal = [&]() {
            if (!win)
                return;
            // A "real" keyboard event: non-zero native scan code.
            for (auto type : {QEvent::KeyPress, QEvent::KeyRelease})
                QCoreApplication::postEvent(win, new QKeyEvent(type, key, Qt::NoModifier, 9, 0, 0, text));
        };
        // dup: controller press and keyboard press at the same moment (Steam
        // desktop layout); dupr: keyboard first.
        if (cmd == "dup" || cmd == "dupr") {
            if (cmd == "dupr")
                postReal();
            keys->press(key, false);
            if (cmd == "dup")
                postReal();
            QTimer::singleShot(30, keys, [keys, key]() { keys->release(key); });
        } else if (cmd == "key") {
            keys->tap(key);
        } else if (cmd == "pad") {
            // Same path as a controller button (sets the gamepad input mode).
            keys->press(key, false);
            keys->release(key);
        } else {
            postReal();
        }
    } else if (cmd == "click" || cmd == "rclick" || cmd == "move") {
        auto *w = qobject_cast<QQuickWindow *>(engine->rootObjects().value(0));
        if (!w) { // QML failed to load
            QTimer::singleShot(delay, engine, [=]() { runScript(steps, index + 1, keys, engine); });
            return;
        }
        const QPointF p(arg.section(' ', 0, 0).toDouble(), arg.section(' ', 1, 1).toDouble());
        const Qt::MouseButton b = cmd == "rclick" ? Qt::RightButton : Qt::LeftButton;
        if (cmd == "move") {
            QCoreApplication::postEvent(
                w, new QMouseEvent(QEvent::MouseMove, p, w->mapToGlobal(p), Qt::NoButton, Qt::NoButton, Qt::NoModifier));
        } else {
            QCoreApplication::postEvent(w, new QMouseEvent(QEvent::MouseButtonPress, p, w->mapToGlobal(p), b, b, Qt::NoModifier));
            QCoreApplication::postEvent(
                w, new QMouseEvent(QEvent::MouseButtonRelease, p, w->mapToGlobal(p), b, Qt::NoButton, Qt::NoModifier));
        }
    } else if (cmd == "activate") {
        if (auto *w = qobject_cast<QQuickWindow *>(engine->rootObjects().value(0)))
            w->requestActivate();
    } else if (cmd == "focus") {
        if (auto *w = qobject_cast<QQuickWindow *>(engine->rootObjects().value(0))) {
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
    QTimer::singleShot(delay, engine, [=]() { runScript(steps, index + 1, keys, engine); });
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
    app.setApplicationName("Kinazala");
    app.setOrganizationName("kinazala");
    app.setApplicationVersion(QStringLiteral(KINAZALA_VERSION));
    app.setDesktopFileName("org.kinazala.Kinazala");

    for (const char *f : {"Regular", "Medium", "SemiBold", "Bold"})
        QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/Inter-%1.ttf").arg(QLatin1String(f)));
    // Inter for every text, also the ones that don't name a family (badges,
    // glyph labels); otherwise those fall back to the system font.
    QGuiApplication::setFont(QFont(QStringLiteral("Inter")));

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
    UiSounds sounds(&settings);
    GamepadSdl gamepad(&keys);
    CecDevice cec(&keys);
    ScreenInhibitor inhibitor;
    OpenSubtitlesClient opensubs(&settings);
    TrailerResolver trailers;

    if (settings.cecEnabled())
        cec.start();
    QObject::connect(&settings, &AppSettings::cecEnabledChanged, &cec,
                     [&]() { settings.cecEnabled() ? cec.start() : cec.stop(); });

    QQmlApplicationEngine engine;
    QQmlContext *ctx = engine.rootContext();
    ctx->setContextProperty("settings", &settings);

    // Larger text (Settings → Appearance → Text size; Auto: on a TV, i.e. not
    // the Deck's own 1280×800 screen) is also a step heavier: Inter Medium for
    // text that doesn't ask for a weight, which reads better from across a
    // room. The sizes themselves scale in QML (Theme.textScale).
    auto applyTextWeight = [&settings]() {
        const QString size = settings.textSize();
        const QScreen *screen = QGuiApplication::primaryScreen();
        const bool deck = screen && screen->size() == QSize(1280, 800);
        const bool larger
            = size == QLatin1String("large") || size == QLatin1String("larger") || (size != QLatin1String("default") && !deck);
        QFont font(QStringLiteral("Inter"));
        font.setWeight(larger ? QFont::Medium : QFont::Normal);
        QGuiApplication::setFont(font);
    };
    applyTextWeight();
    QObject::connect(&settings, &AppSettings::textSizeChanged, &app, applyTextWeight);
    QObject::connect(&app, &QGuiApplication::primaryScreenChanged, &app, applyTextWeight);
    ctx->setContextProperty("library", &library);
    ctx->setContextProperty("gamepad", &gamepad);
    ctx->setContextProperty("cec", &cec);
    ctx->setContextProperty("keyInjector", &keys);
    ctx->setContextProperty("sounds", &sounds);
    ctx->setContextProperty("inhibitor", &inhibitor);
    ctx->setContextProperty("opensubs", &opensubs);
    ctx->setContextProperty("trailers", &trailers);
    ctx->setContextProperty("startFullScreen", !cli.isSet(windowed));
    // Gaming Mode runs under gamescope; Desktop Mode is a normal KDE session.
    ctx->setContextProperty("gamingMode", qEnvironmentVariableIsSet("GAMESCOPE_WAYLAND_DISPLAY"));
    ctx->setContextProperty("appVersion", app.applicationVersion());

    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &app, []() { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Kinazala", "Main");

    library.rescan();
    // File copies into Steam's folder: in a worker thread, not before the
    // first frame.
    (void)QtConcurrent::run(&SteamArtwork::installForShortcut);

    if (cli.isSet(script))
        runScript(cli.value(script).split(';', Qt::SkipEmptyParts), 0, &keys, &engine);

    return app.exec();
}
