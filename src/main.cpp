#include "core/AppInfo.h"
#include <QCommandLineParser>
#include <QDir>
#include <QFile>
#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QNetworkAccessManager>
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
#include "MediaControls.h"
#include "ScreenInhibitor.h"
#include "ScriptRunner.h"
#include "SeekImageProvider.h"
#include "SingleInstance.h"
#include "SteamArtwork.h"
#include "UiSounds.h"
#include "Updates.h"
#include "core/AppSettings.h"
#include "core/Backup.h"
#include "core/DisplayInfo.h"
#include "core/IntroFinder.h"
#include "core/LegacyMigration.h"
#include "core/Library.h"
#include "core/PhoneEntry.h"
#include "core/QrCode.h"
#include "input/CecDevice.h"
#include "input/FocusFollow.h"
#include "input/GamepadSdl.h"
#include "input/InputMapping.h"
#include "input/KeyInjector.h"
#include "input/TouchpadGlide.h"
#include "player/TrailerResolver.h"
#include "subs/OpenSubtitlesClient.h"

int main(int argc, char *argv[])
{
    if (InputMapping::steamNeedsX11() && qEnvironmentVariableIsEmpty("QT_QPA_PLATFORM"))
        qputenv("QT_QPA_PLATFORM", "xcb");
    // Hardware decoding needs EGL on X11.
    if (qEnvironmentVariableIsEmpty("QT_XCB_GL_INTEGRATION"))
        qputenv("QT_XCB_GL_INTEGRATION", "xcb_egl");
    qputenv("QT_QUICK_CONTROLS_STYLE", "Basic");
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);

    const QString activationToken = qEnvironmentVariable("XDG_ACTIVATION_TOKEN"); // Qt takes it out of the environment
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
    // Before touching the log, settings and library of an app that is open.
    SingleInstance instance(dataDir);
    if (!instance.claim(activationToken)) {
        qInfo("%s is already open.", kAppName);
        return 0;
    }
    About::installLog(dataDir + "/logs");
    const QString cacheDir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);

    if (QFile::exists(QStringLiteral("/.flatpak-info")))
        LegacyMigration::run(LegacyMigration::oldRoot(), dataDir, cacheDir, QSettings().fileName());

    Backup::applyStaged(dataDir, cacheDir, QSettings().fileName());

    AppSettings settings;
    for (const QString &p : cli.values(addRoot))
        settings.addRoot(QDir(p).absolutePath(), "auto");

    Library library(&settings, dataDir, cacheDir);
    KeyInjector keys;
    TouchpadGlide touchpadGlide;
    FocusFollow focusFollow;
    UiSounds sounds(&settings);
    GamepadSdl gamepad(&keys);
    CecDevice cec(&keys);
    ScreenInhibitor inhibitor;
    MediaControls mediaControls;
    OpenSubtitlesClient opensubs(&settings);
    TrailerResolver trailers;
    SeekFrames seekFrames;

    if (settings.cecEnabled())
        cec.start();
    QObject::connect(&settings, &AppSettings::cecEnabledChanged, &cec,
                     [&]() { settings.cecEnabled() ? cec.start() : cec.stop(); });

    DisplayInfo displayInfo(&settings);
    PhoneEntry phoneEntry;
    QrCode qr;
    Backup backup(dataDir, cacheDir, QSettings().fileName());
    About about(&settings);
    QNetworkAccessManager updatesNetwork;
    Updates updates(&settings, qEnvironmentVariable("VAATA_UPDATE_URL", QStringLiteral(VAATA_UPDATE_URL)),
                    app.applicationVersion(), &updatesNetwork);

    QQmlApplicationEngine engine;
    QQmlContext *ctx = engine.rootContext();
    ctx->setContextProperty("settings", &settings);
    ctx->setContextProperty("about", &about);
    ctx->setContextProperty("updates", &updates);
    ctx->setContextProperty("displayInfo", &displayInfo);
    ctx->setContextProperty("appName", QString::fromLatin1(kAppName));
    ctx->setContextProperty("startGallery", cli.isSet(gallery));

    // Medium reads better from across a room.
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
    engine.addImageProvider(QStringLiteral("seek"), new SeekImageProvider(&seekFrames));
    ctx->setContextProperty("phoneEntry", &phoneEntry);
    ctx->setContextProperty("qr", &qr);
    ctx->setContextProperty("backup", &backup);
    ctx->setContextProperty("gamepad", &gamepad);
    ctx->setContextProperty("cec", &cec);
    ctx->setContextProperty("keyInjector", &keys);
    ctx->setContextProperty("sounds", &sounds);
    ctx->setContextProperty("inhibitor", &inhibitor);
    ctx->setContextProperty("mediaControls", &mediaControls);
    ctx->setContextProperty("opensubs", &opensubs);
    ctx->setContextProperty("trailers", &trailers);
    ctx->setContextProperty("seekFrames", &seekFrames);
    ctx->setContextProperty("startFullScreen", !cli.isSet(windowed));
    ctx->setContextProperty("gamingMode", qEnvironmentVariableIsSet("GAMESCOPE_WAYLAND_DISPLAY"));
    ctx->setContextProperty("launchedFromSteam", qEnvironmentVariableIsSet("SteamGameId"));
    ctx->setContextProperty("appVersion", app.applicationVersion());

    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &app, []() { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Vaata", "Main");

    QObject::connect(&instance, &SingleInstance::activated, &engine, [&engine](const QString &token) {
        auto *window = engine.rootObjects().isEmpty() ? nullptr : qobject_cast<QWindow *>(engine.rootObjects().constFirst());
        if (!window || !window->isVisible())
            return;
        if (!token.isEmpty())
            qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8()); // where Qt looks for it on Wayland
        window->setWindowStates(window->windowStates() & ~Qt::WindowMinimized);
        window->raise();
        window->requestActivate();
    });

    library.rescan();
    if (settings.checkUpdates())
        QTimer::singleShot(3000, &updates, &Updates::check);
    (void)QtConcurrent::run(&SteamArtwork::installForShortcut);

    if (cli.isSet(script))
        (new ScriptRunner(cli.value(script).split(';', Qt::SkipEmptyParts), &keys, &engine))->start(); // owned by the engine

    return app.exec();
}
