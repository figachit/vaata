// Keeping downloaded data whole and fresh: artwork that went missing from the
// cache is fetched again, details are refreshed now and then, and files no
// title uses are cleaned up. Part of Library (see Library.h).

#include "Library.h"

#include "LibraryInternal.h"
#include "NfoReader.h"
#include "TmdbClient.h"

#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QJsonArray>
#include <QSet>
#include <QtConcurrent>

using namespace LibraryInternal;

namespace {

constexpr qint64 kDay = 24 * 3600;
constexpr qint64 kRefreshAfter = 30 * kDay; // details and artwork of a title
constexpr qint64 kRefreshOngoing = 7 * kDay; // a show still airing: new episodes, stills
constexpr int kRefreshBatch = 5; // titles per round (every 10 minutes while idle)
constexpr qint64 kKeepYoungFiles = 10 * 60; // an image may be on disk before its row points to it
constexpr qint64 kPreviewDays = 2; // artwork picker thumbnails: only to open the picker again soon
constexpr qint64 kChapterThumbDays = 30; // chapter thumbnails are made again when needed

qint64 now()
{
    return QDateTime::currentSecsSinceEpoch();
}

} // namespace

bool Library::isCached(const QString &file) const
{
    return file.startsWith(m_imagesDir + QLatin1Char('/'));
}

bool Library::isOngoing(const QJsonObject &tv)
{
    const QString status = tv.value("status").toString();
    return status == QLatin1String("Returning Series") || status == QLatin1String("In Production")
        || status == QLatin1String("Planned");
}

void Library::setSeasonPoster(int showId, int season, const QString &tmdbPath)
{
    const QString url = TmdbClient::imageUrl(tmdbPath, "w342");
    if (url.isEmpty())
        return;
    ++m_metaPending;
    m_images.fetch(url, [this, showId, season, tmdbPath](const QString &local) {
        if (!local.isEmpty())
            m_db.write("UPDATE seasons SET poster=?, poster_path=? WHERE show_id=? AND season=?",
                       {local, tmdbPath, showId, season});
        metaTaskDone();
    });
}

// ---------------------------------------------------------------------------
// Repair
// ---------------------------------------------------------------------------

void Library::repairImages()
{
    struct Art {
        const char *table;
        const char *column;
        const char *pathColumn;
        const char *size; // nullptr: the backdrop size for this screen
    };
    static const Art kinds[] = {
        {"items", "poster", "poster_path", "w342"}, {"items", "fanart", "fanart_path", nullptr},
        {"items", "logo", "logo_path", "w500"},     {"items", "still", "still_path", "w780"},
        {"shows", "poster", "poster_path", "w342"}, {"shows", "fanart", "fanart_path", nullptr},
        {"shows", "logo", "logo_path", "w500"},
    };
    int repaired = 0;
    for (const Art &a : kinds) {
        const QVariantList rows
            = m_db.rows(QStringLiteral("SELECT id, %1 AS file, %2 AS path FROM %3 WHERE COALESCE(%1,'')<>''")
                            .arg(QLatin1String(a.column), QLatin1String(a.pathColumn), QLatin1String(a.table)));
        for (const QVariant &v : rows) {
            const QVariantMap r = v.toMap();
            const QString file = r.value("file").toString();
            if (!isCached(file) || QFileInfo::exists(file))
                continue;
            const int id = r.value("id").toInt();
            const QString path = r.value("path").toString();
            ++repaired;
            if (!path.isEmpty()) {
                setImage(a.table, id, a.column,
                         TmdbClient::imageUrl(path, a.size ? QString::fromLatin1(a.size) : backdropSize()));
            } else {
                // Saved before paths were kept: forget the file and let the
                // next refresh fetch it (soon: refreshed_at goes back to 0).
                m_db.write(
                    QStringLiteral("UPDATE %1 SET %2=NULL WHERE id=?").arg(QLatin1String(a.table), QLatin1String(a.column)),
                    {id});
                m_db.writeQuiet(QStringLiteral("UPDATE %1 SET refreshed_at=0 WHERE id=?").arg(QLatin1String(a.table)), {id});
                if (QLatin1String(a.table) == QLatin1String("items")) // an episode: its show refreshes it
                    m_db.writeQuiet("UPDATE shows SET refreshed_at=0 WHERE id=(SELECT show_id FROM items WHERE id=?)", {id});
            }
        }
    }
    for (const QVariant &v :
         m_db.rows("SELECT show_id, season, poster, poster_path FROM seasons WHERE COALESCE(poster,'')<>''")) {
        const QVariantMap r = v.toMap();
        const QString file = r.value("poster").toString();
        if (!isCached(file) || QFileInfo::exists(file))
            continue;
        ++repaired;
        if (!r.value("poster_path").toString().isEmpty()) {
            setSeasonPoster(r.value("show_id").toInt(), r.value("season").toInt(), r.value("poster_path").toString());
        } else {
            m_db.write("UPDATE seasons SET poster=NULL WHERE show_id=? AND season=?", {r.value("show_id"), r.value("season")});
            m_db.writeQuiet("UPDATE shows SET refreshed_at=0 WHERE id=?", {r.value("show_id")});
        }
    }
    // A video still taken from the file: take it again.
    for (const QVariant &v : m_db.rows("SELECT id, frame FROM items WHERE COALESCE(frame,'') NOT IN ('', '-')")) {
        if (!QFileInfo::exists(v.toMap().value("frame").toString())) {
            m_db.writeQuiet("UPDATE items SET frame=NULL WHERE id=?", {v.toMap().value("id")});
            ++repaired;
        }
    }
    if (repaired > 0) {
        qInfo() << "Repairing" << repaired << "missing cached images";
        scheduleChanged();
        QTimer::singleShot(3000, this, &Library::nextFrame);
    }
}

// ---------------------------------------------------------------------------
// Cleanup
// ---------------------------------------------------------------------------

void Library::cleanCache()
{
    QSet<QString> used;
    auto collect = [&](const QString &sql) {
        for (const QVariant &v : m_db.rows(sql)) {
            const QVariantMap row = v.toMap(); // const: looping a temporary map would detach it
            for (const QVariant &f : row)
                if (const QString s = f.toString(); !s.isEmpty())
                    used.insert(s);
        }
    };
    collect("SELECT poster, fanart, logo, still, frame FROM items");
    collect("SELECT poster, fanart, logo FROM shows");
    collect("SELECT poster FROM seasons");

    // The sweep (a stat per cached file) runs in a worker thread.
    const QString images = m_imagesDir, frames = m_framesDir, previews = m_previewsDir;
    // Measured again on this thread once the sweep is done (then() with a
    // context: no watcher object to own, and nothing runs if the library is
    // gone).
    (void)QtConcurrent::run([used, images, frames, previews, t = now()]() {
        int removed = 0;
        qint64 bytes = 0;
        auto sweep = [&](const QString &dir, qint64 keepFor, bool onlyUnused) {
            QDirIterator it(dir, QDir::Files);
            while (it.hasNext()) {
                const QFileInfo fi(it.next());
                if (onlyUnused && used.contains(fi.absoluteFilePath()))
                    continue;
                if (t - fi.lastModified().toSecsSinceEpoch() < keepFor)
                    continue;
                bytes += fi.size();
                removed += QFile::remove(fi.absoluteFilePath()) ? 1 : 0;
            }
        };
        sweep(images, kKeepYoungFiles, true);
        sweep(frames, kKeepYoungFiles, true);
        sweep(frames + "/chapters", kChapterThumbDays * kDay, false);
        sweep(previews, kPreviewDays * kDay, false);
        if (removed > 0)
            qInfo() << "Cache cleanup:" << removed << "files," << bytes / 1024 << "KiB";
    }).then(this, [this]() { measureCache(); });
}

void Library::measureCache()
{
    if (m_measuring)
        return;
    m_measuring = true;
    auto *watcher = new QFutureWatcher<qint64>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher]() {
        watcher->deleteLater();
        m_measuring = false;
        m_cacheBytes = watcher->result();
        emit cacheBytesChanged();
    });
    watcher->setFuture(QtConcurrent::run([dirs = QStringList{m_imagesDir, m_framesDir, m_previewsDir}]() {
        qint64 total = 0;
        for (const QString &dir : dirs)
            total += pathSize(dir);
        return total;
    }));
}

void Library::clearCache()
{
    for (const QString &dir : {m_imagesDir, m_framesDir, m_previewsDir}) {
        QDirIterator it(dir, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext())
            QFile::remove(it.next());
    }
    repairImages(); // everything the library shows comes back in the background
    scheduleChanged();
    measureCache();
}

// ---------------------------------------------------------------------------
// Refresh
// ---------------------------------------------------------------------------

void Library::refreshStale()
{
    // Only when nothing else is going on: no film playing, no scan or
    // lookups running, and TMDB reachable with a working key.
    if (m_playing || m_scanning || m_metaPending > 0 || m_tmdbKeyStatus != QLatin1String("valid") || !m_tmdb.isConfigured())
        return;
    const qint64 t = now();
    int left = kRefreshBatch;
    const QVariantList shows
        = m_db.rows("SELECT id, tmdb_id FROM shows WHERE tmdb_id>0 AND meta_state=? AND refreshed_at < "
                    "(CASE WHEN ongoing=1 THEN ? ELSE ? END) AND id IN (SELECT show_id FROM items WHERE missing=0) "
                    "ORDER BY refreshed_at LIMIT ?",
                    {MetaDone, t - kRefreshOngoing, t - kRefreshAfter, left});
    for (const QVariant &v : shows) {
        fetchShow(v.toMap().value("id").toInt(), v.toMap().value("tmdb_id").toInt(), true);
        --left;
    }
    if (left <= 0)
        return;
    const QVariantList movies = m_db.rows("SELECT id, tmdb_id FROM items WHERE kind='movie' AND missing=0 AND tmdb_id>0 "
                                          "AND meta_state=? AND refreshed_at < ? ORDER BY refreshed_at LIMIT ?",
                                          {MetaDone, t - kRefreshAfter, left});
    for (const QVariant &v : movies)
        fetchMovie(v.toMap().value("id").toInt(), v.toMap().value("tmdb_id").toInt(), true);
}
