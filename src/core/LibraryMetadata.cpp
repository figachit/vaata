// Details and artwork: local .nfo and images first, then TMDB. Matches can be fixed by hand.
#include "Library.h"
#include "LibraryInternal.h"

#include "AppSettings.h"
#include "FileHash.h"
#include "FilenameParser.h"
#include "FrameGrabber.h"
#include "MatchScore.h"
#include "MediaProbe.h"
#include "NfoReader.h"

#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QScreen>
#include <QSqlRecord>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QUrl>
#include <QtConcurrent>
#include <algorithm>
#include <limits>
#include <memory>
#include <numeric>

using namespace LibraryInternal;

// --- Metadata ---

// Counts titles still waiting (lookups include images and seasons).
QString Library::metadataStatus()
{
    const int left = m_db.scalar("SELECT (SELECT COUNT(*) FROM items WHERE kind='movie' AND missing=0 AND meta_state=0) + "
                                 "(SELECT COUNT(DISTINCT s.id) FROM shows s JOIN items i ON i.show_id=s.id "
                                 " WHERE i.missing=0 AND (s.meta_state=0 OR i.meta_state=0))")
                         .toInt();
    return left > 0 ? tr("Getting artwork and details · %1 left").arg(left) : tr("Getting artwork and details…");
}

void Library::metaTaskDone()
{
    if (--m_metaPending <= 0) {
        m_metaPending = 0;
        m_detailsRunning = false;
        setStatus(QString());
        if (m_detailsAgain) {
            m_detailsAgain = false;
            QTimer::singleShot(0, this, &Library::updateDetails);
        }
        if (m_metaAgain) {
            m_metaAgain = false;
            QTimer::singleShot(0, this, &Library::startMetadata);
        }
    } else {
        scheduleMetaStatus();
    }
    scheduleChanged();
}

// At most twice a second: a first pass would run it once per reply.
void Library::scheduleMetaStatus()
{
    if (m_metaPending <= 0) {
        m_metaStatusTimer.stop();
        setStatus(QString());
    } else if (!m_metaStatusTimer.isActive()) {
        m_metaStatusTimer.start();
    }
}

// Looking for a title's .nfo and sidecar images is slow on an SD card or USB drive, so a pass does it in a worker thread.
struct LocalMeta {
    NfoData nfo;
    QString poster, fanart, thumb;
    bool isDir = false;
};

namespace {
LocalMeta movieFiles(const QString &path)
{
    LocalMeta m;
    m.isDir = QFileInfo(path).isDir();
    m.nfo = NfoReader::read(NfoReader::findMovieNfo(path));
    m.poster = NfoReader::findPoster(path, m.isDir);
    m.fanart = NfoReader::findFanart(path, m.isDir);
    return m;
}

LocalMeta showFiles(const QString &dir)
{
    LocalMeta m;
    m.isDir = true;
    m.nfo = NfoReader::read(NfoReader::findShowNfo(dir));
    m.poster = NfoReader::findPoster(dir, true);
    m.fanart = NfoReader::findFanart(dir, true);
    return m;
}

LocalMeta episodeFiles(const QString &path)
{
    LocalMeta m;
    m.nfo = NfoReader::read(NfoReader::findEpisodeNfo(path));
    m.thumb = NfoReader::findThumb(path);
    return m;
}

struct LocalLookup {
    QList<int> movies, shows;
    QHash<int, QString> moviePaths, showDirs, episodePaths;
    QHash<int, LocalMeta> movieFiles, showFiles, episodeFiles;
};
} // namespace

void Library::startMetadata()
{
    // Pending titles keep meta_state 0 until their lookups answer. A second pass now would look them up twice.
    if (m_metaPending > 0 || m_localLookup) {
        m_metaAgain = true;
        return;
    }
    m_tmdb.setApiKey(m_settings->effectiveTmdbKey());

    auto job = std::make_shared<LocalLookup>();
    for (const QVariant &v : m_db.rows("SELECT id, path, locked FROM items WHERE kind='movie' AND missing=0 AND meta_state=0")) {
        const QVariantMap r = v.toMap();
        job->movies.append(r.value("id").toInt());
        if (!r.value("locked").toBool())
            job->moviePaths.insert(r.value("id").toInt(), r.value("path").toString());
    }
    for (const QVariant &v : m_db.rows("SELECT DISTINCT s.id, s.dir, s.locked, s.meta_state FROM shows s JOIN items i "
                                       "ON i.show_id=s.id WHERE i.missing=0 AND (s.meta_state=0 OR i.meta_state=0)")) {
        const QVariantMap r = v.toMap();
        job->shows.append(r.value("id").toInt());
        if (!r.value("locked").toBool() && r.value("meta_state").toInt() == MetaPending)
            job->showDirs.insert(r.value("id").toInt(), r.value("dir").toString());
    }
    if (job->movies.isEmpty() && job->shows.isEmpty())
        return;
    for (const QVariant &v : m_db.rows("SELECT id, path FROM items WHERE kind='episode' AND missing=0 AND meta_state=0")) {
        const QVariantMap r = v.toMap();
        job->episodePaths.insert(r.value("id").toInt(), r.value("path").toString());
    }
    setStatus(metadataStatus());

    m_localLookup = true;
    // Runs on this thread when the worker is done. Nothing runs if the library is gone.
    const auto apply = [this, job]() {
        m_localLookup = false;
        m_db.transaction();
        for (const int id : std::as_const(job->movies)) {
            const auto it = job->movieFiles.constFind(id);
            processMovie(id, it != job->movieFiles.constEnd() ? &*it : nullptr);
        }
        for (const int id : std::as_const(job->shows)) {
            const auto it = job->showFiles.constFind(id);
            processShow(id, it != job->showFiles.constEnd() ? &*it : nullptr, &job->episodeFiles);
        }
        commitOrReport();
        scheduleChanged();
        if (m_metaPending == 0) {
            setStatus(QString());
            if (m_metaAgain) {
                m_metaAgain = false;
                QTimer::singleShot(0, this, &Library::startMetadata);
            }
        }
    };
    (void)QtConcurrent::run([job]() {
        for (auto it = job->moviePaths.cbegin(); it != job->moviePaths.cend(); ++it)
            job->movieFiles.insert(it.key(), movieFiles(it.value()));
        for (auto it = job->showDirs.cbegin(); it != job->showDirs.cend(); ++it)
            job->showFiles.insert(it.key(), showFiles(it.value()));
        for (auto it = job->episodePaths.cbegin(); it != job->episodePaths.cend(); ++it)
            job->episodeFiles.insert(it.key(), episodeFiles(it.value()));
    }).then(this, apply);
}

void Library::setImage(const QString &table, int id, const QString &column, const QString &url)
{
    if (url.isEmpty())
        return;
    ++m_metaPending;
    m_images.fetch(url, [this, table, id, column](const QString &local) {
        if (!local.isEmpty())
            m_db.write(QStringLiteral("UPDATE %1 SET %2=? WHERE id=?").arg(table, column), {local, id});
        metaTaskDone();
    });
}

QString Library::backdropSize() const
{
    // w1280 fills the Deck. Larger screens (docked to a TV) get the original.
    int edge = 0;
    if (qobject_cast<QGuiApplication *>(QCoreApplication::instance())) {
        for (QScreen *screen : QGuiApplication::screens()) {
            const QSize sz = screen->size() * screen->devicePixelRatio();
            edge = qMax(edge, qMax(sz.width(), sz.height()));
        }
    }
    return edge > 1280 ? QStringLiteral("original") : QStringLiteral("w1280");
}

// From a details reply with images and videos appended.
void Library::applyExtras(const QString &table, int id, const QJsonObject &json, bool refresh)
{
    const QVariantMap r = m_db.row(QStringLiteral("SELECT fanart, fanart_path, art_locked FROM %1 WHERE id=?").arg(table), {id});
    if (r.isEmpty())
        return;
    const QString lang = m_tmdb.language().section('-', 0, 0);
    const QString logo = bestLogo(json, lang);
    const QString trailer = bestTrailer(json, lang);
    const QJsonObject images = json.value("images").toObject();

    // Older rows do not record their TMDB image, so it is found among the reply's images.
    const QString fanart = r.value("fanart").toString();
    QString path = r.value("fanart_path").toString();
    if (path.isEmpty() && !fanart.isEmpty()) {
        QStringList candidates{json.value("backdrop_path").toString()};
        const QJsonArray backdrops = images.value("backdrops").toArray();
        for (const auto &v : backdrops)
            candidates << v.toObject().value("file_path").toString();
        for (const QString &c : std::as_const(candidates))
            for (const char *size : {"w1280", "original"})
                if (!c.isEmpty() && m_images.localPathFor(TmdbClient::imageUrl(c, QLatin1String(size))) == fanart)
                    path = c;
    }
    if (fanart.isEmpty() && !(r.value("art_locked").toInt() & 2))
        path = json.value("backdrop_path").toString();
    // A refresh follows TMDB's backdrop, unless it was picked by hand or is a local fanart.jpg.
    if (refresh && !(r.value("art_locked").toInt() & 2) && (fanart.isEmpty() || isCached(fanart))
        && !json.value("backdrop_path").toString().isEmpty())
        path = json.value("backdrop_path").toString();
    if (!path.isEmpty()) {
        m_db.write(QStringLiteral("UPDATE %1 SET fanart_path=? WHERE id=?").arg(table), {path, id});
        const QString url = TmdbClient::imageUrl(path, backdropSize());
        if (m_images.localPathFor(url) != fanart)
            setImage(table, id, "fanart", url);
    }

    if (!logo.isEmpty())
        setImage(table, id, "logo", TmdbClient::imageUrl(logo, "w500"));
    m_db.write(QStringLiteral("UPDATE %1 SET logo=CASE WHEN ?='' THEN NULL ELSE logo END, logo_path=NULLIF(?,''), "
                              "trailer=NULLIF(?,''), extras=? WHERE id=?")
                   .arg(table),
               {logo, logo, trailer, kExtrasVersion, id});
}

// Backfills logos, trailers, backdrop paths and credits for titles matched earlier.
void Library::fetchExtras()
{
    if (!m_tmdb.isConfigured())
        return;
    const QVariantList movies = m_db.rows("SELECT id, tmdb_id FROM items WHERE kind='movie' AND missing=0 AND tmdb_id>0 "
                                          "AND meta_state=? AND extras<?",
                                          {MetaDone, kExtrasVersion});
    const QVariantList shows = m_db.rows("SELECT id, tmdb_id FROM shows WHERE tmdb_id>0 AND meta_state=? AND extras<? "
                                         "AND id IN (SELECT show_id FROM items WHERE missing=0)",
                                         {MetaDone, kExtrasVersion});
    for (const auto &entry : {std::pair{movies, QStringLiteral("items")}, std::pair{shows, QStringLiteral("shows")}}) {
        const QString table = entry.second;
        for (const QVariant &v : entry.first) {
            const int id = v.toMap().value("id").toInt();
            const QString key = table + ':' + QString::number(id);
            if (m_extrasPending.contains(key))
                continue;
            m_extrasPending.insert(key);
            auto done = [this, table, id, key](bool ok, const QJsonObject &json) {
                m_extrasPending.remove(key);
                if (ok) {
                    applyExtras(table, id, json);
                    // The same request carries the credits, which titles matched before they were kept lack.
                    const bool show = table == QLatin1String("shows");
                    if (const QString names = creditNames(json, show); !names.isEmpty())
                        m_db.write(QStringLiteral("UPDATE %1 SET %2=? WHERE id=?").arg(table, show ? "creators" : "directors"),
                                   {names, id});
                }
                scheduleChanged();
            };
            if (table == QLatin1String("items"))
                m_tmdb.movie(v.toMap().value("tmdb_id").toInt(), done);
            else
                m_tmdb.tv(v.toMap().value("tmdb_id").toInt(), done);
        }
    }
}

// The screen changed size class (docked to a TV): backdrops are fetched again at the new size.
void Library::resizeBackdrops()
{
    const QString size = backdropSize();
    if (m_settings->backdropSize() == size)
        return;
    m_settings->setBackdropSize(size);
    for (const char *table : {"items", "shows"}) {
        for (const QVariant &v : m_db.rows(
                 QStringLiteral("SELECT id, fanart_path FROM %1 WHERE COALESCE(fanart_path,'')<>''").arg(QLatin1String(table)))) {
            const QVariantMap r = v.toMap();
            setImage(QLatin1String(table), r.value("id").toInt(), "fanart",
                     TmdbClient::imageUrl(r.value("fanart_path").toString(), size));
        }
    }
}

bool Library::applyLocal(const QString &table, int id, bool locked, const LocalMeta &files, int &tmdbId)
{
    const NfoData &nfo = files.nfo;
    if (!locked) {
        if (nfo.valid) {
            // Shows have no runtime of their own (their episodes do).
            const bool movie = table == QLatin1String("items");
            m_db.write("UPDATE " + table + " SET title=?, year=?, overview=?, rating=?, genres=?, tmdb_id=?"
                           + (movie ? ", runtime=?" : "") + " WHERE id=?",
                       movie ? QVariantList{nfo.title, nfo.year, nfo.plot, nfo.rating, nfo.genres, nfo.tmdbId, nfo.runtime, id}
                             : QVariantList{nfo.title, nfo.year, nfo.plot, nfo.rating, nfo.genres, nfo.tmdbId, id});
            if (!nfo.title.isEmpty())
                m_db.write("UPDATE " + table + " SET sort_title=? WHERE id=?", {sortKey(nfo.title), id});
            tmdbId = nfo.tmdbId;
        }
        if (!files.poster.isEmpty())
            m_db.write("UPDATE " + table + " SET poster=? WHERE id=? AND (art_locked&1)=0", {files.poster, id});
        if (!files.fanart.isEmpty())
            m_db.write("UPDATE " + table + " SET fanart=? WHERE id=? AND (art_locked&2)=0", {files.fanart, id});
    }
    if (m_tmdb.isConfigured())
        return true;
    m_db.write("UPDATE " + table + " SET meta_state=? WHERE id=?", {locked || nfo.valid ? MetaDone : MetaUnmatched, id});
    scheduleChanged();
    return false;
}

void Library::processMovie(int id, const LocalMeta *local)
{
    const QVariantMap r = m_db.row("SELECT * FROM items WHERE id=?", {id});
    if (r.isEmpty())
        return;
    const QString path = r.value("path").toString();
    const bool locked = r.value("locked").toBool();
    int tmdbId = r.value("tmdb_id").toInt();
    const bool isDir = local ? local->isDir : QFileInfo(path).isDir();

    if (!applyLocal("items", id, locked, locked ? LocalMeta() : local ? *local : movieFiles(path), tmdbId))
        return;

    if (tmdbId > 0) {
        fetchMovie(id, tmdbId);
        return;
    }

    const QFileInfo fi(path);
    QStringList raw{isDir ? fi.fileName() : fi.completeBaseName()};
    if (!isDir) {
        const QString parent = QDir::cleanPath(fi.absolutePath());
        const bool isRoot = isLibraryRoot(parent);
        if (!isRoot)
            raw << QFileInfo(parent).fileName();
    }
    searchChain(false, matchQueries(r.value("guess_title").toString(), r.value("guess_year").toInt(), raw),
                r.value("guess_year").toInt(), [this, id](int tmdbId) {
                    if (tmdbId > 0)
                        fetchMovie(id, tmdbId);
                    else if (tmdbId == 0)
                        m_db.write("UPDATE items SET meta_state=? WHERE id=?", {MetaUnmatched, id});
                });
}

namespace {
// Skips too-short or duplicate searches.
void addQuery(QList<QPair<QString, int>> &queries, const QString &t, int y, int minLength)
{
    const QString text = t.simplified();
    if (text.size() < minLength)
        return;
    for (const auto &e : std::as_const(queries))
        if (e.second == y && e.first.compare(text, Qt::CaseInsensitive) == 0)
            return;
    queries.append({text, y});
}
} // namespace

QList<QPair<QString, int>> Library::matchQueries(const QString &title, int year, const QStringList &rawNames) const
{
    QList<QPair<QString, int>> q;
    auto add = [&q](const QString &t, int y) { addQuery(q, t, y, 2); };
    auto addBoth = [&](const QString &t, int y) {
        if (y > 0)
            add(t, y);
        // Release years are often off by one.
        add(t, 0);
    };
    addBoth(title, year);
    for (const QString &name : rawNames)
        for (const QString &alt : FilenameParser::alternateTitles(name))
            addBoth(alt, year);
    for (const QString &name : rawNames) {
        const ParsedName p = FilenameParser::parse(name);
        addBoth(p.title, p.year > 0 ? p.year : year);
    }
    if (const QString cyr = FilenameParser::toCyrillic(title); !cyr.isEmpty())
        addBoth(cyr, year);
    return q;
}

void Library::searchChain(bool tv, QList<QPair<QString, int>> queries, int knownYear, const std::function<void(int)> &done)
{
    if (queries.isEmpty()) {
        done(0);
        return;
    }
    const auto [title, year] = queries.takeFirst();
    ++m_metaPending;
    auto handle = [this, tv, queries, knownYear, done, title = title, year = year](bool ok, const QJsonObject &json) {
        const QJsonArray results = json.value("results").toArray();
        if (!ok)
            done(-1);
        else if (const auto [match, sure] = bestMatch(results, title, knownYear > 0 ? knownYear : year, tv);
                 sure >= MatchScore::kAccept)
            done(match.value("id").toInt());
        else
            searchChain(tv, queries, knownYear, done);
        metaTaskDone();
    };
    if (tv)
        m_tmdb.searchTv(title, year, handle);
    else
        m_tmdb.searchMovie(title, year, handle);
}

void Library::localEpisodeMetadata(int showId, const QHash<int, LocalMeta> *episodes)
{
    const QVariantList eps = m_db.rows("SELECT id, path FROM items WHERE show_id=? AND meta_state=0 AND missing=0", {showId});
    for (const QVariant &v : eps) {
        const QVariantMap e = v.toMap();
        const int id = e.value("id").toInt();
        const auto found = episodes ? episodes->constFind(id) : QHash<int, LocalMeta>::const_iterator();
        const LocalMeta files = episodes && found != episodes->constEnd() ? *found : episodeFiles(e.value("path").toString());
        const NfoData &nfo = files.nfo;
        if (nfo.valid)
            m_db.write("UPDATE items SET title=?, overview=?, runtime=?, rating=? WHERE id=?",
                       {nfo.title, nfo.plot, nfo.runtime, nfo.rating, id});
        if (!files.thumb.isEmpty())
            m_db.write("UPDATE items SET still=? WHERE id=?", {files.thumb, id});
        if (!m_tmdb.isConfigured())
            m_db.write("UPDATE items SET meta_state=? WHERE id=?", {nfo.valid ? MetaDone : MetaUnmatched, id});
    }
}

void Library::processShow(int showId, const LocalMeta *local, const QHash<int, LocalMeta> *episodes)
{
    const QVariantMap s = showRow(showId);
    if (s.isEmpty())
        return;
    const QString dir = s.value("dir").toString();
    const bool locked = s.value("locked").toBool();
    int tmdbId = s.value("tmdb_id").toInt();

    localEpisodeMetadata(showId, episodes);

    if (s.value("meta_state").toInt() != MetaPending) {
        if (tmdbId > 0 && m_tmdb.isConfigured()) {
            fetchSeasons(showId, tmdbId);
        } else {
            // Settle these now, or every pass picks the show up again.
            const int state = s.value("meta_state").toInt() == MetaUnmatched ? MetaUnmatched : MetaDone;
            m_db.write("UPDATE items SET meta_state=? WHERE show_id=? AND meta_state=0", {state, showId});
        }
        scheduleChanged();
        return;
    }

    if (!applyLocal("shows", showId, locked, locked ? LocalMeta() : local ? *local : showFiles(dir), tmdbId))
        return;

    if (tmdbId > 0) {
        fetchShow(showId, tmdbId);
        return;
    }

    QStringList raw;
    if (const QString dir = s.value("dir").toString(); !dir.isEmpty())
        raw << QFileInfo(dir).fileName();
    searchChain(true, matchQueries(s.value("guess_title").toString(), s.value("guess_year").toInt(), raw),
                s.value("guess_year").toInt(), [this, showId](int tmdbId) {
                    if (tmdbId > 0)
                        fetchShow(showId, tmdbId);
                    else if (tmdbId == 0) {
                        m_db.write("UPDATE shows SET meta_state=? WHERE id=?", {MetaUnmatched, showId});
                        m_db.write("UPDATE items SET meta_state=? WHERE show_id=? AND meta_state=0", {MetaUnmatched, showId});
                    }
                });
}

// Never over a local file (poster.jpg beside the video). Hand-picked images are checked by the caller.
bool Library::wantsTmdbImage(const QString &file, const QString &storedPath, const QString &tmdbPath) const
{
    return !tmdbPath.isEmpty() && (file.isEmpty() || (isCached(file) && tmdbPath != storedPath));
}

void Library::setTmdbImage(const QString &table, int id, const QString &column, const QString &tmdbPath, const char *size)
{
    setImage(table, id, column, TmdbClient::imageUrl(tmdbPath, size));
    m_db.write("UPDATE " + table + " SET " + column + "_path=? WHERE id=?", {tmdbPath, id});
}

void Library::fetchMovie(int id, int tmdbId, bool refresh)
{
    ++m_metaPending;
    m_tmdb.movie(tmdbId, [this, id, tmdbId, refresh](bool ok, const QJsonObject &m) {
        const QVariantMap r = m_db.row("SELECT path, locked, poster, poster_path, art_locked FROM items WHERE id=?", {id});
        if (ok && !r.isEmpty()) {
            const QString title = m.value("title").toString();
            const int year = yearOf(m.value("release_date").toString()).toInt();
            const QString genres = genreNames(m.value("genres").toArray()).join(", ");
            if (!refresh) {
                m_db.write(
                    "UPDATE items SET tmdb_id=?, title=COALESCE(NULLIF(title,''), ?), "
                    "sort_title=CASE WHEN title IS NULL OR title='' THEN ? ELSE sort_title END, "
                    "year=CASE WHEN year>0 THEN year ELSE ? END, overview=COALESCE(NULLIF(overview,''), ?), "
                    "runtime=CASE WHEN runtime>0 THEN runtime ELSE ? END, rating=CASE WHEN rating>0 THEN rating ELSE ? END, "
                    "genres=COALESCE(NULLIF(genres,''), ?), meta_state=? WHERE id=?",
                    {tmdbId, title, sortKey(title), year, m.value("overview").toString(), m.value("runtime").toInt(),
                     m.value("vote_average").toDouble(), genres, MetaDone, id});
            } else if (r.value("locked").toBool()
                       || !NfoReader::read(NfoReader::findMovieNfo(r.value("path").toString())).valid) {
                // A refresh takes TMDB's data, but an .nfo beside the film still wins.
                m_db.write("UPDATE items SET title=COALESCE(NULLIF(?,''), title), "
                           "sort_title=CASE WHEN ?='' THEN sort_title ELSE ? END, year=CASE WHEN ?>0 THEN ? ELSE year END, "
                           "overview=COALESCE(NULLIF(?,''), overview), runtime=CASE WHEN ?>0 THEN ? ELSE runtime END, rating=?, "
                           "genres=COALESCE(NULLIF(?,''), genres) WHERE id=?",
                           {title, title, sortKey(title), year, year, m.value("overview").toString(), m.value("runtime").toInt(),
                            m.value("runtime").toInt(), m.value("vote_average").toDouble(), genres, id});
            }
            if (const QString directors = creditNames(m, false); !directors.isEmpty())
                m_db.write("UPDATE items SET directors=? WHERE id=?", {directors, id});
            const QString poster = m.value("poster_path").toString();
            if (!(r.value("art_locked").toInt() & 1)
                && wantsTmdbImage(r.value("poster").toString(), r.value("poster_path").toString(), poster))
                setTmdbImage("items", id, "poster", poster, "w342");
            applyExtras("items", id, m, refresh);
            m_db.writeQuiet("UPDATE items SET refreshed_at=? WHERE id=?", {QDateTime::currentSecsSinceEpoch(), id});
            if (refresh)
                scheduleChanged();
        }
        metaTaskDone();
    });
}

void Library::fetchShow(int showId, int tmdbId, bool refresh)
{
    ++m_metaPending;
    m_tmdb.tv(tmdbId, [this, showId, tmdbId, refresh](bool ok, const QJsonObject &t) {
        const QVariantMap r = m_db.row("SELECT dir, locked, poster, poster_path, art_locked FROM shows WHERE id=?", {showId});
        if (ok && !r.isEmpty()) {
            const QString title = t.value("name").toString();
            const QString genres = genreNames(t.value("genres").toArray()).join(", ");
            if (!refresh) {
                m_db.write("UPDATE shows SET tmdb_id=?, title=COALESCE(NULLIF(title,''), ?), "
                           "sort_title=CASE WHEN title IS NULL OR title='' THEN ? ELSE sort_title END, "
                           "year=CASE WHEN year>0 THEN year ELSE ? END, overview=COALESCE(NULLIF(overview,''), ?), "
                           "rating=CASE WHEN rating>0 THEN rating ELSE ? END, genres=COALESCE(NULLIF(genres,''), ?), "
                           "meta_state=? WHERE id=?",
                           {tmdbId, title, sortKey(title), yearOf(t.value("first_air_date").toString()).toInt(),
                            t.value("overview").toString(), t.value("vote_average").toDouble(), genres, MetaDone, showId});
            } else if (r.value("locked").toBool() || !NfoReader::read(NfoReader::findShowNfo(r.value("dir").toString())).valid) {
                m_db.write("UPDATE shows SET title=COALESCE(NULLIF(?,''), title), "
                           "sort_title=CASE WHEN ?='' THEN sort_title ELSE ? END, overview=COALESCE(NULLIF(?,''), overview), "
                           "rating=?, genres=COALESCE(NULLIF(?,''), genres) WHERE id=?",
                           {title, title, sortKey(title), t.value("overview").toString(), t.value("vote_average").toDouble(),
                            genres, showId});
            }
            if (const QString creators = creditNames(t, true); !creators.isEmpty())
                m_db.write("UPDATE shows SET creators=? WHERE id=?", {creators, showId});
            const QString poster = t.value("poster_path").toString();
            if (!(r.value("art_locked").toInt() & 1)
                && wantsTmdbImage(r.value("poster").toString(), r.value("poster_path").toString(), poster))
                setTmdbImage("shows", showId, "poster", poster, "w342");
            applyExtras("shows", showId, t, refresh);
            m_db.writeQuiet("UPDATE shows SET refreshed_at=?, ongoing=? WHERE id=?",
                            {QDateTime::currentSecsSinceEpoch(), isOngoing(t), showId});
            fetchSeasons(showId, tmdbId, refresh);
            if (refresh)
                scheduleChanged();
        }
        metaTaskDone();
    });
}

void Library::fetchSeasons(int showId, int tmdbId, bool refresh)
{
    // First lookup: seasons with episodes still waiting. Refresh: every season on disk.
    const QVariantList seasons
        = m_db.rows(refresh ? "SELECT DISTINCT season FROM items WHERE show_id=? AND missing=0 AND season>0"
                            : "SELECT DISTINCT season FROM items WHERE show_id=? AND missing=0 AND meta_state=0",
                    {showId});
    for (const QVariant &v : seasons) {
        const int season = v.toMap().value("season").toInt();
        ++m_metaPending;
        m_tmdb.season(tmdbId, season, [this, showId, season, refresh](bool ok, const QJsonObject &js) {
            if (ok)
                applySeason(showId, season, js, refresh);
            // Unknown to TMDB (e.g. specials numbering): do not retry on every launch.
            else if (!refresh)
                m_db.write("UPDATE items SET meta_state=? WHERE show_id=? AND season=? AND meta_state=0",
                           {MetaUnmatched, showId, season});
            metaTaskDone();
        });
    }
}

void Library::applySeason(int showId, int season, const QJsonObject &js, bool refresh)
{
    const QVariantMap stored = m_db.row("SELECT poster, poster_path FROM seasons WHERE show_id=? AND season=?", {showId, season});
    // Upsert, not OR REPLACE: that would delete poster_path, the only way to refetch a missing poster.
    m_db.write("INSERT INTO seasons(show_id, season, title, overview) VALUES(?,?,?,?) "
               "ON CONFLICT(show_id, season) DO UPDATE SET title=excluded.title, overview=excluded.overview",
               {showId, season, js.value("name").toString(), js.value("overview").toString()});
    QHash<int, QJsonObject> byNumber;
    const QJsonArray episodes = js.value("episodes").toArray();
    for (const auto &e : episodes)
        byNumber.insert(e.toObject().value("episode_number").toInt(), e.toObject());

    const QVariantList eps = m_db.rows(QStringLiteral("SELECT id, path, episode, still, still_path FROM items "
                                                      "WHERE show_id=? AND season=? AND ")
                                           + (refresh ? "missing=0" : "meta_state=0"),
                                       {showId, season});
    m_db.transaction();
    for (const QVariant &ev : eps) {
        const QVariantMap e = ev.toMap();
        const int id = e.value("id").toInt();
        const auto it = byNumber.constFind(e.value("episode").toInt());
        if (it == byNumber.constEnd()) {
            if (!refresh)
                m_db.write("UPDATE items SET meta_state=? WHERE id=?", {MetaUnmatched, id});
            continue;
        }
        const QJsonObject &je = *it;
        const QString airDate = je.value("air_date").toString();
        if (!refresh)
            m_db.write("UPDATE items SET title=COALESCE(NULLIF(title,''), ?), overview=COALESCE(NULLIF(overview,''), ?), "
                       "air_date=?, year=?, runtime=CASE WHEN runtime>0 THEN runtime ELSE ? END, "
                       "rating=CASE WHEN rating>0 THEN rating ELSE ? END, tmdb_id=?, meta_state=? WHERE id=?",
                       {je.value("name").toString(), je.value("overview").toString(), airDate, yearOf(airDate).toInt(),
                        je.value("runtime").toInt(), je.value("vote_average").toDouble(), je.value("id").toInt(), MetaDone, id});
        else if (!NfoReader::read(NfoReader::findEpisodeNfo(e.value("path").toString())).valid)
            m_db.write("UPDATE items SET title=COALESCE(NULLIF(?,''), title), overview=COALESCE(NULLIF(?,''), overview), "
                       "air_date=?, runtime=CASE WHEN ?>0 THEN ? ELSE runtime END, rating=?, tmdb_id=?, meta_state=? "
                       "WHERE id=?",
                       {je.value("name").toString(), je.value("overview").toString(), airDate, je.value("runtime").toInt(),
                        je.value("runtime").toInt(), je.value("vote_average").toDouble(), je.value("id").toInt(), MetaDone, id});
        const QString still = je.value("still_path").toString();
        if (wantsTmdbImage(e.value("still").toString(), e.value("still_path").toString(), still))
            setTmdbImage("items", id, "still", still, "w780");
    }
    if (!commitOrReport())
        return;
    const QString poster = js.value("poster_path").toString();
    if (!poster.isEmpty() && (poster != stored.value("poster_path").toString() || stored.value("poster").toString().isEmpty()))
        setSeasonPoster(showId, season, poster);
    if (refresh)
        scheduleChanged();
}

namespace {
// Hand-picked artwork and locked matches stay.
constexpr char kResetMovieSql[]
    = "UPDATE items SET title=NULL, overview=NULL, genres=NULL, rating=0, "
      "poster=CASE WHEN art_locked&1 THEN poster ELSE NULL END, fanart=CASE WHEN art_locked&2 THEN fanart ELSE NULL END, "
      "fanart_path=CASE WHEN art_locked&2 THEN fanart_path ELSE NULL END, logo=NULL, trailer=NULL, extras=0, "
      "runtime=0, year=0, meta_state=0, tmdb_id=CASE WHEN locked=1 THEN tmdb_id ELSE 0 END ";
constexpr char kResetShowSql[]
    = "UPDATE shows SET title=NULL, overview=NULL, genres=NULL, rating=0, year=0, "
      "poster=CASE WHEN art_locked&1 THEN poster ELSE NULL END, fanart=CASE WHEN art_locked&2 THEN fanart ELSE NULL END, "
      "fanart_path=CASE WHEN art_locked&2 THEN fanart_path ELSE NULL END, logo=NULL, trailer=NULL, extras=0, "
      "meta_state=0, tmdb_id=CASE WHEN locked=1 THEN tmdb_id ELSE 0 END ";
constexpr char kResetEpisodesSql[] = "UPDATE items SET title=NULL, overview=NULL, still=NULL, rating=0, runtime=0, meta_state=0 ";
} // namespace

void Library::refreshMetadata(const QString &type, int id)
{
    if (type == "movie") {
        m_db.write(QLatin1String(kResetMovieSql) + "WHERE id=?", {id});
        processMovie(id);
    } else {
        const int showId = showIdOf(type, id);
        m_db.write(QLatin1String(kResetShowSql) + "WHERE id=?", {showId});
        m_db.write(QLatin1String(kResetEpisodesSql) + "WHERE show_id=?", {showId});
        m_db.write("DELETE FROM seasons WHERE show_id=?", {showId});
        processShow(showId);
    }
    scheduleMetaStatus();
    scheduleChanged();
}

// Movies are in items, shows in shows.
QPair<QString, int> Library::artTarget(const QString &type, int id)
{
    if (type == QLatin1String("movie"))
        return {"items", id};
    return {"shows", showIdOf(type, id)};
}

void Library::cancelArtworkOptions()
{
    ++m_artworkGeneration;
    // The picker is gone: don't download the rest.
    m_previews.dropQueued();
}

QString Library::previewFor(const QString &thumbUrl) const
{
    const QString local = m_previews.localPathFor(thumbUrl);
    return !thumbUrl.isEmpty() && QFileInfo(local).size() > 0 ? QUrl::fromLocalFile(local).toString() : QString();
}

void Library::artworkOptions(const QString &type, int id)
{
    const int generation = ++m_artworkGeneration;
    // Not a structured binding: lambdas below capture these (clang < 16 can't).
    const auto target = artTarget(type, id);
    const QString table = target.first;
    const int row = target.second;
    const int tmdbId = m_db.scalar(QStringLiteral("SELECT tmdb_id FROM %1 WHERE id=?").arg(table), {row}).toInt();
    if (tmdbId <= 0 || !m_tmdb.isConfigured()) {
        emit artworkOptionsReady({{"error", tr("Identify this title first to choose its artwork.")}});
        return;
    }
    const QVariantMap cur
        = m_db.row(QStringLiteral("SELECT poster, fanart, fanart_path, art_locked FROM %1 WHERE id=?").arg(table), {row});
    m_tmdb.images(table == "shows", tmdbId, [this, cur, generation](bool ok, const QJsonObject &json) {
        if (generation != m_artworkGeneration)
            return;
        if (!ok) {
            emit artworkOptionsReady({{"error", tr("Couldn't load artwork from TMDB.")}});
            return;
        }
        auto list = [](const QJsonArray &arr, const char *thumbSize) {
            QVariantList out;
            for (const auto &v : arr) {
                const QJsonObject o = v.toObject();
                const QString path = o.value("file_path").toString();
                if (path.isEmpty())
                    continue;
                out.append(QVariantMap{{"path", path},
                                       {"thumb", TmdbClient::imageUrl(path, thumbSize)},
                                       {"lang", o.value("iso_639_1").toString()},
                                       {"width", o.value("width").toInt()},
                                       {"height", o.value("height").toInt()}});
                if (out.size() >= 60)
                    break;
            }
            return out;
        };
        const QVariantList posters = list(json.value("posters").toArray(), "w185");
        const QVariantList backdrops = list(json.value("backdrops").toArray(), "w300");
        // "none" when cleared by hand; the TMDB path when it matches the cache; else "" (e.g. a local poster.jpg).
        auto current = [this](const QVariantList &opts, const QString &file, bool none, const QStringList &sizes,
                              const QString &knownPath = {}) -> QString {
            if (none && file.isEmpty())
                return QStringLiteral("none");
            if (!knownPath.isEmpty() && !file.isEmpty())
                return knownPath;
            for (const QVariant &v : opts) {
                const QString path = v.toMap().value("path").toString();
                for (const QString &size : sizes)
                    if (m_images.localPathFor(TmdbClient::imageUrl(path, size)) == file)
                        return path;
            }
            return {};
        };
        const int locked = cur.value("art_locked").toInt();
        emit artworkOptionsReady(
            {{"posters", posters},
             {"backdrops", backdrops},
             {"currentPoster", current(posters, cur.value("poster").toString(), locked & 1, {"w342", "w500"})},
             {"currentBackdrop",
              current(backdrops, cur.value("fanart").toString(), locked & 2, {"w1280", "original"},
                      cur.value("fanart_path").toString())}});
        // Thumbnails download four at a time, in display order.
        for (const QVariantList &list : {posters, backdrops}) {
            for (const QVariant &v : list) {
                const QString thumb = v.toMap().value("thumb").toString();
                m_previews.fetch(thumb, [this, thumb, generation](const QString &local) {
                    if (generation != m_artworkGeneration)
                        return;
                    emit artworkPreviewReady(thumb, local.isEmpty() ? thumb : QUrl::fromLocalFile(local).toString());
                });
            }
        }
    });
}

void Library::setArtwork(const QString &type, int id, const QString &kind, const QString &path)
{
    // Not a structured binding: lambdas below capture these (clang < 16 can't).
    const auto target = artTarget(type, id);
    const QString table = target.first;
    const int row = target.second;
    const bool poster = kind == "poster";
    if (path.isEmpty()) {
        // "None" stays none across metadata refreshes.
        m_db.write(QStringLiteral("UPDATE %1 SET %2='', art_locked=art_locked|%3 WHERE id=?")
                       .arg(table, poster ? "poster" : "fanart")
                       .arg(poster ? 1 : 2),
                   {row});
        if (!poster)
            m_db.write(QStringLiteral("UPDATE %1 SET fanart_path=NULL WHERE id=?").arg(table), {row});
        scheduleChanged();
        return;
    }
    const QString url = TmdbClient::imageUrl(path, poster ? QStringLiteral("w500") : backdropSize());
    m_images.fetch(url, [this, table, row, poster, path](const QString &local) {
        if (local.isEmpty())
            return;
        m_db.write(QStringLiteral("UPDATE %1 SET %2=?, art_locked=art_locked|%3 WHERE id=?")
                       .arg(table, poster ? "poster" : "fanart")
                       .arg(poster ? 1 : 2),
                   {local, row});
        m_db.write(QStringLiteral("UPDATE %1 SET %2=? WHERE id=?").arg(table, poster ? "poster_path" : "fanart_path"),
                   {path, row});
        scheduleChanged();
    });
}

void Library::resetArtwork(const QString &type, int id)
{
    // Not a structured binding: lambdas below capture these (clang < 16 can't).
    const auto target = artTarget(type, id);
    const QString table = target.first;
    const int row = target.second;
    m_db.write(QStringLiteral("UPDATE %1 SET art_locked=0, poster=NULL, fanart=NULL, fanart_path=NULL WHERE id=?").arg(table),
               {row});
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
            return;
        set(status == 200 ? "valid" : (status == 401 || status == 403 || status == 404) ? "invalid" : "offline");
        if (status == 200 && retryUnmatched) {
            // A working key retries unmatched titles.
            m_tmdb.setApiKey(m_settings->effectiveTmdbKey());
            identifyUnmatched();
        }
    });
}

int Library::unmatchedCount()
{
    return m_db
        .scalar("SELECT (SELECT COUNT(*) FROM items WHERE kind='movie' AND missing=0 AND meta_state=2 AND locked=0) + "
                "(SELECT COUNT(*) FROM shows WHERE meta_state=2 AND locked=0 "
                " AND id IN (SELECT show_id FROM items WHERE missing=0))")
        .toInt();
}

void Library::identifyUnmatched()
{
    m_db.write("UPDATE items SET meta_state=0 WHERE kind='movie' AND meta_state=2 AND locked=0");
    m_db.write("UPDATE items SET meta_state=0 WHERE kind='episode' AND show_id IN "
               "(SELECT id FROM shows WHERE meta_state=2 AND locked=0)");
    m_db.write("UPDATE shows SET meta_state=0 WHERE meta_state=2 AND locked=0");
    startMetadata();
    scheduleChanged();
}

void Library::reidentifyAll()
{
    // One reset and one pass for the whole library, not one per title.
    const QString shows = QStringLiteral("(SELECT DISTINCT show_id FROM items WHERE kind='episode' AND missing=0)");
    m_db.transaction();
    m_db.write(QLatin1String(kResetMovieSql) + "WHERE kind='movie' AND missing=0");
    m_db.write(QLatin1String(kResetShowSql) + "WHERE id IN " + shows);
    m_db.write(QLatin1String(kResetEpisodesSql) + "WHERE show_id IN " + shows);
    m_db.write("DELETE FROM seasons WHERE show_id IN " + shows);
    if (!commitOrReport())
        return;
    startMetadata();
    scheduleChanged();
}

void Library::updateDetails()
{
    if (!m_tmdb.isConfigured() || m_tmdbKeyStatus != QLatin1String("valid") || m_detailsRunning)
        return;
    // Titles already being looked up would be asked for twice; go once they are done.
    if (m_metaPending > 0 || m_localLookup) {
        m_detailsAgain = true;
        return;
    }
    m_detailsRunning = true;
    const QVariantList movies
        = m_db.rows("SELECT id, tmdb_id FROM items WHERE kind='movie' AND missing=0 AND tmdb_id>0 AND meta_state=?", {MetaDone});
    const QVariantList shows = m_db.rows("SELECT id, tmdb_id FROM shows WHERE tmdb_id>0 AND meta_state=? "
                                         "AND id IN (SELECT show_id FROM items WHERE missing=0)",
                                         {MetaDone});
    for (const QVariant &v : movies)
        fetchMovie(v.toMap().value("id").toInt(), v.toMap().value("tmdb_id").toInt(), true);
    for (const QVariant &v : shows)
        fetchShow(v.toMap().value("id").toInt(), v.toMap().value("tmdb_id").toInt(), true);
    // Nothing to fetch: no lookup will end the run.
    if (m_metaPending == 0)
        m_detailsRunning = false;
}

QStringList Library::sourceNames(const QString &type, int id)
{
    QStringList raw;
    auto addFolder = [&](const QString &dir) {
        if (!dir.isEmpty() && !isLibraryRoot(dir))
            raw << QFileInfo(dir).fileName();
    };
    if (type == "movie") {
        const QFileInfo fi(m_db.scalar("SELECT path FROM items WHERE id=?", {id}).toString());
        raw << (fi.isDir() ? fi.fileName() : fi.completeBaseName());
        if (!fi.isDir())
            addFolder(fi.absolutePath());
    } else {
        const int showId = showIdOf(type, id);
        addFolder(m_db.scalar("SELECT dir FROM shows WHERE id=?", {showId}).toString());
        const QFileInfo ep(
            m_db.scalar("SELECT path FROM items WHERE show_id=? AND missing=0 ORDER BY season, episode LIMIT 1", {showId})
                .toString());
        if (!ep.fileName().isEmpty())
            raw << ep.completeBaseName();
        raw << m_db.scalar("SELECT guess_title FROM shows WHERE id=?", {showId}).toString();
    }
    QStringList out;
    for (QString s : raw) {
        if (!s.contains(' ') || s.count('.') > 2)
            s.replace('.', ' ');
        s.replace('_', ' ');
        s = s.simplified();
        if (!s.isEmpty() && !out.contains(s, Qt::CaseInsensitive))
            out << s;
    }
    return out;
}

void Library::identifySearch(const QString &type, const QString &query, int year)
{
    // Tried in turn: as typed, without the year (a wrong year hides the match), then cleaned of release tags, with and without the year.
    QList<QPair<QString, int>> queries;
    auto add = [&queries](const QString &t, int y) { addQuery(queries, t, y, 1); };
    if (year > 0)
        add(query, year);
    add(query, 0);
    const ParsedName cleaned = FilenameParser::parse(query);
    if (cleaned.year > 0)
        add(cleaned.title, cleaned.year);
    add(cleaned.title, 0);
    m_directorAsked.clear();
    runIdentifySearch(type == "movie" ? "movie" : "tv", queries, ++m_identifyGeneration);
}

void Library::loadGenreNames(const QString &kind, const std::function<void()> &then)
{
    m_tmdb.genres(kind == QLatin1String("tv"), [this, kind, then](bool ok, const QJsonObject &json) {
        if (ok) {
            QHash<int, QString> names;
            for (const auto &g : json.value("genres").toArray())
                names.insert(g.toObject().value("id").toInt(), g.toObject().value("name").toString());
            m_genreNames.insert(kind, names);
        }
        then();
    });
}

void Library::loadIdentifyDirector(int tmdbId)
{
    if (tmdbId <= 0 || m_directorAsked.contains(tmdbId))
        return;
    m_directorAsked.insert(tmdbId);
    const bool tv = m_identifyKind == QLatin1String("tv");
    const int generation = m_identifyGeneration;
    // A film's director is in its credits; a series has creators, in its details.
    m_tmdb.get(tv ? QStringLiteral("/tv/%1").arg(tmdbId) : QStringLiteral("/movie/%1/credits").arg(tmdbId), {},
               [this, tmdbId, tv, generation](bool ok, const QJsonObject &json) {
                   if (!ok || generation != m_identifyGeneration)
                       return;
                   QStringList names;
                   if (tv) {
                       for (const auto &c : json.value("created_by").toArray())
                           names << c.toObject().value("name").toString();
                   } else {
                       for (const auto &c : json.value("crew").toArray()) {
                           const QJsonObject o = c.toObject();
                           if (o.value("job").toString() == QLatin1String("Director")
                               && !names.contains(o.value("name").toString()))
                               names << o.value("name").toString();
                       }
                   }
                   names.removeAll(QString());
                   if (!names.isEmpty())
                       emit identifyDirector(tmdbId, names.mid(0, 2).join(QStringLiteral(", ")));
               });
}

void Library::cancelIdentifySearch()
{
    ++m_identifyGeneration;
}

void Library::runIdentifySearch(const QString &kind, QList<QPair<QString, int>> queries, int generation)
{
    if (queries.isEmpty()) {
        emit identifyResults({});
        return;
    }
    const auto [query, year] = queries.takeFirst();
    const bool tv = kind == "tv";
    auto handle = [this, kind, tv, queries, generation](bool ok, const QJsonObject &json) {
        if (generation != m_identifyGeneration)
            return;
        auto finish = [this, kind, tv, queries, generation, ok, json]() {
            if (generation != m_identifyGeneration)
                return;
            const QHash<int, QString> names = m_genreNames.value(kind);
            QVariantList out;
            if (ok) {
                const QJsonArray results = json.value("results").toArray();
                for (const auto &v : results) {
                    const QJsonObject r = v.toObject();
                    QStringList genres;
                    for (const auto &g : r.value("genre_ids").toArray())
                        if (names.contains(g.toInt()))
                            genres << names.value(g.toInt());
                    out.append(QVariantMap{
                        {"tmdbId", r.value("id").toInt()},
                        {"title", r.value(tv ? "name" : "title").toString()},
                        {"year", yearOf(r.value(tv ? "first_air_date" : "release_date").toString())},
                        {"overview", r.value("overview").toString()},
                        {"poster", TmdbClient::imageUrl(r.value("poster_path").toString(), "w185")},
                        {"rating", r.value("vote_average").toDouble()},
                        {"genres", genres.join(QStringLiteral(", "))},
                    });
                    if (out.size() >= 12)
                        break;
                }
            }
            if (ok && out.isEmpty() && !queries.isEmpty()) {
                runIdentifySearch(kind, queries, generation);
                return;
            }
            m_identifyKind = kind;
            emit identifyResults(out);
            // The search answer has no director: the first rows ask for theirs now, the rest when the page reaches them.
            for (int i = 0; i < out.size() && i < 6; ++i)
                loadIdentifyDirector(out.at(i).toMap().value("tmdbId").toInt());
        };
        // Results name their genres by number: the list comes first, once. Without it the rows simply show no genres.
        if (ok && !json.value("results").toArray().isEmpty() && !m_genreNames.contains(kind))
            loadGenreNames(kind, finish);
        else
            finish();
    };
    if (tv)
        m_tmdb.searchTv(query, year, handle);
    else
        m_tmdb.searchMovie(query, year, handle);
}

void Library::applyMatch(const QString &type, int id, int tmdbId)
{
    if (type == "movie") {
        const QList<int> parts = filmParts(id);
        for (const int pid : parts) {
            m_db.write("UPDATE items SET tmdb_id=?, locked=1 WHERE id=?", {tmdbId, pid});
            if (pid != id)
                refreshMetadata("movie", pid);
        }
    } else {
        const int showId = showIdOf(type, id);
        m_db.write("UPDATE shows SET tmdb_id=?, locked=1 WHERE id=?", {tmdbId, showId});
        id = showId;
    }
    refreshMetadata(type == "movie" ? "movie" : "show", id);
}

QVariantList Library::convertToMovies(int showId, int tmdbId)
{
    // Each file becomes a movie, keeps its watch state and favorite, and stays a movie on rescans (kind_lock).
    const QVariantMap show = m_db.row("SELECT favorite, hidden FROM shows WHERE id=?", {showId});
    QVariantList ids;
    m_db.transaction();
    for (const QVariant &v : m_db.rows("SELECT id, path FROM items WHERE show_id=?", {showId})) {
        const QVariantMap r = v.toMap();
        const QFileInfo fi(r.value("path").toString());
        ParsedName p = FilenameParser::parse(fi.fileName());
        const ParsedName folder = FilenameParser::parse(QFileInfo(fi.absolutePath()).fileName());
        if (folder.year > 0 && (p.year == 0 || p.year == folder.year)) {
            p.title = folder.title;
            p.year = folder.year;
        }
        m_db.write("UPDATE items SET kind='movie', kind_lock='movie', show_id=0, season=0, episode=0, episode_end=-1, "
                   "guess_title=?, guess_year=?, sort_title=?, title=NULL, overview=NULL, still=NULL, poster=NULL, fanart=NULL, "
                   "fanart_path=NULL, logo=NULL, trailer=NULL, extras=0, genres=NULL, rating=0, runtime=0, year=0, "
                   "tmdb_id=?, locked=?, meta_state=0, category='', favorite=?, hidden=? WHERE id=?",
                   {p.title, p.year, sortKey(p.title), tmdbId, tmdbId > 0, show.value("favorite").toBool(),
                    show.value("hidden").toBool(), r.value("id")});
        ids.append(r.value("id"));
    }
    m_db.write("DELETE FROM seasons WHERE show_id=?", {showId});
    m_db.write("DELETE FROM shows WHERE id=?", {showId});
    if (!commitOrReport())
        return {};
    for (const QVariant &id : std::as_const(ids))
        processMovie(id.toInt());
    scheduleMetaStatus();
    scheduleChanged();
    return ids;
}

QList<QVariantMap> Library::moviesIn(const QString &dir)
{
    QList<QVariantMap> files;
    for (const QVariant &v : m_db.rows("SELECT * FROM items WHERE kind='movie' AND missing=0"))
        if (QDir::cleanPath(QFileInfo(v.toMap().value("path").toString()).absolutePath()) == dir)
            files.append(v.toMap());
    std::sort(files.begin(), files.end(), [](const QVariantMap &a, const QVariantMap &b) {
        return QString::compare(QFileInfo(a.value("path").toString()).fileName(),
                                QFileInfo(b.value("path").toString()).fileName(), Qt::CaseInsensitive)
            < 0;
    });
    return files;
}

// From the name (S01E02, "Episode 2"); else the next free number in season 1.
QList<QPair<int, int>> Library::episodeNumbers(const QList<QVariantMap> &files)
{
    QSet<int> taken; // season * 10000 + episode
    QList<ParsedName> names;
    for (const QVariantMap &f : files) {
        names.append(FilenameParser::parse(QFileInfo(f.value("path").toString()).fileName()));
        if (const ParsedName &p = names.last(); p.isEpisode() && p.episode > 0)
            taken.insert(qMax(1, p.season) * 10000 + p.episode);
    }
    QList<QPair<int, int>> out;
    int next = 1;
    for (const ParsedName &p : std::as_const(names)) {
        if (p.isEpisode() && p.episode > 0) {
            out.append({qMax(1, p.season), p.episode});
            continue;
        }
        while (taken.contains(10000 + next))
            ++next;
        taken.insert(10000 + next);
        out.append({1, next});
    }
    return out;
}

int Library::convertToShow(int movieId, int tmdbId)
{
    const QVariantMap movie = m_db.row("SELECT * FROM items WHERE id=? AND kind='movie'", {movieId});
    if (movie.isEmpty())
        return 0;
    const QFileInfo fi(movie.value("path").toString());
    const QString dir = QDir::cleanPath(fi.absolutePath());
    const bool atRoot = isLibraryRoot(dir);

    // Its episodes: the movies in its folder, but not a library folder's top level (unrelated films).
    const QList<QVariantMap> files = atRoot ? QList<QVariantMap>{movie} : moviesIn(dir);

    // Named after its folder, or the movie at the top level.
    const ParsedName folder = FilenameParser::parse(QFileInfo(dir).fileName());
    const QString title = atRoot || folder.title.isEmpty() ? movie.value("guess_title").toString() : folder.title;
    const int year = atRoot ? movie.value("guess_year").toInt() : folder.year;
    const QString key = atRoot ? dir + QLatin1Char('#') + FilenameParser::normalized(title) : dir;
    bool favorite = false, hidden = !files.isEmpty();
    for (const QVariantMap &f : std::as_const(files)) {
        favorite |= f.value("favorite").toBool();
        hidden &= f.value("hidden").toBool();
    }

    m_db.transaction();
    int showId = m_db.scalar("SELECT id FROM shows WHERE key=?", {key}).toInt();
    if (!showId)
        showId = m_db.write("INSERT INTO shows(key, dir, guess_title, guess_year, sort_title, added_at) VALUES(?,?,?,?,?,?)",
                            {key, atRoot ? QString() : dir, title, year, sortKey(title), movie.value("added_at")})
                     .toInt();
    m_db.write("UPDATE shows SET tmdb_id=?, locked=?, meta_state=0, favorite=?, hidden=? WHERE id=?",
               {tmdbId, tmdbId > 0, favorite, hidden, showId});
    const QList<QPair<int, int>> numbers = episodeNumbers(files);
    for (qsizetype i = 0; i < files.size(); ++i) {
        const QVariantMap &f = files.at(i);
        const auto [season, episode] = numbers.at(i);
        m_db.write("UPDATE items SET kind='episode', kind_lock='episode', show_id=?, season=?, episode=?, episode_end=-1, "
                   "part=0, title=NULL, overview=NULL, still=NULL, poster=NULL, fanart=NULL, fanart_path=NULL, logo=NULL, "
                   "trailer=NULL, extras=0, genres=NULL, rating=0, runtime=0, year=0, tmdb_id=0, locked=0, meta_state=0, "
                   "category='', favorite=0, hidden=0 WHERE id=?",
                   {showId, season, episode, f.value("id")});
    }
    if (!commitOrReport())
        return 0;
    processShow(showId);
    scheduleMetaStatus();
    scheduleChanged();
    return showId;
}

void Library::setManualTitle(const QString &type, int id, const QString &title, int year)
{
    const QString t = title.trimmed();
    if (t.isEmpty())
        return;
    if (type == "movie") {
        m_db.write("UPDATE items SET guess_title=?, guess_year=?, title=?, year=?, sort_title=?, locked=1, tmdb_id=0 "
                   "WHERE id IN ("
                       + partList(id) + ")",
                   {t, year, t, year, sortKey(t)});
    } else {
        const int showId = showIdOf(type, id);
        m_db.write("UPDATE shows SET guess_title=?, guess_year=?, title=?, year=?, sort_title=?, locked=1, tmdb_id=0 WHERE id=?",
                   {t, year, t, year, sortKey(t), showId});
    }
    scheduleChanged();
}
