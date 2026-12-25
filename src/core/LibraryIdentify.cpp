// Matching titles to TMDB: the searches, fixing a wrong match by hand, and turning a show's files into films or the reverse.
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

void Library::searchChain(bool tv, QList<QPair<QString, int>> queries, int knownYear, const std::function<void(int)> &done,
                          const QSet<int> &skip)
{
    if (queries.isEmpty()) {
        done(0);
        return;
    }
    const auto [title, year] = queries.takeFirst();
    ++m_metaPending;
    auto handle = [this, tv, queries, knownYear, done, skip, title = title, year = year](bool ok, const QJsonObject &json) {
        const QJsonArray results = json.value("results").toArray();
        if (!ok)
            done(-1);
        else if (const auto [match, sure] = bestMatch(results, title, knownYear > 0 ? knownYear : year, tv, skip);
                 sure >= MatchScore::kAccept)
            done(match.value("id").toInt());
        else
            searchChain(tv, queries, knownYear, done, skip);
        metaTaskDone();
    };
    if (tv)
        m_tmdb.searchTv(title, year, handle);
    else
        m_tmdb.searchMovie(title, year, handle);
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
        if (status == 200)
            checkOldMatches(); // a scan that ended before the key was known skipped it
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
    // Not what was set by hand without a match: kept in Other ("Not a film") or renamed, they keep their name and stay out of TMDB.
    const QString shows
        = QStringLiteral("(SELECT DISTINCT show_id FROM items WHERE kind='episode' AND missing=0 AND show_id NOT IN "
                         "(SELECT id FROM shows WHERE locked=1 AND tmdb_id=0))");
    m_db.transaction();
    m_db.write(QLatin1String(kResetMovieSql) + "WHERE kind='movie' AND missing=0 AND NOT (locked=1 AND tmdb_id<=0)");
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
    m_tmdb.genres(
        kind == QLatin1String("tv"),
        [this, kind, then](bool ok, const QJsonObject &json) {
            if (ok) {
                QHash<int, QString> names;
                const QJsonArray genres = json.value("genres").toArray();
                for (const auto &g : genres)
                    names.insert(g.toObject().value("id").toInt(), g.toObject().value("name").toString());
                m_genreNames.insert(kind, names);
            }
            then();
        },
        true);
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
                       const QJsonArray creators = json.value("created_by").toArray();
                       for (const auto &c : creators)
                           names << c.toObject().value("name").toString();
                   } else {
                       const QJsonArray crew = json.value("crew").toArray();
                       for (const auto &c : crew) {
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

// A search result's genres by name, as far as the names are known.
static QString genreText(const QJsonObject &result, const QHash<int, QString> &names)
{
    QStringList out;
    const QJsonArray ids = result.value("genre_ids").toArray();
    for (const auto &g : ids)
        if (names.contains(g.toInt()))
            out << names.value(g.toInt());
    return out.join(QStringLiteral(", "));
}

void Library::runIdentifySearch(const QString &kind, QList<QPair<QString, int>> queries, int generation)
{
    if (queries.isEmpty()) {
        emit identifyResults({}, false);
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
                    out.append(QVariantMap{
                        {"tmdbId", r.value("id").toInt()},
                        {"title", r.value(tv ? "name" : "title").toString()},
                        {"year", yearOf(r.value(tv ? "first_air_date" : "release_date").toString())},
                        {"overview", r.value("overview").toString()},
                        {"poster", TmdbClient::imageUrl(r.value("poster_path").toString(), "w185")},
                        {"rating", r.value("vote_average").toDouble()},
                        {"genres", genreText(r, names)},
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
            emit identifyResults(out, !ok);
            // The search answer has no director: the first rows ask for theirs now, the rest when the page reaches them.
            for (int i = 0; i < out.size() && i < 6; ++i)
                loadIdentifyDirector(out.at(i).toMap().value("tmdbId").toInt());
        };
        finish();
        // Results name their genres by number. The names are asked once, after the rows show: they fill in when they come.
        if (!ok || json.value("results").toArray().isEmpty() || m_genreNames.contains(kind))
            return;
        loadGenreNames(kind, [this, kind, json, generation]() {
            const QHash<int, QString> names = m_genreNames.value(kind);
            if (generation != m_identifyGeneration || names.isEmpty())
                return;
            QVariantMap genres;
            const QJsonArray results = json.value("results").toArray();
            for (const auto &v : results)
                genres.insert(QString::number(v.toObject().value("id").toInt()), genreText(v.toObject(), names));
            emit identifyGenres(genres);
        });
    };
    // Someone waits on the page: ahead of the background work.
    if (tv)
        m_tmdb.searchTv(query, year, handle, true);
    else
        m_tmdb.searchMovie(query, year, handle, true);
}

void Library::applyMatch(const QString &type, int id, int tmdbId)
{
    if (type == "movie" || type == "version") {
        QList<int> files = type == "movie" ? movieIds(id) : filmParts(id);
        if (type == "version" && m_db.scalar("SELECT tmdb_id FROM items WHERE id=?", {id}).toInt() != tmdbId)
            leaveMovie(id);
        files.removeOne(id);
        files.append(id);
        for (const int file : std::as_const(files)) {
            m_db.write("UPDATE items SET tmdb_id=?, locked=1 WHERE id=?", {tmdbId, file});
            if (file != id)
                refreshMetadata("movie", file);
        }
        refreshMetadata("movie", id);
        return;
    } else {
        const int showId = showIdOf(type, id);
        m_db.write("UPDATE shows SET tmdb_id=?, locked=1 WHERE id=?", {tmdbId, showId});
        id = showId;
    }
    refreshMetadata("show", id);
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
        m_db.write(
            "UPDATE items SET kind='movie', kind_lock='movie', show_id=0, season=0, episode=0, episode_end=-1, "
            "guess_title=?, guess_year=?, sort_title=?, title=NULL, overview=NULL, still=NULL, still_path=NULL, poster=NULL, "
            "poster_path=NULL, fanart=NULL, fanart_path=NULL, logo=NULL, logo_path=NULL, trailer=NULL, extras=0, genres=NULL, "
            "rating=0, runtime=0, year=0, "
            "tmdb_id=?, locked=?, meta_state=0, category='', favorite=?, hidden=? WHERE id=?",
            {p.title, p.year, sortKey(p.title), tmdbId, tmdbId > 0, show.value("favorite").toBool(),
             show.value("hidden").toBool(), r.value("id")});
        ids.append(r.value("id"));
    }
    m_db.write("DELETE FROM seasons WHERE show_id=?", {showId});
    m_db.write("DELETE FROM shows WHERE id=?", {showId});
    if (!commitOrReport())
        return {};
    dropOwnCopies(QStringLiteral("shows"), {showId});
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
                   "part=0, title=NULL, overview=NULL, still=NULL, still_path=NULL, poster=NULL, poster_path=NULL, fanart=NULL, "
                   "fanart_path=NULL, logo=NULL, logo_path=NULL, "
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

void Library::unmatchMovie(int id)
{
    // The file's own name, locked so rescans and "Identify unmatched" leave it, in Other, with nothing from TMDB left.
    const QFileInfo fi(m_db.scalar("SELECT path FROM items WHERE id=?", {id}).toString());
    const QString name = fi.isDir() ? fi.fileName() : fi.completeBaseName();
    if (name.isEmpty())
        return;
    m_db.write(
        "UPDATE items SET guess_title=?, guess_year=0, title=?, year=0, sort_title=?, locked=1, tmdb_id=0, "
        "meta_state=?, category='other', overview=NULL, poster=NULL, poster_path=NULL, fanart=NULL, fanart_path=NULL, "
        "logo=NULL, logo_path=NULL, still=NULL, still_path=NULL, trailer=NULL, extras=0, genres=NULL, directors=NULL, rating=0, "
        "runtime=0, art_locked=0 WHERE id IN ("
            + partList(id) + ")",
        {name, name, sortKey(name), MetaDone});
    scheduleChanged();
}

void Library::setManualTitle(const QString &type, int id, const QString &title, int year)
{
    const QString t = title.trimmed();
    if (t.isEmpty())
        return;
    if (type == "movie" || type == "version") {
        if (type == "version")
            leaveMovie(id);
        // The files of one movie stay together under a made-up id, which no code takes for a match: those are above 0.
        const QList<int> files = type == "movie" && movieOf(id) ? movieIds(id) : QList<int>();
        const int own = files.isEmpty() ? 0 : -*std::min_element(files.cbegin(), files.cend());
        m_db.write("UPDATE items SET guess_title=?, guess_year=?, title=?, year=?, sort_title=?, locked=1, tmdb_id=? "
                   "WHERE id IN ("
                       + titleIds(type, id) + ")",
                   {t, year, t, year, sortKey(t), own});
    } else {
        const int showId = showIdOf(type, id);
        m_db.write("UPDATE shows SET guess_title=?, guess_year=?, title=?, year=?, sort_title=?, locked=1, tmdb_id=0 WHERE id=?",
                   {t, year, t, year, sortKey(t), showId});
    }
    scheduleChanged();
}
