#include "About.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QVariantMap>

#include <csignal>
#include <execinfo.h>
#include <fcntl.h>
#include <unistd.h>

#include <mpv/client.h>
#ifdef KINAZALA_HAVE_SDL3
#include <SDL3/SDL_version.h>
#endif

extern "C" {
#include <libavutil/avutil.h>
}

namespace {

int g_logFd = -1;
// Plain globals on purpose: set once at start-up and read by the log handler until the process ends. A Q_GLOBAL_STATIC
// can already be gone by then, and these are never used from a static constructor.
QString g_logPath; // clazy:exclude=non-pod-global-static
QString g_previousPath; // clazy:exclude=non-pod-global-static
QString g_markerPath; // clazy:exclude=non-pod-global-static
bool g_badEnd = false;

void writeLog(const QByteArray &line)
{
    if (g_logFd >= 0)
        (void)!::write(g_logFd, line.constData(), static_cast<size_t>(line.size()));
    (void)!::write(STDERR_FILENO, line.constData(), static_cast<size_t>(line.size()));
}

void messageToLog(QtMsgType type, const QMessageLogContext &, const QString &msg)
{
    const char *level = type == QtDebugMsg ? "D" : type == QtInfoMsg ? "I" : type == QtWarningMsg ? "W" : "E";
    writeLog(QDateTime::currentDateTime().toString(u"hh:mm:ss.zzz ").toUtf8() + level + ' ' + msg.toUtf8() + '\n');
}

// A crash leaves no Qt message, so the signal and where it happened go in the file before the process dies.
extern "C" void onCrashSignal(int sig)
{
    static const char head[] = "\n*** crashed, signal ";
    char num[4] = {static_cast<char>('0' + sig / 10), static_cast<char>('0' + sig % 10), '\n', 0};
    if (g_logFd >= 0) {
        (void)!::write(g_logFd, head, sizeof head - 1);
        (void)!::write(g_logFd, num, 3);
        void *frames[48];
        backtrace_symbols_fd(frames, backtrace(frames, 48), g_logFd);
    }
    std::signal(sig, SIG_DFL);
    std::raise(sig);
}

QByteArray tailOf(const QString &path, int maxBytes)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return {};
    if (f.size() > maxBytes)
        f.seek(f.size() - maxBytes);
    return f.readAll();
}

QString askMpv()
{
    mpv_handle *mpv = mpv_create();
    if (!mpv)
        return {};
    QString version;
    if (mpv_initialize(mpv) >= 0) {
        if (char *s = mpv_get_property_string(mpv, "mpv-version")) {
            version = QString::fromUtf8(s);
            mpv_free(s);
        }
    }
    mpv_terminate_destroy(mpv);
    // "mpv v0.42.0" → "0.42.0"
    version.remove(QStringLiteral("mpv "));
    if (version.startsWith(u'v'))
        version.remove(0, 1);
    return version;
}

QString sqliteVersion()
{
    const QString connection = QStringLiteral("about");
    QString version;
    {
        QSqlDatabase db = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), connection);
        db.setDatabaseName(QStringLiteral(":memory:"));
        if (db.open()) {
            QSqlQuery query(QStringLiteral("select sqlite_version()"), db);
            if (query.next())
                version = query.value(0).toString();
        }
    }
    QSqlDatabase::removeDatabase(connection);
    return version;
}

QString sdlVersion()
{
#ifdef KINAZALA_HAVE_SDL3
    const int v = SDL_GetVersion();
    return QStringLiteral("%1.%2.%3").arg(SDL_VERSIONNUM_MAJOR(v)).arg(SDL_VERSIONNUM_MINOR(v)).arg(SDL_VERSIONNUM_MICRO(v));
#else
    return {};
#endif
}

QVariantMap credit(const char *name, const QString &version, const QString &license)
{
    return {{"name", QString::fromLatin1(name)}, {"version", version}, {"license", license}};
}

} // namespace

QString About::mpvVersion() const
{
    static const QString version = askMpv();
    return version;
}

QString About::ffmpegVersion() const
{
    QString version = QString::fromLatin1(av_version_info());
    // Release builds report the git tag: "n8.0" → "8.0".
    if (version.size() > 1 && version.at(0) == u'n' && version.at(1).isDigit())
        version.remove(0, 1);
    return version;
}

QString About::qtVersion() const
{
    return QString::fromLatin1(qVersion());
}

QVariantList About::credits() const
{
    // Bundled libraries carry the version the Flatpak manifest builds (tst_about holds them to it); the rest are asked
    // at run time.
    return {
        credit("mpv", mpvVersion(), "GPL-2.0-or-later"),
        credit("FFmpeg", ffmpegVersion(), QString::fromLatin1(avutil_license())),
        credit("Qt", qtVersion(), "LGPL-3.0"),
        credit("SDL", sdlVersion(), "Zlib"),
        credit("libass", "0.17.5", "ISC"),
        credit("libplacebo", "7.387.0", "LGPL-2.1-or-later"),
        credit("libdvdread", "7.1.1", "GPL-2.0-or-later"),
        credit("libdvdnav", "7.0.0", "GPL-2.0-or-later"),
        credit("libbluray", "1.5.1", "LGPL-2.1-or-later"),
        credit("libudfread", "1.2.0", "LGPL-2.1-or-later"),
        credit("uchardet", "0.0.8", "MPL-1.1"),
        credit("libXpresent", "1.0.2", "HPND"),
        credit("libdisplay-info", "0.4.0", "MIT"),
        credit("yt-dlp", "2026.10.26", "Unlicense"),
        credit("SQLite", sqliteVersion(), "Public domain"),
        credit("Inter", {}, "OFL-1.1"),
        credit("Tabler Icons", {}, "MIT"),
        credit("UI SFX", {}, "CC0-1.0"),
        credit("QR Code generator", {}, "MIT"),
    };
}

void About::installLog(const QString &dir)
{
    QDir().mkpath(dir);
    g_logPath = dir + "/kinazala.log";
    g_previousPath = dir + "/kinazala.previous.log";
    g_markerPath = dir + "/running";
    // The marker is removed on a clean exit, so finding it means the last run did not end cleanly.
    g_badEnd = QFile::exists(g_markerPath);
    (void)QFile(g_markerPath).open(QIODevice::WriteOnly);
    QFile::remove(g_previousPath);
    QFile::rename(g_logPath, g_previousPath);
    g_logFd = ::open(QFile::encodeName(g_logPath).constData(), O_WRONLY | O_APPEND | O_CREAT, 0644);
    qInstallMessageHandler(messageToLog);
    for (int sig : {SIGSEGV, SIGABRT, SIGBUS, SIGFPE, SIGILL})
        std::signal(sig, onCrashSignal);
    QObject::connect(qApp, &QCoreApplication::aboutToQuit, qApp, []() { QFile::remove(g_markerPath); });
    qInfo() << "started" << QCoreApplication::applicationVersion();
}

QString About::logPath() const
{
    return g_logPath;
}

QString About::logTail(bool previous, int maxBytes) const
{
    QString t = QString::fromUtf8(tailOf(previous ? g_previousPath : g_logPath, maxBytes));
    // The cut may start mid-line.
    if (t.size() > 0 && !t.startsWith(u'\n'))
        if (const int nl = t.indexOf(u'\n'); nl >= 0 && nl < 200 && t.size() >= maxBytes)
            t.remove(0, nl + 1);
    return t.trimmed();
}

bool About::lastRunEndedBadly() const
{
    return g_badEnd;
}
