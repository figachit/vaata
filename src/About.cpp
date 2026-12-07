#include "About.h"

#include <QSqlDatabase>
#include <QSqlQuery>
#include <QVariantMap>

#include <mpv/client.h>
#ifdef KINAZALA_HAVE_SDL3
#include <SDL3/SDL_version.h>
#endif

extern "C" {
#include <libavutil/avutil.h>
}

namespace {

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
