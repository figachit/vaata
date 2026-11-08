// Keeping downloaded data whole and fresh: artwork that went missing from the
// cache is fetched again, details are refreshed now and then, and files no
// title uses are cleaned up. Part of Library (see Library.h).

#include "Library.h"

#include "LibraryText.h"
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

using LibraryText::genreNames;
using LibraryText::sortKey;
using LibraryText::yearOf;

namespace {

constexpr qint64 kDay = 24 * 3600;
constexpr qint64 kRefreshAfter = 30 * kDay; // details and artwork of a title
constexpr qint64 kRefreshOngoing = 7 * kDay; // a show still airing: new episodes, stills
constexpr int kRefreshBatch = 5; // titles per round (every 10 minutes while idle)
constexpr qint64 kKeepYoungFiles = 10 * 60; // an image may be on disk before its row points to it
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
    const QString images = m_imagesDir, frames = m_framesDir;
    // Parented to this and deleted in its finished handler (an analyzer false alarm).
    // NOLINTNEXTLINE(clang-analyzer-cplusplus.NewDeleteLeaks)
    auto *watcher = new QFutureWatcher<void>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher]() {
        watcher->deleteLater();
        measureCache();
    });
    watcher->setFuture(QtConcurrent::run([used, images, frames, t = now()]() {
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
        if (removed > 0)
            qInfo() << "Cache cleanup:" << removed << "files," << bytes / 1024 << "KiB";
    }));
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
    watcher->setFuture(QtConcurrent::run([dirs = QStringList{m_imagesDir, m_framesDir}]() {
        qint64 total = 0;
        for (const QString &dir : dirs) {
            QDirIterator it(dir, QDir::Files, QDirIterator::Subdirectories);
            while (it.hasNext())
                total += QFileInfo(it.next()).size();
        }
        return total;
    }));
}

void Library::clearCache()
{
    for (const QString &dir : {m_imagesDir, m_framesDir}) {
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
        refreshShow(v.toMap().value("id").toInt(), v.toMap().value("tmdb_id").toInt());
        --left;
    }
    if (left <= 0)
        return;
    const QVariantList movies = m_db.rows("SELECT id, tmdb_id FROM items WHERE kind='movie' AND missing=0 AND tmdb_id>0 "
                                          "AND meta_state=? AND refreshed_at < ? ORDER BY refreshed_at LIMIT ?",
                                          {MetaDone, t - kRefreshAfter, left});
    for (const QVariant &v : movies)
        refreshMovie(v.toMap().value("id").toInt(), v.toMap().value("tmdb_id").toInt());
}

void Library::refreshMovie(int id, int tmdbId)
{
    ++m_metaPending;
    m_tmdb.movie(tmdbId, [this, id](bool ok, const QJsonObject &m) {
        const QVariantMap r = m_db.row("SELECT path, locked, poster, poster_path, art_locked FROM items WHERE id=?", {id});
        if (ok && !r.isEmpty()) {
            // An .nfo next to the film wins over TMDB, as on the first lookup.
            const bool nfo
                = !r.value("locked").toBool() && NfoReader::read(NfoReader::findMovieNfo(r.value("path").toString())).valid;
            if (!nfo) {
                const QString title = m.value("title").toString();
                m_db.write(
                    "UPDATE items SET title=COALESCE(NULLIF(?,''), title), sort_title=CASE WHEN ?='' THEN sort_title ELSE ? "
                    "END, year=CASE WHEN ?>0 THEN ? ELSE year END, overview=COALESCE(NULLIF(?,''), overview), "
                    "runtime=CASE WHEN ?>0 THEN ? ELSE runtime END, rating=?, genres=COALESCE(NULLIF(?,''), genres) "
                    "WHERE id=?",
                    {title, title, sortKey(title), yearOf(m.value("release_date").toString()).toInt(),
                     yearOf(m.value("release_date").toString()).toInt(), m.value("overview").toString(),
                     m.value("runtime").toInt(), m.value("runtime").toInt(), m.value("vote_average").toDouble(),
                     genreNames(m.value("genres").toArray()).join(", "), id});
            }
            // A new poster only when TMDB's changed, and never one picked by
            // hand or a local poster.jpg.
            const QString poster = m.value("poster_path").toString();
            const QString file = r.value("poster").toString();
            if (!(r.value("art_locked").toInt() & 1) && !poster.isEmpty() && (file.isEmpty() || isCached(file))
                && poster != r.value("poster_path").toString()) {
                setImage("items", id, "poster", TmdbClient::imageUrl(poster, "w342"));
                m_db.write("UPDATE items SET poster_path=? WHERE id=?", {poster, id});
            }
            applyExtras("items", id, m, true);
            m_db.writeQuiet("UPDATE items SET refreshed_at=? WHERE id=?", {now(), id});
            scheduleChanged();
        }
        metaTaskDone();
    });
}

void Library::refreshShow(int showId, int tmdbId)
{
    ++m_metaPending;
    m_tmdb.tv(tmdbId, [this, showId, tmdbId](bool ok, const QJsonObject &t) {
        const QVariantMap r = m_db.row("SELECT dir, locked, poster, poster_path, art_locked FROM shows WHERE id=?", {showId});
        if (ok && !r.isEmpty()) {
            const bool nfo
                = !r.value("locked").toBool() && NfoReader::read(NfoReader::findShowNfo(r.value("dir").toString())).valid;
            if (!nfo) {
                const QString title = t.value("name").toString();
                m_db.write(
                    "UPDATE shows SET title=COALESCE(NULLIF(?,''), title), sort_title=CASE WHEN ?='' THEN sort_title ELSE ? "
                    "END, overview=COALESCE(NULLIF(?,''), overview), rating=?, genres=COALESCE(NULLIF(?,''), genres) "
                    "WHERE id=?",
                    {title, title, sortKey(title), t.value("overview").toString(), t.value("vote_average").toDouble(),
                     genreNames(t.value("genres").toArray()).join(", "), showId});
            }
            const QString poster = t.value("poster_path").toString();
            const QString file = r.value("poster").toString();
            if (!(r.value("art_locked").toInt() & 1) && !poster.isEmpty() && (file.isEmpty() || isCached(file))
                && poster != r.value("poster_path").toString()) {
                setImage("shows", showId, "poster", TmdbClient::imageUrl(poster, "w342"));
                m_db.write("UPDATE shows SET poster_path=? WHERE id=?", {poster, showId});
            }
            applyExtras("shows", showId, t, true);
            m_db.writeQuiet("UPDATE shows SET refreshed_at=?, ongoing=? WHERE id=?", {now(), isOngoing(t), showId});
            refreshSeasons(showId, tmdbId);
            scheduleChanged();
        }
        metaTaskDone();
    });
}

// Episode titles, descriptions and stills of the seasons on disk, and the
// season posters, as TMDB has them now (new episodes get theirs this way too).
void Library::refreshSeasons(int showId, int tmdbId)
{
    const QVariantList seasons
        = m_db.rows("SELECT DISTINCT season FROM items WHERE show_id=? AND missing=0 AND season>0", {showId});
    for (const QVariant &v : seasons) {
        const int season = v.toMap().value("season").toInt();
        ++m_metaPending;
        m_tmdb.season(tmdbId, season, [this, showId, season](bool ok, const QJsonObject &js) {
            if (ok) {
                QHash<int, QJsonObject> byNumber;
                const QJsonArray episodes = js.value("episodes").toArray();
                for (const auto &e : episodes)
                    byNumber.insert(e.toObject().value("episode_number").toInt(), e.toObject());
                const QVariantList eps = m_db.rows("SELECT id, path, episode, still, still_path FROM items "
                                                   "WHERE show_id=? AND season=? AND missing=0",
                                                   {showId, season});
                m_db.transaction();
                for (const QVariant &ev : eps) {
                    const QVariantMap e = ev.toMap();
                    const auto it = byNumber.constFind(e.value("episode").toInt());
                    if (it == byNumber.constEnd())
                        continue;
                    const QJsonObject &je = *it;
                    const int id = e.value("id").toInt();
                    if (!NfoReader::read(NfoReader::findEpisodeNfo(e.value("path").toString())).valid)
                        m_db.write(
                            "UPDATE items SET title=COALESCE(NULLIF(?,''), title), overview=COALESCE(NULLIF(?,''), overview), "
                            "air_date=?, runtime=CASE WHEN ?>0 THEN ? ELSE runtime END, rating=?, tmdb_id=?, meta_state=? "
                            "WHERE id=?",
                            {je.value("name").toString(), je.value("overview").toString(), je.value("air_date").toString(),
                             je.value("runtime").toInt(), je.value("runtime").toInt(), je.value("vote_average").toDouble(),
                             je.value("id").toInt(), MetaDone, id});
                    const QString still = je.value("still_path").toString();
                    const QString file = e.value("still").toString();
                    if (!still.isEmpty() && (file.isEmpty() || isCached(file)) && still != e.value("still_path").toString()) {
                        setImage("items", id, "still", TmdbClient::imageUrl(still, "w780"));
                        m_db.write("UPDATE items SET still_path=? WHERE id=?", {still, id});
                    }
                }
                m_db.commit();
                const QString poster = js.value("poster_path").toString();
                const QVariantMap s = m_db.row("SELECT poster_path FROM seasons WHERE show_id=? AND season=?", {showId, season});
                if (s.isEmpty())
                    m_db.write("INSERT OR IGNORE INTO seasons(show_id, season, title, overview) VALUES(?,?,?,?)",
                               {showId, season, js.value("name").toString(), js.value("overview").toString()});
                else
                    m_db.write("UPDATE seasons SET title=?, overview=? WHERE show_id=? AND season=?",
                               {js.value("name").toString(), js.value("overview").toString(), showId, season});
                if (!poster.isEmpty() && poster != s.value("poster_path").toString())
                    setSeasonPoster(showId, season, poster);
                scheduleChanged();
            }
            metaTaskDone();
        });
    }
}
