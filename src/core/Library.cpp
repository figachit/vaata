#include "Library.h"

#include "AppSettings.h"
#include "FilenameParser.h"
#include "NfoReader.h"

#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QtConcurrent>
#include <algorithm>

namespace {

constexpr double kWatchedThreshold = 0.90;

// meta_state values
enum MetaState { MetaPending = 0, MetaDone = 1, MetaUnmatched = 2 };

QString displayTitle(const QVariantMap &r)
{
    const QString t = r.value("title").toString();
    return t.isEmpty() ? r.value("guess_title").toString() : t;
}

int displayYear(const QVariantMap &r)
{
    const int y = r.value("year").toInt();
    return y > 0 ? y : r.value("guess_year").toInt();
}

QString fileUrl(const QString &path)
{
    return path.isEmpty() ? QString() : QUrl::fromLocalFile(path).toString();
}

QString runtimeText(int minutes)
{
    if (minutes <= 0)
        return {};
    if (minutes < 60)
        return QStringLiteral("%1m").arg(minutes);
    return QStringLiteral("%1h %2m").arg(minutes / 60).arg(minutes % 60);
}

QString yearOf(const QString &date)
{
    return date.left(4);
}

QStringList genreNames(const QJsonArray &genres)
{
    QStringList out;
    for (const auto &g : genres)
        out << g.toObject().value("name").toString();
    return out;
}

// Pick the search result that best matches the parsed title/year.
QJsonObject bestMatch(const QJsonArray &results, const QString &title, int year, bool tv)
{
    const QString want = FilenameParser::normalized(title);
    QJsonObject best;
    double bestScore = -1;
    for (int i = 0; i < results.size(); ++i) {
        const QJsonObject r = results[i].toObject();
        const QString name = r.value(tv ? "name" : "title").toString();
        const QString orig = r.value(tv ? "original_name" : "original_title").toString();
        const int ry = yearOf(r.value(tv ? "first_air_date" : "release_date").toString()).toInt();
        double score = 5.0 - i * 0.5; // TMDB's own ranking matters
        if (FilenameParser::normalized(name) == want || FilenameParser::normalized(orig) == want)
            score += 10;
        if (year > 0 && ry == year)
            score += 6;
        else if (year > 0 && qAbs(ry - year) == 1)
            score += 3;
        score += qMin(r.value("popularity").toDouble(), 100.0) / 50.0;
        if (score > bestScore) {
            bestScore = score;
            best = r;
        }
    }
    return best;
}

QString sortKey(const QString &title)
{
    return FilenameParser::normalized(title);
}

} // namespace

Library::Library(AppSettings *settings, const QString &dataDir, const QString &cacheDir, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
    , m_tmdb(&m_nam)
    , m_images(&m_nam, cacheDir + "/images")
{
    QDir().mkpath(dataDir);
    m_db.open(dataDir + "/library.sqlite");

    m_changeTimer.setSingleShot(true);
    m_changeTimer.setInterval(400);
    connect(&m_changeTimer, &QTimer::timeout, this, [this]() {
        ++m_revision;
        emit revisionChanged();
    });

    m_rescanTimer.setSingleShot(true);
    m_rescanTimer.setInterval(5000);
    connect(&m_rescanTimer, &QTimer::timeout, this, &Library::rescan);
    connect(&m_fsWatcher, &QFileSystemWatcher::directoryChanged, this, [this]() { m_rescanTimer.start(); });

    connect(&m_scanWatcher, &QFutureWatcher<QList<ScanEntry>>::finished, this, [this]() {
        applyScan(m_scanWatcher.result());
        m_scanning = false;
        emit scanningChanged();
        if (m_rescanPending) {
            m_rescanPending = false;
            rescan();
        }
    });

    connect(m_settings, &AppSettings::rootsChanged, this, &Library::rescan);
    connect(m_settings, &AppSettings::tmdbKeyChanged, this, [this]() { verifyTmdbKey(true); emit statusChanged(); });
    verifyTmdbKey();
    connect(m_settings, &AppSettings::metadataLanguageChanged, this, [this]() { m_tmdb.setLanguage(m_settings->metadataLanguage()); });

    m_tmdb.setApiKey(m_settings->effectiveTmdbKey());
    m_tmdb.setLanguage(m_settings->metadataLanguage());
}

void Library::setStatus(const QString &s)
{
    if (m_status == s)
        return;
    m_status = s;
    emit statusChanged();
}

void Library::scheduleChanged()
{
    if (!m_changeTimer.isActive())
        m_changeTimer.start();
}

// ---------------------------------------------------------------------------
// Scanning
// ---------------------------------------------------------------------------

void Library::rescan()
{
    if (m_scanning) {
        m_rescanPending = true;
        return;
    }
    m_scanning = true;
    emit scanningChanged();
    setStatus(tr("Scanning library…"));
    const QList<LibraryRoot> roots = m_settings->libraryRoots();
    m_scanWatcher.setFuture(QtConcurrent::run([roots]() { return Scanner::scan(roots); }));
}

void Library::applyScan(const QList<ScanEntry> &entries)
{
    const qint64 now = QDateTime::currentSecsSinceEpoch();

    // Existing state, keyed by path.
    struct Known { int id; qint64 size; qint64 mtime; };
    QHash<QString, Known> known;
    {
        QSqlQuery q = m_db.exec("SELECT id, path, size, mtime FROM items");
        while (q.next())
            known.insert(q.value(1).toString(), {q.value(0).toInt(), q.value(2).toLongLong(), q.value(3).toLongLong()});
    }
    QHash<QString, int> showIds;
    {
        QSqlQuery q = m_db.exec("SELECT id, key FROM shows");
        while (q.next())
            showIds.insert(q.value(1).toString(), q.value(0).toInt());
    }

    m_db.transaction();
    QSet<QString> seen;
    QHash<int, qint64> showAdded;
    int added = 0;
    for (const ScanEntry &e : entries) {
        if (seen.contains(e.path))
            continue;
        seen.insert(e.path);

        int showId = 0;
        if (e.kind == ScanEntry::Episode) {
            showId = showIds.value(e.showKey);
            if (!showId) {
                QSqlQuery q = m_db.exec(
                    "INSERT INTO shows(key, dir, guess_title, guess_year, sort_title, added_at) VALUES(?,?,?,?,?,?)",
                    {e.showKey, e.showDir, e.showTitle, e.showYear, sortKey(e.showTitle), e.mtime});
                showId = q.lastInsertId().toInt();
                showIds.insert(e.showKey, showId);
            }
            showAdded[showId] = qMax(showAdded.value(showId), e.mtime);
        }

        const auto it = known.constFind(e.path);
        const QString kind = e.kind == ScanEntry::Movie ? "movie" : "episode";
        if (it == known.constEnd()) {
            m_db.exec("INSERT INTO items(path, kind, show_id, season, episode, episode_end, guess_title, guess_year, "
                      "sort_title, size, mtime, added_at) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)",
                      {e.path, kind, showId, e.season, e.episode, e.episodeEnd, e.title, e.year,
                       sortKey(e.title), e.size, e.mtime, e.mtime});
            ++added;
        } else {
            m_db.exec("UPDATE items SET missing=0, kind=?, show_id=?, season=?, episode=?, episode_end=?, size=?, mtime=?, "
                      "guess_title=CASE WHEN locked=1 THEN guess_title ELSE ? END, "
                      "guess_year=CASE WHEN locked=1 THEN guess_year ELSE ? END WHERE id=?",
                      {kind, showId, e.season, e.episode, e.episodeEnd, e.size, e.mtime, e.title, e.year, it->id});
        }
    }
    for (auto it = showAdded.cbegin(); it != showAdded.cend(); ++it)
        m_db.exec("UPDATE shows SET added_at=MAX(added_at, ?) WHERE id=?", {it.value(), it.key()});

    // Anything not seen is missing (keeps watch state for unplugged SD cards).
    int missing = 0;
    for (auto it = known.cbegin(); it != known.cend(); ++it) {
        if (!seen.contains(it.key())) {
            m_db.exec("UPDATE items SET missing=1 WHERE id=?", {it->id});
            ++missing;
        }
    }
    m_db.commit();
    Q_UNUSED(now);

    setStatus(added ? tr("Found %n new item(s)", nullptr, added) : QString());
    updateWatcher();
    scheduleChanged();
    startMetadata();
}

void Library::updateWatcher()
{
    if (!m_fsWatcher.directories().isEmpty())
        m_fsWatcher.removePaths(m_fsWatcher.directories());
    QStringList dirs;
    for (const LibraryRoot &r : m_settings->libraryRoots()) {
        if (!QFileInfo(r.path).isDir())
            continue;
        dirs << r.path;
        const auto subs = QDir(r.path).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
        for (const QString &s : subs)
            dirs << QDir(r.path).filePath(s);
    }
    if (!dirs.isEmpty())
        m_fsWatcher.addPaths(dirs.mid(0, 2000));
}

// ---------------------------------------------------------------------------
// Metadata
// ---------------------------------------------------------------------------

void Library::metaTaskDone()
{
    if (--m_metaPending <= 0) {
        m_metaPending = 0;
        setStatus(QString());
    }
    scheduleChanged();
}

void Library::startMetadata()
{
    m_tmdb.setApiKey(m_settings->effectiveTmdbKey());

    const QVariantList movies = m_db.rows("SELECT id FROM items WHERE kind='movie' AND missing=0 AND meta_state=0");
    const QVariantList shows = m_db.rows(
        "SELECT DISTINCT s.id FROM shows s JOIN items i ON i.show_id=s.id "
        "WHERE i.missing=0 AND (s.meta_state=0 OR i.meta_state=0)");
    if (movies.isEmpty() && shows.isEmpty())
        return;
    setStatus(tr("Fetching metadata…"));
    for (const QVariant &v : movies)
        processMovie(v.toMap().value("id").toInt());
    for (const QVariant &v : shows)
        processShow(v.toMap().value("id").toInt());
    // Local-only processing finishes synchronously.
    if (m_metaPending == 0)
        setStatus(QString());
}

void Library::setImage(const QString &table, int id, const QString &column, const QString &url)
{
    if (url.isEmpty())
        return;
    ++m_metaPending;
    m_images.fetch(url, [this, table, id, column](const QString &local) {
        if (!local.isEmpty())
            m_db.exec(QStringLiteral("UPDATE %1 SET %2=? WHERE id=?").arg(table, column), {local, id});
        metaTaskDone();
    });
}

void Library::processMovie(int id)
{
    const QVariantMap r = m_db.row("SELECT * FROM items WHERE id=?", {id});
    if (r.isEmpty())
        return;
    const QString path = r.value("path").toString();
    const bool isDir = QFileInfo(path).isDir();
    const bool locked = r.value("locked").toBool();
    int tmdbId = r.value("tmdb_id").toInt();

    if (!locked) {
        const NfoData nfo = NfoReader::read(NfoReader::findMovieNfo(path));
        if (nfo.valid) {
            m_db.exec("UPDATE items SET title=?, year=?, overview=?, runtime=?, rating=?, genres=?, tmdb_id=? WHERE id=?",
                      {nfo.title, nfo.year, nfo.plot, nfo.runtime, nfo.rating, nfo.genres, nfo.tmdbId, id});
            if (!nfo.title.isEmpty())
                m_db.exec("UPDATE items SET sort_title=? WHERE id=?", {sortKey(nfo.title), id});
            tmdbId = nfo.tmdbId;
        }
        const QString poster = NfoReader::findPoster(path, isDir);
        const QString fanart = NfoReader::findFanart(path, isDir);
        if (!poster.isEmpty())
            m_db.exec("UPDATE items SET poster=? WHERE id=?", {poster, id});
        if (!fanart.isEmpty())
            m_db.exec("UPDATE items SET fanart=? WHERE id=?", {fanart, id});
        if (!m_tmdb.isConfigured()) {
            m_db.exec("UPDATE items SET meta_state=? WHERE id=?", {nfo.valid ? MetaDone : MetaUnmatched, id});
            scheduleChanged();
            return;
        }
    } else if (!m_tmdb.isConfigured()) {
        m_db.exec("UPDATE items SET meta_state=? WHERE id=?", {MetaDone, id});
        return;
    }

    if (tmdbId > 0) {
        fetchMovieDetails(id, tmdbId);
        return;
    }

    const QString title = r.value("guess_title").toString();
    const int year = r.value("guess_year").toInt();
    ++m_metaPending;
    m_tmdb.searchMovie(title, year, [this, id, title, year](bool ok, const QJsonObject &json) {
        const QJsonArray results = json.value("results").toArray();
        if (ok && !results.isEmpty()) {
            fetchMovieDetails(id, bestMatch(results, title, year, false).value("id").toInt());
        } else if (ok && year > 0) {
            // Retry without the year; release years are often off by one.
            ++m_metaPending;
            m_tmdb.searchMovie(title, 0, [this, id, title](bool ok2, const QJsonObject &j2) {
                const QJsonArray r2 = j2.value("results").toArray();
                if (ok2 && !r2.isEmpty())
                    fetchMovieDetails(id, bestMatch(r2, title, 0, false).value("id").toInt());
                else if (ok2)
                    m_db.exec("UPDATE items SET meta_state=? WHERE id=?", {MetaUnmatched, id});
                metaTaskDone();
            });
        } else if (ok) {
            m_db.exec("UPDATE items SET meta_state=? WHERE id=?", {MetaUnmatched, id});
        }
        metaTaskDone();
    });
}

void Library::fetchMovieDetails(int id, int tmdbId)
{
    ++m_metaPending;
    m_tmdb.movie(tmdbId, [this, id, tmdbId](bool ok, const QJsonObject &m) {
        if (ok) {
            const QString title = m.value("title").toString();
            // Fill only what local NFO data didn't provide.
            m_db.exec("UPDATE items SET tmdb_id=?, "
                      "title=COALESCE(NULLIF(title,''), ?), sort_title=CASE WHEN title IS NULL OR title='' THEN ? ELSE sort_title END, "
                      "year=CASE WHEN year>0 THEN year ELSE ? END, overview=COALESCE(NULLIF(overview,''), ?), "
                      "runtime=CASE WHEN runtime>0 THEN runtime ELSE ? END, rating=CASE WHEN rating>0 THEN rating ELSE ? END, "
                      "genres=COALESCE(NULLIF(genres,''), ?), meta_state=? WHERE id=?",
                      {tmdbId, title, sortKey(title), yearOf(m.value("release_date").toString()).toInt(),
                       m.value("overview").toString(), m.value("runtime").toInt(), m.value("vote_average").toDouble(),
                       genreNames(m.value("genres").toArray()).join(", "), MetaDone, id});
            const QVariantMap r = m_db.row("SELECT poster, fanart FROM items WHERE id=?", {id});
            if (r.value("poster").toString().isEmpty())
                setImage("items", id, "poster", TmdbClient::imageUrl(m.value("poster_path").toString(), "w342"));
            if (r.value("fanart").toString().isEmpty())
                setImage("items", id, "fanart", TmdbClient::imageUrl(m.value("backdrop_path").toString(), "w1280"));
        }
        metaTaskDone();
    });
}

void Library::localEpisodeMetadata(int showId)
{
    const QVariantList eps = m_db.rows("SELECT id, path FROM items WHERE show_id=? AND meta_state=0 AND missing=0", {showId});
    for (const QVariant &v : eps) {
        const QVariantMap e = v.toMap();
        const int id = e.value("id").toInt();
        const QString path = e.value("path").toString();
        const NfoData nfo = NfoReader::read(NfoReader::findEpisodeNfo(path));
        if (nfo.valid)
            m_db.exec("UPDATE items SET title=?, overview=?, runtime=?, rating=? WHERE id=?",
                      {nfo.title, nfo.plot, nfo.runtime, nfo.rating, id});
        const QString thumb = NfoReader::findThumb(path);
        if (!thumb.isEmpty())
            m_db.exec("UPDATE items SET still=? WHERE id=?", {thumb, id});
        if (!m_tmdb.isConfigured())
            m_db.exec("UPDATE items SET meta_state=? WHERE id=?", {nfo.valid ? MetaDone : MetaUnmatched, id});
    }
}

void Library::processShow(int showId)
{
    const QVariantMap s = showRow(showId);
    if (s.isEmpty())
        return;
    const QString dir = s.value("dir").toString();
    const bool locked = s.value("locked").toBool();
    int tmdbId = s.value("tmdb_id").toInt();

    localEpisodeMetadata(showId);

    if (s.value("meta_state").toInt() != MetaPending) {
        // Show known; only new episodes need data.
        if (tmdbId > 0 && m_tmdb.isConfigured())
            fetchSeasons(showId, tmdbId);
        scheduleChanged();
        return;
    }

    if (!locked) {
        const NfoData nfo = NfoReader::read(NfoReader::findShowNfo(dir));
        if (nfo.valid) {
            m_db.exec("UPDATE shows SET title=?, year=?, overview=?, rating=?, genres=?, tmdb_id=? WHERE id=?",
                      {nfo.title, nfo.year, nfo.plot, nfo.rating, nfo.genres, nfo.tmdbId, showId});
            if (!nfo.title.isEmpty())
                m_db.exec("UPDATE shows SET sort_title=? WHERE id=?", {sortKey(nfo.title), showId});
            tmdbId = nfo.tmdbId;
        }
        const QString poster = NfoReader::findPoster(dir, true);
        const QString fanart = NfoReader::findFanart(dir, true);
        if (!poster.isEmpty())
            m_db.exec("UPDATE shows SET poster=? WHERE id=?", {poster, showId});
        if (!fanart.isEmpty())
            m_db.exec("UPDATE shows SET fanart=? WHERE id=?", {fanart, showId});
        if (!m_tmdb.isConfigured()) {
            m_db.exec("UPDATE shows SET meta_state=? WHERE id=?", {nfo.valid ? MetaDone : MetaUnmatched, showId});
            scheduleChanged();
            return;
        }
    } else if (!m_tmdb.isConfigured()) {
        m_db.exec("UPDATE shows SET meta_state=? WHERE id=?", {MetaDone, showId});
        return;
    }

    if (tmdbId > 0) {
        fetchShowDetails(showId, tmdbId);
        return;
    }

    const QString title = s.value("guess_title").toString();
    const int year = s.value("guess_year").toInt();
    ++m_metaPending;
    m_tmdb.searchTv(title, year, [this, showId, title, year](bool ok, const QJsonObject &json) {
        QJsonArray results = json.value("results").toArray();
        if (ok && results.isEmpty() && year > 0) {
            ++m_metaPending;
            m_tmdb.searchTv(title, 0, [this, showId, title](bool ok2, const QJsonObject &j2) {
                const QJsonArray r2 = j2.value("results").toArray();
                if (ok2 && !r2.isEmpty())
                    fetchShowDetails(showId, bestMatch(r2, title, 0, true).value("id").toInt());
                else if (ok2)
                    m_db.exec("UPDATE shows SET meta_state=? WHERE id=?", {MetaUnmatched, showId});
                metaTaskDone();
            });
        } else if (ok && !results.isEmpty()) {
            fetchShowDetails(showId, bestMatch(results, title, year, true).value("id").toInt());
        } else if (ok) {
            m_db.exec("UPDATE shows SET meta_state=? WHERE id=?", {MetaUnmatched, showId});
        }
        metaTaskDone();
    });
}

void Library::fetchShowDetails(int showId, int tmdbId)
{
    ++m_metaPending;
    m_tmdb.tv(tmdbId, [this, showId, tmdbId](bool ok, const QJsonObject &t) {
        if (ok) {
            const QString title = t.value("name").toString();
            m_db.exec("UPDATE shows SET tmdb_id=?, "
                      "title=COALESCE(NULLIF(title,''), ?), sort_title=CASE WHEN title IS NULL OR title='' THEN ? ELSE sort_title END, "
                      "year=CASE WHEN year>0 THEN year ELSE ? END, overview=COALESCE(NULLIF(overview,''), ?), "
                      "rating=CASE WHEN rating>0 THEN rating ELSE ? END, genres=COALESCE(NULLIF(genres,''), ?), meta_state=? WHERE id=?",
                      {tmdbId, title, sortKey(title), yearOf(t.value("first_air_date").toString()).toInt(),
                       t.value("overview").toString(), t.value("vote_average").toDouble(),
                       genreNames(t.value("genres").toArray()).join(", "), MetaDone, showId});
            const QVariantMap r = m_db.row("SELECT poster, fanart FROM shows WHERE id=?", {showId});
            if (r.value("poster").toString().isEmpty())
                setImage("shows", showId, "poster", TmdbClient::imageUrl(t.value("poster_path").toString(), "w342"));
            if (r.value("fanart").toString().isEmpty())
                setImage("shows", showId, "fanart", TmdbClient::imageUrl(t.value("backdrop_path").toString(), "w1280"));
            fetchSeasons(showId, tmdbId);
        }
        metaTaskDone();
    });
}

void Library::fetchSeasons(int showId, int tmdbId)
{
    const QVariantList seasons = m_db.rows(
        "SELECT DISTINCT season FROM items WHERE show_id=? AND missing=0 AND meta_state=0", {showId});
    for (const QVariant &v : seasons) {
        const int season = v.toMap().value("season").toInt();
        ++m_metaPending;
        m_tmdb.season(tmdbId, season, [this, showId, season](bool ok, const QJsonObject &js) {
            if (ok) {
                m_db.exec("INSERT OR REPLACE INTO seasons(show_id, season, title, overview, poster) VALUES(?,?,?,?, "
                          "(SELECT poster FROM seasons WHERE show_id=? AND season=?))",
                          {showId, season, js.value("name").toString(), js.value("overview").toString(), showId, season});
                QHash<int, QJsonObject> byNumber;
                for (const auto &e : js.value("episodes").toArray())
                    byNumber.insert(e.toObject().value("episode_number").toInt(), e.toObject());

                const QVariantList eps = m_db.rows(
                    "SELECT id, episode, still FROM items WHERE show_id=? AND season=? AND meta_state=0", {showId, season});
                m_db.transaction();
                for (const QVariant &ev : eps) {
                    const QVariantMap e = ev.toMap();
                    const int id = e.value("id").toInt();
                    const auto it = byNumber.constFind(e.value("episode").toInt());
                    if (it == byNumber.constEnd()) {
                        m_db.exec("UPDATE items SET meta_state=? WHERE id=?", {MetaUnmatched, id});
                        continue;
                    }
                    const QJsonObject je = *it;
                    m_db.exec("UPDATE items SET title=COALESCE(NULLIF(title,''), ?), overview=COALESCE(NULLIF(overview,''), ?), "
                              "air_date=?, year=?, runtime=CASE WHEN runtime>0 THEN runtime ELSE ? END, "
                              "rating=CASE WHEN rating>0 THEN rating ELSE ? END, tmdb_id=?, meta_state=? WHERE id=?",
                              {je.value("name").toString(), je.value("overview").toString(), je.value("air_date").toString(),
                               yearOf(je.value("air_date").toString()).toInt(), je.value("runtime").toInt(),
                               je.value("vote_average").toDouble(), je.value("id").toInt(), MetaDone, id});
                    if (e.value("still").toString().isEmpty())
                        setImage("items", id, "still", TmdbClient::imageUrl(je.value("still_path").toString(), "w300"));
                }
                m_db.commit();

                const QString posterUrl = TmdbClient::imageUrl(js.value("poster_path").toString(), "w342");
                if (!posterUrl.isEmpty()) {
                    ++m_metaPending;
                    m_images.fetch(posterUrl, [this, showId, season](const QString &local) {
                        if (!local.isEmpty())
                            m_db.exec("UPDATE seasons SET poster=? WHERE show_id=? AND season=?", {local, showId, season});
                        metaTaskDone();
                    });
                }
            } else {
                // Season unknown to TMDB (e.g. specials numbering) - don't retry every launch.
                m_db.exec("UPDATE items SET meta_state=? WHERE show_id=? AND season=? AND meta_state=0",
                          {MetaUnmatched, showId, season});
            }
            metaTaskDone();
        });
    }
}

void Library::refreshMetadata(const QString &type, int id)
{
    if (type == "movie") {
        m_db.exec("UPDATE items SET title=NULL, overview=NULL, genres=NULL, rating=0, "
                  "poster=CASE WHEN art_locked&1 THEN poster ELSE NULL END, fanart=CASE WHEN art_locked&2 THEN fanart ELSE NULL END, "
                  "runtime=0, year=0, meta_state=0, tmdb_id=CASE WHEN locked=1 THEN tmdb_id ELSE 0 END WHERE id=?", {id});
        processMovie(id);
    } else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.exec("UPDATE shows SET title=NULL, overview=NULL, genres=NULL, rating=0, year=0, "
                  "poster=CASE WHEN art_locked&1 THEN poster ELSE NULL END, fanart=CASE WHEN art_locked&2 THEN fanart ELSE NULL END, "
                  "meta_state=0, tmdb_id=CASE WHEN locked=1 THEN tmdb_id ELSE 0 END WHERE id=?", {showId});
        m_db.exec("UPDATE items SET title=NULL, overview=NULL, still=NULL, rating=0, runtime=0, meta_state=0 WHERE show_id=?", {showId});
        m_db.exec("DELETE FROM seasons WHERE show_id=?", {showId});
        processShow(showId);
    }
    setStatus(m_metaPending > 0 ? tr("Fetching metadata…") : QString());
    scheduleChanged();
}

namespace {
// table and row of a title: movies live in items, shows in shows.
QPair<QString, int> artTarget(Database &db, const QString &type, int id)
{
    if (type == "movie")
        return {"items", id};
    return {"shows", type == "show" ? id : db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt()};
}
} // namespace

void Library::artworkOptions(const QString &type, int id)
{
    const auto [table, row] = artTarget(m_db, type, id);
    const int tmdbId = m_db.scalar(QStringLiteral("SELECT tmdb_id FROM %1 WHERE id=?").arg(table), {row}).toInt();
    if (tmdbId <= 0 || !m_tmdb.isConfigured()) {
        emit artworkOptionsReady({{"error", tr("Identify this title first to choose its artwork.")}});
        return;
    }
    m_tmdb.images(table == "shows", tmdbId, [this](bool ok, const QJsonObject &json) {
        if (!ok) {
            emit artworkOptionsReady({{"error", tr("Couldn't load artwork from TMDB.")}});
            return;
        }
        auto list = [](const QJsonArray &arr, const char *thumbSize) {
            QVariantList out;
            for (const QJsonValue &v : arr) {
                const QJsonObject o = v.toObject();
                const QString path = o.value("file_path").toString();
                if (path.isEmpty()) continue;
                out.append(QVariantMap{{"path", path}, {"thumb", TmdbClient::imageUrl(path, thumbSize)},
                                       {"lang", o.value("iso_639_1").toString()}});
                if (out.size() >= 60) break;
            }
            return out;
        };
        emit artworkOptionsReady({{"posters", list(json.value("posters").toArray(), "w185")},
                                  {"backdrops", list(json.value("backdrops").toArray(), "w300")}});
    });
}

void Library::setArtwork(const QString &type, int id, const QString &kind, const QString &path)
{
    const auto [table, row] = artTarget(m_db, type, id);
    const bool poster = kind == "poster";
    const QString url = TmdbClient::imageUrl(path, poster ? "w500" : "w1280");
    m_images.fetch(url, [this, table, row, poster](const QString &local) {
        if (local.isEmpty())
            return;
        m_db.exec(QStringLiteral("UPDATE %1 SET %2=?, art_locked=art_locked|%3 WHERE id=?")
                      .arg(table, poster ? "poster" : "fanart").arg(poster ? 1 : 2), {local, row});
        scheduleChanged();
    });
}

void Library::resetArtwork(const QString &type, int id)
{
    const auto [table, row] = artTarget(m_db, type, id);
    m_db.exec(QStringLiteral("UPDATE %1 SET art_locked=0, poster=NULL, fanart=NULL WHERE id=?").arg(table), {row});
    refreshMetadata(table == "items" ? "movie" : "show", row);
}

void Library::verifyTmdbKey(bool retryUnmatched)
{
    const QString key = m_settings->effectiveTmdbKey().trimmed();
    auto set = [this](const QString &st) {
        if (m_tmdbKeyStatus != st) {
            m_tmdbKeyStatus = st;
            emit tmdbKeyStatusChanged();
        }
    };
    const int serial = ++m_verifySerial;
    if (key.isEmpty()) {
        set("none");
        return;
    }
    set("checking");
    m_tmdb.verify(key, [this, set, serial, retryUnmatched](int status) {
        if (serial != m_verifySerial)
            return;   // the key changed again meanwhile
        set(status == 200 ? "valid" : (status == 401 || status == 403 || status == 404) ? "invalid" : "offline");
        if (status == 200 && retryUnmatched) {
            // A working key: titles that couldn't be matched before get another try.
            m_tmdb.setApiKey(m_settings->effectiveTmdbKey());
            identifyUnmatched();
        }
    });
}

int Library::unmatchedCount()
{
    return m_db.scalar("SELECT (SELECT COUNT(*) FROM items WHERE kind='movie' AND missing=0 AND meta_state=2 AND locked=0) + "
                       "(SELECT COUNT(*) FROM shows WHERE meta_state=2 AND locked=0 "
                       " AND id IN (SELECT show_id FROM items WHERE missing=0))").toInt();
}

void Library::identifyUnmatched()
{
    m_db.exec("UPDATE items SET meta_state=0 WHERE kind='movie' AND meta_state=2 AND locked=0");
    m_db.exec("UPDATE items SET meta_state=0 WHERE kind='episode' AND show_id IN "
              "(SELECT id FROM shows WHERE meta_state=2 AND locked=0)");
    m_db.exec("UPDATE shows SET meta_state=0 WHERE meta_state=2 AND locked=0");
    startMetadata();
    scheduleChanged();
}

void Library::reidentifyAll()
{
    for (const QVariant &v : m_db.rows("SELECT id FROM items WHERE kind='movie' AND missing=0"))
        refreshMetadata("movie", v.toMap().value("id").toInt());
    for (const QVariant &v : m_db.rows("SELECT DISTINCT show_id FROM items WHERE kind='episode' AND missing=0"))
        refreshMetadata("show", v.toMap().value("show_id").toInt());
}

void Library::identifySearch(const QString &type, const QString &query, int year)
{
    auto handle = [this, type](bool ok, const QJsonObject &json) {
        QVariantList out;
        const bool tv = type != "movie";
        if (ok) {
            for (const auto &v : json.value("results").toArray()) {
                const QJsonObject r = v.toObject();
                out.append(QVariantMap{
                    {"tmdbId", r.value("id").toInt()},
                    {"title", r.value(tv ? "name" : "title").toString()},
                    {"year", yearOf(r.value(tv ? "first_air_date" : "release_date").toString())},
                    {"overview", r.value("overview").toString()},
                    {"poster", TmdbClient::imageUrl(r.value("poster_path").toString(), "w185")},
                });
                if (out.size() >= 12)
                    break;
            }
        }
        emit identifyResults(out);
    };
    if (type == "movie")
        m_tmdb.searchMovie(query, year, handle);
    else
        m_tmdb.searchTv(query, year, handle);
}

void Library::applyMatch(const QString &type, int id, int tmdbId)
{
    if (type == "movie") {
        m_db.exec("UPDATE items SET tmdb_id=?, locked=1 WHERE id=?", {tmdbId, id});
    } else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.exec("UPDATE shows SET tmdb_id=?, locked=1 WHERE id=?", {tmdbId, showId});
        id = showId;
    }
    refreshMetadata(type == "movie" ? "movie" : "show", id);
}

void Library::setManualTitle(const QString &type, int id, const QString &title, int year)
{
    const QString t = title.trimmed();
    if (t.isEmpty())
        return;
    if (type == "movie") {
        m_db.exec("UPDATE items SET guess_title=?, guess_year=?, title=?, year=?, sort_title=?, locked=1, tmdb_id=0 WHERE id=?",
                  {t, year, t, year, sortKey(t), id});
    } else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.exec("UPDATE shows SET guess_title=?, guess_year=?, title=?, year=?, sort_title=?, locked=1, tmdb_id=0 WHERE id=?",
                  {t, year, t, year, sortKey(t), showId});
    }
    scheduleChanged();
}

// ---------------------------------------------------------------------------
// Cards & browsing
// ---------------------------------------------------------------------------

QVariantMap Library::showRow(int id)
{
    return m_db.row("SELECT * FROM shows WHERE id=?", {id});
}

QVariantMap Library::movieCard(const QVariantMap &r)
{
    const double pos = r.value("position").toDouble();
    const double dur = r.value("duration").toDouble();
    const bool watched = r.value("watched").toBool();
    const int year = displayYear(r);
    QStringList sub;
    if (year > 0) sub << QString::number(year);
    if (const QString rt = runtimeText(r.value("runtime").toInt()); !rt.isEmpty()) sub << rt;
    return {
        {"id", r.value("id")},
        {"type", "movie"},
        {"title", displayTitle(r)},
        {"subtitle", sub.join(" · ")},
        {"year", year},
        {"poster", fileUrl(r.value("poster").toString())},
        {"fanart", fileUrl(r.value("fanart").toString())},
        {"overview", r.value("overview").toString()},
        {"genres", r.value("genres").toString()},
        {"rating", r.value("rating").toDouble()},
        {"progress", (!watched && dur > 0 && pos > 0) ? pos / dur : 0.0},
        {"watched", watched},
        {"favorite", r.value("favorite").toBool()},
        {"hidden", r.value("hidden").toBool()},
        {"category", r.value("category").toString()},
        {"runtimeText", runtimeText(r.value("runtime").toInt())},
        {"resumable", !watched && pos > 30},
        {"addedAt", r.value("added_at")},
        {"sortTitle", sortKey(displayTitle(r))},
    };
}

QVariantMap Library::showCard(const QVariantMap &r)
{
    const int id = r.value("id").toInt();
    const QVariantMap counts = m_db.row(
        "SELECT COUNT(*) AS total, SUM(watched) AS seen, COUNT(DISTINCT season) AS seasons FROM items "
        "WHERE show_id=? AND missing=0", {id});
    const int total = counts.value("total").toInt();
    const int seen = counts.value("seen").toInt();
    const int seasons = counts.value("seasons").toInt();
    QStringList sub;
    if (const int y = displayYear(r); y > 0) sub << QString::number(y);
    sub << (seasons > 1 ? tr("%1 seasons").arg(seasons) : tr("%n episode(s)", nullptr, total));
    return {
        {"id", id},
        {"type", "show"},
        {"title", displayTitle(r)},
        {"subtitle", sub.join(" · ")},
        {"year", displayYear(r)},
        {"poster", fileUrl(r.value("poster").toString())},
        {"fanart", fileUrl(r.value("fanart").toString())},
        {"overview", r.value("overview").toString()},
        {"genres", r.value("genres").toString()},
        {"rating", r.value("rating").toDouble()},
        {"progress", total > 0 && seen > 0 && seen < total ? double(seen) / total : 0.0},
        {"watched", total > 0 && seen == total},
        {"favorite", r.value("favorite").toBool()},
        {"hidden", r.value("hidden").toBool()},
        {"category", r.value("category").toString()},
        {"runtimeText", sub.mid(1).join(" · ")},
        {"unwatched", total - seen},
        {"addedAt", r.value("added_at")},
        {"sortTitle", sortKey(displayTitle(r))},
    };
}

QVariantMap Library::episodeCard(const QVariantMap &r, const QVariantMap &show)
{
    const double pos = r.value("position").toDouble();
    const double dur = r.value("duration").toDouble();
    const bool watched = r.value("watched").toBool();
    const int season = r.value("season").toInt();
    const int episode = r.value("episode").toInt();
    const int episodeEnd = r.value("episode_end").toInt();
    QString code = season > 0 ? QStringLiteral("S%1:E%2").arg(season).arg(episode) : tr("Special %1").arg(episode);
    if (episodeEnd > episode)
        code += QStringLiteral("-%1").arg(episodeEnd);
    QString epTitle = r.value("title").toString();
    if (epTitle.isEmpty())
        epTitle = r.value("guess_title").toString();
    if (epTitle.isEmpty())
        epTitle = tr("Episode %1").arg(episode);
    const QString poster = show.value("poster").toString();
    return {
        {"id", r.value("id")},
        {"type", "episode"},
        {"showId", show.value("id")},
        {"title", displayTitle(show)},
        {"subtitle", code + " · " + epTitle},
        {"episodeTitle", epTitle},
        {"code", code},
        {"season", season},
        {"episode", episode},
        {"year", r.value("year").toInt()},
        {"poster", fileUrl(poster)},
        {"still", fileUrl(r.value("still").toString())},
        {"fanart", fileUrl(show.value("fanart").toString())},
        {"overview", r.value("overview").toString().isEmpty() ? show.value("overview").toString() : r.value("overview").toString()},
        {"genres", show.value("genres").toString()},
        {"rating", r.value("rating").toDouble()},
        {"runtime", runtimeText(r.value("runtime").toInt())},
        {"progress", (!watched && dur > 0 && pos > 0) ? pos / dur : 0.0},
        {"watched", watched},
        {"favorite", show.value("favorite").toBool()},
        {"airDate", r.value("air_date").toString()},
    };
}

QVariantList Library::nextUp(const QSet<int> &excludeShows)
{
    QVariantList out;
    const QVariantList shows = m_db.rows(
        "SELECT show_id, MAX(last_played) AS lp FROM items WHERE kind='episode' AND missing=0 AND last_played>0 "
        "GROUP BY show_id ORDER BY lp DESC LIMIT 20");
    for (const QVariant &v : shows) {
        const int showId = v.toMap().value("show_id").toInt();
        if (excludeShows.contains(showId))
            continue;
        const QVariantMap next = m_db.row(
            "SELECT * FROM items WHERE show_id=? AND missing=0 AND watched=0 AND season>0 AND "
            "(season*10000+episode) > (SELECT COALESCE(MAX(season*10000+episode), 0) FROM items "
            "WHERE show_id=? AND watched=1 AND season>0) ORDER BY season, episode LIMIT 1",
            {showId, showId});
        if (!next.isEmpty())
            out.append(episodeCard(next, showRow(showId)));
    }
    return out;
}

bool Library::isEmpty()
{
    return m_db.scalar("SELECT COUNT(*) FROM items WHERE missing=0").toInt() == 0;
}

QStringList Library::otherRoots() const
{
    QStringList out;
    for (const QVariant &v : m_settings->roots()) {
        const QVariantMap r = v.toMap();
        if (r.value("kind").toString() == "other")
            out << QDir::cleanPath(r.value("path").toString()) + '/';
    }
    return out;
}

bool Library::inOtherRoot(const QString &path, const QStringList &roots) const
{
    for (const QString &r : roots)
        if (path.startsWith(r))
            return true;
    return false;
}

QVariantList Library::featured(int max)
{
    QVariantList out;
    QSet<int> movies, shows;
    QHash<int, QVariantMap> showCache;
    auto show = [&](int id) -> const QVariantMap & {
        auto it = showCache.find(id);
        if (it == showCache.end())
            it = showCache.insert(id, showRow(id));
        return *it;
    };

    // Started but not finished, and the next episode of shows being watched,
    // ordered by when they were last played.
    QList<QPair<qint64, QVariantMap>> resume;
    for (const QVariant &v : m_db.rows("SELECT * FROM items WHERE missing=0 AND watched=0 AND position>30 AND hidden=0 "
                                       "AND show_id NOT IN (SELECT id FROM shows WHERE hidden=1) "
                                       "ORDER BY last_played DESC LIMIT ?", {max})) {
        const QVariantMap r = v.toMap();
        QVariantMap c;
        if (r.value("kind") == "movie") {
            c = movieCard(r);
            movies.insert(r.value("id").toInt());
        } else {
            const int sid = r.value("show_id").toInt();
            if (shows.contains(sid))
                continue;
            shows.insert(sid);
            c = episodeCard(r, show(sid));
        }
        c["resume"] = true;
        resume.append({r.value("last_played").toLongLong(), c});
    }
    for (const QVariant &v : m_db.rows("SELECT id FROM shows WHERE hidden=1"))
        shows.insert(v.toMap().value("id").toInt());   // nextUp skips them
    const QVariantList next = nextUp(shows);
    for (const QVariant &v : next) {
        QVariantMap c = v.toMap();
        const int sid = c.value("showId").toInt();
        shows.insert(sid);
        c["resume"] = true;
        const qint64 lp = m_db.scalar("SELECT MAX(last_played) FROM items WHERE show_id=?", {sid}).toLongLong();
        resume.append({lp, c});
    }
    std::stable_sort(resume.begin(), resume.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    for (const auto &p : resume)
        out.append(p.second);

    // Then recently added titles that aren't already in the row.
    QVariantList recent;
    for (const QVariant &v : m_db.rows("SELECT * FROM items WHERE kind='movie' AND missing=0 AND hidden=0 ORDER BY added_at DESC LIMIT ?", {max})) {
        const QVariantMap r = v.toMap();
        if (!movies.contains(r.value("id").toInt()))
            recent.append(movieCard(r));
    }
    for (const QVariant &v : m_db.rows("SELECT * FROM shows WHERE hidden=0 AND id IN (SELECT show_id FROM items WHERE missing=0) "
                                       "ORDER BY added_at DESC LIMIT ?", {max})) {
        const QVariantMap r = v.toMap();
        if (!shows.contains(r.value("id").toInt()))
            recent.append(showCard(r));
    }
    std::sort(recent.begin(), recent.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value("addedAt").toLongLong() > b.toMap().value("addedAt").toLongLong();
    });
    out += recent;
    return out.mid(0, max);
}

// Movies and shows of one category. A title's category is its own setting
// when set, otherwise "other" for titles in Other folders, else movie/show.
QVariantList Library::collect(const QString &what, bool hideWatched, bool hiddenOnly)
{
    QVariantList out;
    const QStringList other = otherRoots();
    QSet<int> otherShows;
    if (!other.isEmpty()) {
        for (const QVariant &v : m_db.rows("SELECT show_id, path FROM items WHERE kind='episode' AND missing=0")) {
            const QVariantMap r = v.toMap();
            if (inOtherRoot(r.value("path").toString(), other))
                otherShows.insert(r.value("show_id").toInt());
        }
    }
    auto keep = [&](const QVariantMap &r, const QString &automatic) {
        if (r.value("hidden").toBool() != hiddenOnly)
            return false;
        const QString own = r.value("category").toString();
        return what == "all" || (own.isEmpty() ? automatic : own) == what;
    };
    for (const QVariant &v : m_db.rows("SELECT * FROM items WHERE kind='movie' AND missing=0")) {
        const QVariantMap r = v.toMap();
        if (!keep(r, inOtherRoot(r.value("path").toString(), other) ? "other" : "movies"))
            continue;
        const QVariantMap c = movieCard(r);
        if (!hideWatched || !c.value("watched").toBool())
            out.append(c);
    }
    for (const QVariant &v : m_db.rows("SELECT * FROM shows WHERE id IN (SELECT show_id FROM items WHERE missing=0)")) {
        const QVariantMap r = v.toMap();
        if (!keep(r, otherShows.contains(r.value("id").toInt()) ? "other" : "shows"))
            continue;
        const QVariantMap c = showCard(r);
        if (!hideWatched || !c.value("watched").toBool())
            out.append(c);
    }
    return out;
}

QVariantList Library::browse(const QString &what, const QString &sort, bool hideWatched)
{
    QVariantList out = collect(what, hideWatched, false);
    std::sort(out.begin(), out.end(), [&sort](const QVariant &va, const QVariant &vb) {
        const QVariantMap a = va.toMap(), b = vb.toMap();
        if (sort == "year" && a.value("year") != b.value("year"))
            return a.value("year").toInt() > b.value("year").toInt();
        if (sort == "added" && a.value("addedAt") != b.value("addedAt"))
            return a.value("addedAt").toLongLong() > b.value("addedAt").toLongLong();
        return a.value("sortTitle").toString() < b.value("sortTitle").toString();
    });
    return out;
}

QVariantList Library::hiddenTitles()
{
    QVariantList out = collect("all", false, true);
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value("sortTitle").toString() < b.toMap().value("sortTitle").toString();
    });
    return out;
}

QVariantList Library::search(const QString &text, const QString &what)
{
    const QString needle = FilenameParser::normalized(text);
    if (needle.isEmpty())
        return browse(what, m_settings->sortOrder(), false);
    QVariantList out;
    for (const QVariant &v : browse(what, "title", false)) {
        const QVariantMap c = v.toMap();
        if (c.value("sortTitle").toString().contains(needle)
            || FilenameParser::normalized(c.value("title").toString()).contains(needle))
            out.append(c);
    }
    return out;
}

void Library::setHidden(const QString &type, int id, bool hidden)
{
    if (type == "movie")
        m_db.exec("UPDATE items SET hidden=? WHERE id=?", {hidden ? 1 : 0, id});
    else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.exec("UPDATE shows SET hidden=? WHERE id=?", {hidden ? 1 : 0, showId});
    }
    scheduleChanged();
}

void Library::setCategory(const QString &type, int id, const QString &category)
{
    if (type == "movie")
        m_db.exec("UPDATE items SET category=? WHERE id=?", {category, id});
    else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.exec("UPDATE shows SET category=? WHERE id=?", {category, showId});
    }
    scheduleChanged();
}

QVariantMap Library::details(const QString &type, int id)
{
    if (type == "movie") {
        const QVariantMap r = m_db.row("SELECT * FROM items WHERE id=?", {id});
        if (r.isEmpty())
            return {};
        QVariantMap d = movieCard(r);
        d["path"] = r.value("path");
        d["position"] = r.value("position").toDouble();
        d["duration"] = r.value("duration").toDouble();
        d["runtimeText"] = runtimeText(r.value("runtime").toInt());
        d["matched"] = r.value("meta_state").toInt() == MetaDone && r.value("tmdb_id").toInt() > 0;
        d["playId"] = id;
        d["resume"] = !r.value("watched").toBool() && r.value("position").toDouble() > 30;
        return d;
    }

    int showId = id;
    if (type == "episode")
        showId = m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
    const QVariantMap s = showRow(showId);
    if (s.isEmpty())
        return {};
    QVariantMap d = showCard(s);
    d["matched"] = s.value("tmdb_id").toInt() > 0;

    QVariantList seasons;
    QMap<int, QVariantList> bySeason;
    for (const QVariant &v : m_db.rows("SELECT * FROM items WHERE show_id=? AND missing=0 ORDER BY season, episode, path", {showId}))
        bySeason[v.toMap().value("season").toInt()].append(episodeCard(v.toMap(), s));
    // Regular seasons first, specials last.
    QList<int> order = bySeason.keys();
    std::stable_partition(order.begin(), order.end(), [](int n) { return n > 0; });
    for (int n : order) {
        const QVariantMap sr = m_db.row("SELECT * FROM seasons WHERE show_id=? AND season=?", {showId, n});
        const QVariantList eps = bySeason.value(n);
        int seen = 0;
        for (const QVariant &e : eps)
            seen += e.toMap().value("watched").toBool();
        seasons.append(QVariantMap{
            {"season", n},
            {"title", n == 0 ? tr("Specials") : (sr.value("title").toString().isEmpty() ? tr("Season %1").arg(n) : sr.value("title").toString())},
            {"poster", fileUrl(sr.value("poster").toString())},
            {"episodes", eps},
            {"watched", seen == eps.size()},
        });
    }
    d["seasons"] = seasons;

    // Episode to play from the big Play button: in-progress, else next unwatched.
    QVariantMap target = m_db.row(
        "SELECT * FROM items WHERE show_id=? AND missing=0 AND watched=0 AND position>30 ORDER BY last_played DESC LIMIT 1", {showId});
    if (target.isEmpty()) {
        const QVariantList nu = nextUp({});
        for (const QVariant &v : nu)
            if (v.toMap().value("showId").toInt() == showId)
                target = m_db.row("SELECT * FROM items WHERE id=?", {v.toMap().value("id")});
    }
    if (target.isEmpty())
        target = m_db.row("SELECT * FROM items WHERE show_id=? AND missing=0 AND watched=0 ORDER BY season=0, season, episode LIMIT 1", {showId});
    if (target.isEmpty())
        target = m_db.row("SELECT * FROM items WHERE show_id=? AND missing=0 ORDER BY season=0, season, episode LIMIT 1", {showId});
    if (type == "episode")
        target = m_db.row("SELECT * FROM items WHERE id=?", {id});
    if (!target.isEmpty()) {
        const QVariantMap ec = episodeCard(target, s);
        d["playId"] = target.value("id");
        d["playLabel"] = ec.value("code");
        d["playSeason"] = target.value("season");
        d["resume"] = !target.value("watched").toBool() && target.value("position").toDouble() > 30;
        d["position"] = target.value("position").toDouble();
    }
    return d;
}

// ---------------------------------------------------------------------------
// Playback state
// ---------------------------------------------------------------------------

QVariantMap Library::playInfo(int itemId)
{
    const QVariantMap r = m_db.row("SELECT * FROM items WHERE id=?", {itemId});
    if (r.isEmpty())
        return {};
    QVariantMap out{
        {"id", itemId},
        {"path", r.value("path")},
        {"position", r.value("watched").toBool() ? 0.0 : r.value("position").toDouble()},
        {"duration", r.value("duration").toDouble()},
        {"subDelay", r.value("sub_delay").toDouble()},
        {"sid", r.value("sid").toString()},
        {"aid", r.value("aid").toString()},
        {"subFile", r.value("sub_file").toString()},
        {"kind", r.value("kind")},
        {"nextId", nextEpisode(itemId)},
        {"season", r.value("kind") == "episode" ? r.value("season").toInt() : 0},
        {"episode", r.value("kind") == "episode" ? r.value("episode").toInt() : 0},
    };
    if (r.value("kind") == "episode") {
        const QVariantMap c = episodeCard(r, showRow(r.value("show_id").toInt()));
        out["title"] = c.value("title");
        out["subtitle"] = c.value("subtitle");
        out["searchTitle"] = c.value("title");
    } else {
        out["title"] = displayTitle(r);
        out["subtitle"] = displayYear(r) > 0 ? QString::number(displayYear(r)) : QString();
    }
    return out;
}

int Library::nextEpisode(int itemId)
{
    const QVariantMap r = m_db.row("SELECT show_id, season, episode, kind FROM items WHERE id=?", {itemId});
    if (r.value("kind") != "episode")
        return -1;
    const QVariant next = m_db.scalar(
        "SELECT id FROM items WHERE show_id=? AND missing=0 AND season>0 AND (season*10000+episode) > ? "
        "ORDER BY season, episode LIMIT 1",
        {r.value("show_id"), r.value("season").toInt() * 10000 + r.value("episode").toInt()});
    return next.isValid() ? next.toInt() : -1;
}

bool Library::saveProgress(int itemId, double position, double duration)
{
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    if (duration > 0 && position / duration >= kWatchedThreshold) {
        const bool was = m_db.scalar("SELECT watched FROM items WHERE id=?", {itemId}).toBool();
        m_db.exec("UPDATE items SET watched=1, position=0, duration=?, last_played=?, "
                  "play_count=play_count+? WHERE id=?", {duration, now, was ? 0 : 1, itemId});
        scheduleChanged();
        return !was;
    }
    m_db.exec("UPDATE items SET position=?, duration=?, last_played=? WHERE id=?",
              {position < 10 ? 0.0 : position, duration, now, itemId});
    scheduleChanged();
    return false;
}

void Library::saveTrackPrefs(int itemId, const QString &sid, const QString &aid, double subDelay, const QString &subFile)
{
    m_db.exec("UPDATE items SET sid=?, aid=?, sub_delay=?, sub_file=? WHERE id=?", {sid, aid, subDelay, subFile, itemId});
}

void Library::setWatched(const QString &type, int id, bool watched)
{
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    if (type == "show")
        m_db.exec("UPDATE items SET watched=?, position=0, last_played=CASE WHEN ? THEN ? ELSE last_played END WHERE show_id=?",
                  {watched, watched, now, id});
    else
        m_db.exec("UPDATE items SET watched=?, position=0, last_played=CASE WHEN ? THEN ? ELSE last_played END WHERE id=?",
                  {watched, watched, now, id});
    scheduleChanged();
}

void Library::setSeasonWatched(int showId, int season, bool watched)
{
    m_db.exec("UPDATE items SET watched=?, position=0 WHERE show_id=? AND season=?", {watched, showId, season});
    scheduleChanged();
}

void Library::toggleFavorite(const QString &type, int id)
{
    if (type == "movie")
        m_db.exec("UPDATE items SET favorite=1-favorite WHERE id=?", {id});
    else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.exec("UPDATE shows SET favorite=1-favorite WHERE id=?", {showId});
    }
    scheduleChanged();
}

// ---------------------------------------------------------------------------
// Folder browsing for the settings screen
// ---------------------------------------------------------------------------

QVariantList Library::listDirs(const QString &path)
{
    QVariantList out;
    QDir dir(path);
    if (!dir.exists())
        return out;
    const auto entries = dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable, QDir::Name | QDir::IgnoreCase);
    for (const QFileInfo &fi : entries) {
        if (fi.fileName().startsWith('.'))
            continue;
        out.append(QVariantMap{{"name", fi.fileName()}, {"path", fi.absoluteFilePath()}});
    }
    return out;
}

QVariantList Library::quickLocations()
{
    QVariantList out;
    auto add = [&out](const QString &name, const QString &path) {
        if (QFileInfo(path).isDir())
            out.append(QVariantMap{{"name", name}, {"path", path}});
    };
    const QString home = QDir::homePath();
    add(tr("Home"), home);
    add(tr("Videos"), QStandardPaths::writableLocation(QStandardPaths::MoviesLocation));
    add(tr("Downloads"), QStandardPaths::writableLocation(QStandardPaths::DownloadLocation));
    // SD cards and USB drives (SteamOS mounts them under /run/media).
    for (const QStorageInfo &s : QStorageInfo::mountedVolumes()) {
        const QString root = s.rootPath();
        if (root.startsWith("/run/media/") || root.startsWith("/media/") || root.startsWith("/mnt/"))
            add(s.displayName().isEmpty() ? root : s.displayName(), root);
    }
    return out;
}
