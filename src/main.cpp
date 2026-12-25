#include "core/AppInfo.h"
#include <QCommandLineParser>
#include <QDir>
#include <QFile>
#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QScreen>
#include <QSettings>
#include <QStandardPaths>
#include <QTextStream>
#include <QTimer>
#include <QtConcurrent>
#include <clocale>

#include "About.h"
#include "ArtImageProvider.h"
#include "ScreenInhibitor.h"
#include "ScriptRunner.h"
#include "SingleInstance.h"
#include "SteamArtwork.h"
#include "UiSounds.h"
#include "core/AppSettings.h"
#include "core/Backup.h"
#include "core/DisplayInfo.h"
#include "core/IntroFinder.h"
#include "core/LegacyMigration.h"
#include "core/Library.h"
#include "core/PhoneEntry.h"
#include "core/QrCode.h"
#include "input/CecDevice.h"
#include "input/GamepadSdl.h"
#include "input/KeyInjector.h"
#include "input/TouchpadGlide.h"
#include "player/TrailerResolver.h"
#include "subs/OpenSubtitlesClient.h"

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

    const QString activationToken = qEnvironmentVariable("XDG_ACTIVATION_TOKEN"); // (Qt takes it out of the environment)
    QGuiApplication app(argc, argv);
    app.setApplicationName(QString::fromLatin1(kAppName));
    app.setOrganizationName("vaata");
    app.setApplicationVersion(QStringLiteral(VAATA_VERSION));
    app.setDesktopFileName("io.github.figachit.Vaata");

    for (const char *f : {"Regular", "Medium", "SemiBold", "Bold"})
        QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/Inter-%1.ttf").arg(QLatin1String(f)));

    // libmpv requires the C numeric locale.
    std::setlocale(LC_NUMERIC, "C");

    QCommandLineParser cli;
    cli.addHelpOption();
    cli.addVersionOption();
    QCommandLineOption windowed("windowed", "Run in a window instead of fullscreen.");
    QCommandLineOption addRoot("add-folder", "Add a library folder.", "path");
    QCommandLineOption script("script", "Run a test script (developer use).", "steps");
    QCommandLineOption gallery("gallery", "Open the component gallery (design review).");
    QCommandLineOption findIntros("find-intros",
                                  "Print the intro and credits found in the first file, compared with the "
                                  "others (developer use).");
    cli.addOptions({windowed, addRoot, script, gallery, findIntros});
    cli.process(app);
    if (cli.isSet(findIntros)) {
        const QStringList files = cli.positionalArguments();
        if (files.isEmpty())
            return 1;
        const auto text = [](const IntroFinder::Range &r) {
            return r.valid() ? QStringLiteral("%1-%2").arg(r.start, 0, 'f', 1).arg(r.end, 0, 'f', 1) : QStringLiteral("none");
        };
        const QHash<QString, IntroFinder::Found> found = IntroFinder::find(files.first(), files.mid(1));
        QTextStream out(stdout);
        for (const QString &f : files) {
            const IntroFinder::Found r = found.value(f);
            out << f << ": intro " << text(r.intro) << ", credits " << text(r.credits) << Qt::endl;
        }
        return 0;
    }

    const QString dataDir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    // Before anything of the app that may be open is touched: its log, settings and library.
    SingleInstance instance(dataDir);
    if (!instance.claim(activationToken)) {
        qInfo("%s is already open.", kAppName);
        return 0;
    }
    About::installLog(dataDir + "/logs");
    const QString cacheDir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);

    // Once, in the Flatpak: the library, settings and pictures of the app this one was renamed from.
    if (QFile::exists(QStringLiteral("/.flatpak-info")))
        LegacyMigration::run(LegacyMigration::oldRoot(), dataDir, cacheDir, QSettings().fileName());

    Backup::applyStaged(dataDir, cacheDir, QSettings().fileName());

    AppSettings settings;
    for (const QString &p : cli.values(addRoot))
        settings.addRoot(QDir(p).absolutePath(), "auto");

    Library library(&settings, dataDir, cacheDir);
    KeyInjector keys;
    TouchpadGlide touchpadGlide;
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

    DisplayInfo displayInfo(&settings);
    PhoneEntry phoneEntry;
    QrCode qr;
    Backup backup(dataDir, cacheDir, QSettings().fileName());
    About about(&settings);

    QQmlApplicationEngine engine;
    QQmlContext *ctx = engine.rootContext();
    ctx->setContextProperty("settings", &settings);
    ctx->setContextProperty("about", &about);
    ctx->setContextProperty("displayInfo", &displayInfo);
    ctx->setContextProperty("appName", QString::fromLatin1(kAppName));
    ctx->setContextProperty("startGallery", cli.isSet(gallery));

    // Larger text (a scale of 1.1 or more) also switches the app font to Inter Medium, which reads better from across a room. Sizes scale in QML (Theme.textScale).
    auto applyTextWeight = [&settings, &displayInfo]() {
        const bool larger = DisplayInfo::textScaleFor(displayInfo.distance(), settings.textSize()) >= 1.1;
        QFont font(QStringLiteral("Inter"));
        font.setWeight(larger ? QFont::Medium : QFont::Normal);
        QGuiApplication::setFont(font);
    };
    applyTextWeight();
    QObject::connect(&settings, &AppSettings::textSizeChanged, &app, applyTextWeight);
    QObject::connect(&app, &QGuiApplication::primaryScreenChanged, &app, applyTextWeight);
    QObject::connect(&displayInfo, &DisplayInfo::changed, &app, applyTextWeight);
    ctx->setContextProperty("library", &library);
    engine.addImageProvider(QStringLiteral("art"), new ArtImageProvider(&library)); // owned by the engine
    ctx->setContextProperty("phoneEntry", &phoneEntry);
    ctx->setContextProperty("qr", &qr);
    ctx->setContextProperty("backup", &backup);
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
    // Started by Steam (Gaming Mode or a shortcut): its on-screen keyboard can be opened with a steam:// link.
    ctx->setContextProperty("launchedFromSteam", qEnvironmentVariableIsSet("SteamGameId"));
    ctx->setContextProperty("appVersion", app.applicationVersion());

    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &app, []() { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Vaata", "Main");

    // Opened a second time: this window comes to the front instead.
    QObject::connect(&instance, &SingleInstance::activated, &engine, [&engine](const QString &token) {
        auto *window = engine.rootObjects().isEmpty() ? nullptr : qobject_cast<QWindow *>(engine.rootObjects().constFirst());
        if (!window || !window->isVisible()) // still starting: it comes up by itself
            return;
        if (!token.isEmpty())
            qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8()); // where Qt looks for it on Wayland
        window->setWindowStates(window->windowStates() & ~Qt::WindowMinimized);
        window->raise();
        window->requestActivate();
    });

    library.rescan();
    // File copies into Steam's folder: in a worker thread, not before the
    // first frame.
    (void)QtConcurrent::run(&SteamArtwork::installForShortcut);

    if (cli.isSet(script))
        (new ScriptRunner(cli.value(script).split(';', Qt::SkipEmptyParts), &keys, &engine))->start(); // owned by the engine

    return app.exec();
}
