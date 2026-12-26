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
constexpr qint64 kRefreshAfter = 30 * kDay;
constexpr qint64 kRefreshOngoing = 7 * kDay;
constexpr qint64 kKeepYoungFiles = 10 * 60; // an image may be on disk before its row points to it
constexpr qint64 kPreviewDays = 2;
constexpr qint64 kChapterThumbDays = 30;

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
    m_db.write("UPDATE seasons SET poster=NULL, poster_path=? WHERE show_id=? AND season=?", {tmdbPath, showId, season});
}

void Library::repairImages()
{
    struct Art {
        const char *table;
        const char *column;
        const char *pathColumn;
        const char *size;
    };
    static const Art kinds[] = {
        {"items", "poster", "poster_path", "poster"}, {"items", "fanart", "fanart_path", nullptr},
        {"items", "logo", "logo_path", "w500"},       {"items", "still", "still_path", "w780"},
        {"shows", "poster", "poster_path", "poster"}, {"shows", "fanart", "fanart_path", nullptr},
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
                m_db.writeQuiet(
                    QStringLiteral("UPDATE %1 SET %2=NULL WHERE id=?").arg(QLatin1String(a.table), QLatin1String(a.column)),
                    {id});
            } else {
                // Saved before paths were kept.
                m_db.write(
                    QStringLiteral("UPDATE %1 SET %2=NULL WHERE id=?").arg(QLatin1String(a.table), QLatin1String(a.column)),
                    {id});
                m_db.writeQuiet(QStringLiteral("UPDATE %1 SET refreshed_at=0 WHERE id=?").arg(QLatin1String(a.table)), {id});
                if (QLatin1String(a.table) == QLatin1String("items"))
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
            m_db.writeQuiet("UPDATE seasons SET poster=NULL WHERE show_id=? AND season=?",
                            {r.value("show_id"), r.value("season")});
        } else {
            m_db.write("UPDATE seasons SET poster=NULL WHERE show_id=? AND season=?", {r.value("show_id"), r.value("season")});
            m_db.writeQuiet("UPDATE shows SET refreshed_at=0 WHERE id=?", {r.value("show_id")});
        }
    }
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

void Library::cleanCache()
{
    QSet<QString> used;
    auto collect = [&](const QString &sql) {
        for (const QVariant &v : m_db.rows(sql)) {
            const QVariantMap row = v.toMap();
            for (const QVariant &f : row)
                if (const QString s = f.toString(); !s.isEmpty())
                    used.insert(s);
        }
    };
    collect("SELECT poster, fanart, logo, still, frame FROM items");
    collect("SELECT poster, fanart, logo FROM shows");
    collect("SELECT poster FROM seasons");

    const QString images = m_imagesDir, frames = m_framesDir, previews = m_previewsDir;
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
    repairImages();
    scheduleChanged();
    measureCache();
}

void Library::refreshDetails(const QString &type, int id, bool always)
{
    if (m_tmdbKeyStatus != QLatin1String("valid") || !m_tmdb.isConfigured())
        return;
    const bool movie = type == QLatin1String("movie");
    const int rowId = movie ? id : showIdOf(type, id);
    const QVariantMap r = m_db.row(movie ? "SELECT tmdb_id, refreshed_at, 0 AS ongoing FROM items WHERE id=? AND kind='movie' "
                                           "AND meta_state=?"
                                         : "SELECT tmdb_id, refreshed_at, ongoing FROM shows WHERE id=? AND meta_state=?",
                                   {rowId, MetaDone});
    const qint64 t = now();
    if (r.value("tmdb_id").toInt() <= 0
        || (!always
            && r.value("refreshed_at").toLongLong() >= t - (r.value("ongoing").toBool() ? kRefreshOngoing : kRefreshAfter)))
        return;
    // Before asking, so a title TMDB can't answer isn't asked for again.
    m_db.writeQuiet(QStringLiteral("UPDATE %1 SET refreshed_at=? WHERE id=?").arg(movie ? "items" : "shows"), {t, rowId});
    if (movie)
        fetchMovie(rowId, r.value("tmdb_id").toInt(), true);
    else
        fetchShow(rowId, r.value("tmdb_id").toInt(), true);
}
