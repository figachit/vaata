// Details for each title: local .nfo and images first, then TMDB (details and seasons).
#include "Library.h"
#include "LibraryInternal.h"

#include "AppSettings.h"
#include "DiscInfo.h"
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

// Counts titles still waiting (lookups include images and seasons).
QString Library::metadataStatus()
{
    const int left = m_db.scalar("SELECT (SELECT COUNT(*) FROM items WHERE kind='movie' AND missing=0 AND meta_state=0) + "
                                 "(SELECT COUNT(DISTINCT s.id) FROM shows s JOIN items i ON i.show_id=s.id "
                                 " WHERE i.missing=0 AND (s.meta_state=0 OR i.meta_state=0))")
                         .toInt();
    return left > 0 ? tr("Getting artwork and info: %1 left").arg(left) : tr("Getting artwork and info…");
}

void Library::metaTaskDone()
{
    if (--m_metaPending <= 0) {
        m_metaPending = 0;
        m_detailsRunning = false;
        setStatus(QString());
        nextQuality(); // a match may have made a file one of several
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
    scheduleBackgroundChanged();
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
    QString discTitle; // what the disc calls itself (DiscInfo)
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
    m.discTitle = DiscInfo::title(path);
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
        scheduleBackgroundChanged();
        if (m_metaPending == 0) {
            setStatus(QString());
            nextQuality(); // an .nfo may have named the movie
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
    scheduleBackgroundChanged();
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

    const LocalMeta files = locked ? LocalMeta() : local ? *local : movieFiles(path);
    if (!applyLocal("items", id, locked, files, tmdbId))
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
    // Only a name with no year or release tags can be a clip's: anything else is a film, or a part of one, however short. The
    // length says nothing about a part or a disc's folder either, and the user or an .nfo knows better.
    const bool check = !locked && !files.nfo.valid && !isDir && r.value("part").toInt() == 0 && looksLikeHomeVideo(r);
    const int year = r.value("guess_year").toInt();
    QString title = r.value("guess_title").toString();
    // A disc's own title comes after its file's name, or instead of it when that says nothing ("DISC1.iso").
    if (!locked && (isDir || path.endsWith(QLatin1String(".iso"), Qt::CaseInsensitive))) {
        raw.removeIf(DiscInfo::isGenericName);
        if (!files.discTitle.isEmpty())
            raw << files.discTitle;
        if (DiscInfo::isGenericName(title))
            title.clear();
    }
    searchFilm({id, locked, check ? path : QString(), matchQueries(title, year, raw), year, {}, 0});
}

bool Library::stillSearching(const FilmSearch &search)
{
    return m_db.scalar("SELECT COUNT(*) FROM items WHERE id=? AND kind='movie' AND meta_state=0 AND locked=? "
                       "AND COALESCE(tmdb_id,0)<=0",
                       {search.id, search.locked})
               .toInt()
        > 0;
}

void Library::searchFilm(const FilmSearch &search)
{
    const auto found = [this, search](int tmdbId) {
        if (tmdbId < 0 || !stillSearching(search))
            return; // no answer: the next scan tries again
        if (tmdbId == 0) {
            // Nothing of a film it was matched to before stays either.
            m_db.write("UPDATE items SET meta_state=?, length_check=?, logo_path=NULL, directors=NULL, "
                       "poster_path=CASE WHEN art_locked&1 THEN poster_path ELSE NULL END WHERE id=?",
                       {MetaUnmatched, search.rejected.isEmpty() ? LengthUnchecked : LengthTooShort, search.id});
            return;
        }
        ++m_metaPending;
        m_tmdb.movie(tmdbId, [this, search, tmdbId](bool ok, const QJsonObject &details) {
            if (!ok) {
                if (stillSearching(search))
                    applyMovie(search.id, tmdbId, false, details, false);
                metaTaskDone();
            } else if (search.file.isEmpty() || search.minutes > 0 || details.value("runtime").toInt() <= 0) {
                filmFound(search, tmdbId, details);
                metaTaskDone();
            } else {
                m_lengthJobs.append({search, tmdbId, details});
                nextLength();
            }
        });
    };
    searchChain(false, search.queries, search.year, found, search.rejected);
}

void Library::nextLength()
{
    if (m_readingLength || m_playing || m_lengthJobs.isEmpty())
        return;
    m_readingLength = true;
    const LengthCheckJob job = m_lengthJobs.takeFirst();
    QtConcurrent::run(&m_framePool, [file = job.search.file]() {
        return MediaProbe::duration(file);
    }).then(this, [this, job](double seconds) {
        FilmSearch search = job.search;
        search.minutes = seconds / 60;
        filmFound(search, job.tmdbId, job.details);
        m_readingLength = false;
        nextLength();
        metaTaskDone();
    });
}

void Library::filmFound(const FilmSearch &search, int tmdbId, const QJsonObject &details)
{
    if (!stillSearching(search))
        return;
    const int runtime = details.value("runtime").toInt();
    // A stand-in must fit: TMDB has many little known films of any name, often without a length.
    if (search.rejected.isEmpty() ? MatchScore::tooShort(search.minutes, runtime) : !MatchScore::fits(search.minutes, runtime)) {
        FilmSearch next = search;
        next.rejected.insert(tmdbId);
        searchFilm(next);
        return;
    }
    applyMovie(search.id, tmdbId, true, details, false);
    // A file that couldn't be read (its drive just went) is checked by a later scan.
    if (search.minutes != 0)
        m_db.write("UPDATE items SET length_check=? WHERE id=?", {LengthFits, search.id});
}

void Library::checkOldMatches(int afterId)
{
    if (m_checkingLengths || m_playing || m_tmdbKeyStatus != QLatin1String("valid"))
        return;
    const QVariantList rows
        = m_db.rows("SELECT id, path, guess_year, runtime FROM items WHERE kind='movie' AND missing=0 AND locked=0 "
                    "AND part=0 AND tmdb_id>0 AND runtime>0 AND meta_state=1 AND length_check=0 AND id>? "
                    "ORDER BY id LIMIT 20",
                    {afterId});
    if (rows.isEmpty())
        return;
    m_checkingLengths = true;
    QtConcurrent::run(&m_framePool, [rows]() {
        QList<QPair<int, LengthCheck>> out;
        for (const QVariant &v : rows) {
            const QVariantMap r = v.toMap();
            const QString path = r.value("path").toString();
            // As in processMovie: these are not checked.
            const bool skip
                = !looksLikeHomeVideo(r) || QFileInfo(path).isDir() || NfoReader::read(NfoReader::findMovieNfo(path)).valid;
            const double minutes = skip ? -1 : MediaProbe::duration(path) / 60;
            out.append({r.value("id").toInt(),
                        MatchScore::tooShort(minutes, r.value("runtime").toInt()) ? LengthTooShort
                            : minutes != 0                                        ? LengthFits
                                                                                  : LengthUnchecked});
        }
        return out;
    }).then(this, [this](const QList<QPair<int, LengthCheck>> &checked) {
        bool again = false;
        m_db.transaction();
        for (const auto &[id, length] : checked) {
            if (length == LengthTooShort) {
                // Its poster and director too: the film that takes its place may have none to put over them.
                m_db.write("UPDATE items SET directors=NULL, poster_path=CASE WHEN art_locked&1 THEN poster_path ELSE NULL END "
                           "WHERE id=? AND locked=0",
                           {id});
                m_db.write(QLatin1String(kResetMovieSql) + "WHERE id=? AND locked=0", {id});
                again = true;
            } else if (length == LengthFits) {
                m_db.writeQuiet("UPDATE items SET length_check=? WHERE id=?", {length, id});
            }
        }
        m_checkingLengths = false;
        if (!commitOrReport())
            return;
        if (again) {
            startMetadata();
            scheduleBackgroundChanged();
        }
        const int last = checked.last().first;
        QTimer::singleShot(200, this, [this, last]() { checkOldMatches(last); });
    });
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
            m_db.write("UPDATE items SET still=? WHERE id=? AND (art_locked&4)=0", {files.thumb, id});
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
        scheduleBackgroundChanged();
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

// Only the TMDB path is kept: the picture is downloaded when something shows it (image://art). Callers pass only rows whose
// picture is empty or a cached TMDB one (wantsTmdbImage), so forgetting that file never drops the user's own.
void Library::setTmdbImage(const QString &table, int id, const QString &column, const QString &tmdbPath)
{
    m_db.write("UPDATE " + table + " SET " + column + "=NULL, " + column + "_path=? WHERE id=?", {tmdbPath, id});
}

void Library::fetchMovie(int id, int tmdbId, bool refresh)
{
    ++m_metaPending;
    m_tmdb.movie(
        tmdbId,
        [this, id, tmdbId, refresh](bool ok, const QJsonObject &m) {
            applyMovie(id, tmdbId, ok, m, refresh);
            metaTaskDone();
        },
        refresh); // a refresh is asked for by an open page: ahead of the background lookups
}

void Library::applyMovie(int id, int tmdbId, bool ok, const QJsonObject &m, bool refresh)
{
    const QVariantMap r
        = m_db.row("SELECT path, locked, poster, poster_path, art_locked, refreshed_at FROM items WHERE id=?", {id});
    if (ok && !r.isEmpty()) {
        const QString title = m.value("title").toString();
        const int year = yearOf(m.value("release_date").toString()).toInt();
        const QString genres = genreNames(m.value("genres").toArray()).join(", ");
        if (!refresh) {
            m_db.write("UPDATE items SET tmdb_id=?, title=COALESCE(NULLIF(title,''), ?), "
                       "sort_title=CASE WHEN title IS NULL OR title='' THEN ? ELSE sort_title END, "
                       "year=CASE WHEN year>0 THEN year ELSE ? END, overview=COALESCE(NULLIF(overview,''), ?), "
                       "runtime=CASE WHEN runtime>0 THEN runtime ELSE ? END, rating=CASE WHEN rating>0 THEN rating ELSE ? END, "
                       "genres=COALESCE(NULLIF(genres,''), ?), meta_state=? WHERE id=?",
                       {tmdbId, title, sortKey(title), year, m.value("overview").toString(), m.value("runtime").toInt(),
                        m.value("vote_average").toDouble(), genres, MetaDone, id});
        } else if (r.value("locked").toBool() || !NfoReader::read(NfoReader::findMovieNfo(r.value("path").toString())).valid) {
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
            setTmdbImage("items", id, "poster", poster);
        applyExtras("items", id, m, refresh);
        m_db.writeQuiet("UPDATE items SET refreshed_at=? WHERE id=?", {QDateTime::currentSecsSinceEpoch(), id});
        if (refresh)
            scheduleBackgroundChanged();
        else
            joinMovie(id, r.value("refreshed_at").toLongLong() == 0);
    } else if (!refresh && tmdbNotFound(m)) {
        // An id TMDB doesn't know (from an NFO): left for Identify, not looked up on every scan.
        m_db.write("UPDATE items SET meta_state=? WHERE id=?", {MetaUnmatched, id});
    }
}

void Library::fetchShow(int showId, int tmdbId, bool refresh)
{
    ++m_metaPending;
    m_tmdb.tv(
        tmdbId,
        [this, showId, tmdbId, refresh](bool ok, const QJsonObject &t) {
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
                } else if (r.value("locked").toBool()
                           || !NfoReader::read(NfoReader::findShowNfo(r.value("dir").toString())).valid) {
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
                    setTmdbImage("shows", showId, "poster", poster);
                applyExtras("shows", showId, t, refresh);
                m_db.writeQuiet("UPDATE shows SET refreshed_at=?, ongoing=? WHERE id=?",
                                {QDateTime::currentSecsSinceEpoch(), isOngoing(t), showId});
                fetchSeasons(showId, tmdbId, refresh);
                if (refresh)
                    scheduleBackgroundChanged();
            } else if (!refresh && tmdbNotFound(t)) {
                m_db.write("UPDATE shows SET meta_state=? WHERE id=?", {MetaUnmatched, showId});
                m_db.write("UPDATE items SET meta_state=? WHERE show_id=? AND meta_state=0", {MetaUnmatched, showId});
            }
            metaTaskDone();
        },
        refresh);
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
        m_tmdb.season(
            tmdbId, season,
            [this, showId, season, refresh](bool ok, const QJsonObject &js) {
                if (ok)
                    applySeason(showId, season, js, refresh);
                // Unknown to TMDB (e.g. specials numbering): do not retry on every launch. No answer: the next scan tries again.
                else if (!refresh && tmdbNotFound(js))
                    m_db.write("UPDATE items SET meta_state=? WHERE show_id=? AND season=? AND meta_state=0",
                               {MetaUnmatched, showId, season});
                metaTaskDone();
            },
            refresh);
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

    const QVariantList eps = m_db.rows(QStringLiteral("SELECT id, path, episode, still, still_path, art_locked FROM items "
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
        if (!(e.value("art_locked").toInt() & 4)
            && wantsTmdbImage(e.value("still").toString(), e.value("still_path").toString(), still))
            setTmdbImage("items", id, "still", still);
    }
    if (!commitOrReport())
        return;
    const QString poster = js.value("poster_path").toString();
    if (!poster.isEmpty() && (poster != stored.value("poster_path").toString() || stored.value("poster").toString().isEmpty()))
        setSeasonPoster(showId, season, poster);
    if (refresh)
        scheduleChanged();
}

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
