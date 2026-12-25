// Cards for the grids, the home row, search and a title's page.
#include "Library.h"
#include "LibraryInternal.h"
#include <QCollator>
#include <QRandomGenerator>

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
#include <QLocale>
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
#include <utility>

using namespace LibraryInternal;

namespace {
// The pictures set to None by the user (art_locked, with no file): 1 the cover, 2 the backdrop, 4 an episode's still. They
// show the plain placeholder, never a stand-in made from the other pictures or a video frame.
int noneOf(const QVariantMap &r)
{
    const int locked = r.value("art_locked").toInt();
    int none = 0;
    for (const auto &[bit, column] : {std::pair{1, "poster"}, std::pair{2, "fanart"}, std::pair{4, "still"}})
        if ((locked & bit) && r.value(column).toString().isEmpty())
            none |= bit;
    return none;
}

// A grid's collection: everything, the favorites, or a section (movies, shows, other).
bool matchesCollection(const QVariantMap &card, const QString &what)
{
    if (what == QLatin1String("all"))
        return true;
    if (what == QLatin1String("favorites"))
        return card.value("favorite").toBool();
    return card.value("section").toString() == what;
}
} // namespace

QVariantList Library::browseGrid(const QString &what, const QVariantMap &opts)
{
    QVariantList out;
    for (const QVariant &v : collect(what))
        if (passesOptions(v.toMap(), opts))
            out.append(v);
    // Favorites keep their place in the chosen order (Show → Favorites lists them alone).
    sortCards(out, opts.value("sort", "title").toString(), opts.value("reverse").toBool());
    return out;
}

CardList *Library::gridList(const QString &what, const QVariantMap &opts)
{
    // A cover on its way out may still read the old list, so it goes when the event loop is next idle.
    if (m_gridList)
        m_gridList->deleteLater();
    m_gridList = new CardList(browseGrid(what, opts), this);
    return m_gridList;
}

QVariantMap Library::gridCounts(const QVariantMap &optionsByCategory)
{
    QVariantMap out;
    for (auto it = optionsByCategory.cbegin(); it != optionsByCategory.cend(); ++it)
        out.insert(it.key(), 0);
    const QVariantList &cards = allCards(false);
    for (auto it = optionsByCategory.cbegin(); it != optionsByCategory.cend(); ++it) {
        const QVariantMap opts = it.value().toMap();
        int n = 0;
        for (const QVariant &v : cards) {
            const QVariantMap c = v.toMap();
            if (matchesCollection(c, it.key()) && passesOptions(c, opts))
                ++n;
        }
        out.insert(it.key(), n);
    }
    return out;
}

QVariantMap Library::gridFacets(const QString &what)
{
    QMap<QString, int> genres;
    QMap<int, int> decades;
    for (const QVariant &v : collect(what)) {
        const QVariantMap c = v.toMap();
        for (const QString &g : c.value("genres").toString().split(", ", Qt::SkipEmptyParts))
            ++genres[g.trimmed()];
        if (const int y = c.value("year").toInt(); y > 0)
            ++decades[y / 10 * 10];
    }
    QVariantList g, d;
    // A to Z (by the locale's rules), not by how many titles have it.
    QStringList names = genres.keys();
    QCollator collator;
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(names.begin(), names.end(), collator);
    for (const QString &name : names)
        g.append(QVariantMap{{"name", name}, {"count", genres.value(name)}});
    for (auto it = decades.cend(); it != decades.cbegin();) {
        --it;
        d.append(QVariantMap{{"decade", it.key()}, {"count", it.value()}});
    }
    return {{"genres", g}, {"decades", d}};
}

// New for a month at most.
bool Library::isNewSince(qint64 since)
{
    return since > 0 && QDateTime::currentSecsSinceEpoch() - since < 30 * 24 * 3600;
}

void Library::markSeen(const QString &type, int id)
{
    // No refresh: the card already stopped looking new when focused. A quiet write, plus the same change in the cached cards, keeps lists from rebuilding.
    if (type == QLatin1String("show"))
        m_db.writeQuiet("UPDATE shows SET new_since=0 WHERE id=?", {id});
    else
        m_db.writeQuiet("UPDATE items SET new_since=0 WHERE id=?", {id});
    const int showId = type == QLatin1String("show") ? 0 : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
    const int fresh = showId > 0
        ? m_db.scalar(QLatin1String("SELECT COUNT(*) FROM items WHERE show_id=? AND missing=0 AND watched=0 AND new_since > ?"),
                      {showId, QDateTime::currentSecsSinceEpoch() - 30 * 24 * 3600})
              .toInt()
        : 0;
    for (CardCache &cache : m_cards) {
        for (QVariant &v : cache.cards) {
            QVariantMap c = v.toMap();
            if (c.value("id").toInt() == id && c.value("type").toString() == type) {
                c.insert("isNew", false);
                v = c;
            } else if (showId > 0 && c.value("id").toInt() == showId && c.value("type").toString() == QLatin1String("show")) {
                c.insert("newEpisodes", fresh);
                v = c;
            }
        }
    }
    // Open lists catch up when shown again.
    if (showId > 0)
        scheduleChanged();
}

QString Library::localUrl(const QString &path) const
{
    const auto found = m_localUrls.constFind(path);
    if (found != m_localUrls.constEnd())
        return found.value();
    const QString url = fileUrl(path);
    m_localUrls.insert(path, url);
    return url;
}

QString Library::artOf(const QString &table, const QVariantMap &r, const QString &column) const
{
    const QString file = r.value(column).toString();
    const QString path = r.value(column + QLatin1String("_path")).toString();
    if (!file.isEmpty() && !isCached(file))
        return localUrl(file);
    if (path.isEmpty())
        return localUrl(file);
    const QString size = column == QLatin1String("fanart") ? backdropSize()
        : column == QLatin1String("logo")                  ? QStringLiteral("w500")
        : column == QLatin1String("still")                 ? QStringLiteral("w780")
                                                           : posterSize();
    const QString id = table == QLatin1String("seasons") ? r.value("show_id").toString() + '-' + r.value("season").toString()
                                                         : r.value("id").toString();
    return artUrl(table, id, column, path, size);
}

QVariantMap Library::movieCard(const QVariantMap &r, bool brief)
{
    const double pos = r.value("position").toDouble();
    const bool watched = r.value("watched").toBool();
    const int year = displayYear(r);
    QStringList sub;
    if (year > 0)
        sub << QString::number(year);
    if (const QString rt = runtimeText(r.value("runtime").toInt()); !rt.isEmpty())
        sub << rt;
    const QString poster = artOf("items", r, "poster");
    const QString fanart = artOf("items", r, "fanart");
    QVariantMap c{
        {"id", r.value("id")},
        {"type", "movie"},
        {"title", displayTitle(r)},
        {"subtitle", sub.join(" · ")},
        {"year", year},
        // With no cover and no backdrop, a frame of the video is the backdrop; the cover is a blurred copy of it (the UI does that).
        {"poster", poster},
        {"fanart", fanart.isEmpty() && poster.isEmpty() && !(noneOf(r) & 2) ? frameUrl(r) : fanart},
        {"none", noneOf(r)},
        // For when the pictures above fail to load: the frame, and whether one can still be taken (frameItem is its video).
        {"frame", frameUrl(r)},
        {"framePending", frameWanted(r)},
        {"frameItem", r.value("id")},
        {"logo", artOf("items", r, "logo")},
        {"trailer", r.value("trailer").toString()},
        {"genres", r.value("genres").toString()},
        {"credit", creditText(r.value("directors").toString())},
        {"creditLabel", tr("Directed by")},
        {"rating", r.value("rating").toDouble()},
        {"progress", progressOf(r)},
        {"watched", watched},
        {"favorite", r.value("favorite").toBool()},
        {"hidden", r.value("hidden").toBool()},
        {"category", r.value("category").toString()},
        {"runtimeText", runtimeText(r.value("runtime").toInt())},
        {"runtimeMin", minutesOf(r)},
        {"resumable", pos > 30},
        {"addedAt", r.value("added_at")},
        {"isNew", isNewSince(r.value("new_since").toLongLong())},
        {"sortTitle", sortTitleOf(r)},
    };
    if (!brief)
        c.insert("overview", r.value("overview").toString());
    return c;
}

QVariantMap Library::showCard(const QVariantMap &r, bool brief, const QVariantMap *known, const QVariantMap *first)
{
    const int id = r.value("id").toInt();
    const QVariantMap counts = known ? *known : m_db.row(QLatin1String(kShowCountsSql) + " WHERE show_id=? AND missing=0", {id});
    const int total = counts.value("total").toInt();
    const int seen = counts.value("seen").toInt();
    const int seasons = counts.value("seasons").toInt();
    const QVariantMap ep = first
        ? *first
        : m_db.row(QLatin1String(kFirstEpisodeSql) + " AND show_id=? ORDER BY season=0, season, episode LIMIT 1", {id});
    const QString epStill = artOf("items", ep, "still");
    const QString epPicture = !epStill.isEmpty() ? epStill : frameUrl(ep);
    const QString poster = artOf("shows", r, "poster");
    const QString fanart = artOf("shows", r, "fanart");
    QStringList sub;
    if (const int y = displayYear(r); y > 0)
        sub << QString::number(y);
    sub << (seasons > 1 ? tr("%1 seasons").arg(seasons) : (total == 1 ? tr("1 episode") : tr("%1 episodes").arg(total)));
    QVariantMap c{
        {"id", id},
        {"type", "show"},
        {"title", displayTitle(r)},
        {"subtitle", sub.join(" · ")},
        {"year", displayYear(r)},
        {"poster", poster},
        // A show has no file of its own: its first episode's picture stands in when it has no artwork.
        {"fanart", fanart.isEmpty() && poster.isEmpty() && !(noneOf(r) & 2) ? epPicture : fanart},
        {"none", noneOf(r)},
        {"frame", epPicture},
        {"framePending", frameWanted(ep) && epStill.isEmpty()},
        {"frameItem", ep.value("id")},
        {"logo", artOf("shows", r, "logo")},
        {"trailer", r.value("trailer").toString()},
        {"genres", r.value("genres").toString()},
        {"credit", creditText(r.value("creators").toString())},
        {"creditLabel", tr("Created by")},
        {"rating", r.value("rating").toDouble()},
        {"progress", total > 0 && seen > 0 && seen < total ? double(seen) / total : 0.0},
        {"watched", total > 0 && seen == total},
        {"favorite", r.value("favorite").toBool()},
        {"hidden", r.value("hidden").toBool()},
        {"category", r.value("category").toString()},
        {"runtimeText", sub.mid(1).join(" · ")},
        {"runtimeMin", counts.value("minutes").toInt()},
        {"unwatched", total - seen},
        // Part of "unwatched".
        {"newEpisodes", counts.value("fresh").toInt()},
        {"addedAt", r.value("added_at")},
        {"isNew", isNewSince(r.value("new_since").toLongLong())},
        {"sortTitle", sortTitleOf(r)},
    };
    if (!brief)
        c.insert("overview", r.value("overview").toString());
    return c;
}

QVariantMap Library::episodeCard(const QVariantMap &r, const QVariantMap &show)
{
    const bool watched = r.value("watched").toBool();
    const int season = r.value("season").toInt();
    const int episode = r.value("episode").toInt();
    const int episodeEnd = r.value("episode_end").toInt();
    QString code = season > 0 ? QStringLiteral("S%1:E%2").arg(season).arg(episode) : tr("Special %1").arg(episode);
    if (episodeEnd > episode)
        code += QStringLiteral("-%1").arg(episodeEnd);
    if (const int part = r.value("part").toInt(); part > 0) // one episode over files: "S1:E1a", "S1:E1b"
        code += QChar('a' + part - 1);
    QString epTitle = r.value("title").toString();
    if (epTitle.isEmpty())
        epTitle = r.value("guess_title").toString();
    if (epTitle.isEmpty())
        epTitle = tr("Episode %1").arg(episode);
    const QString still = artOf("items", r, "still");
    const int none = (noneOf(show) & 3) | (noneOf(r) & 4);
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
        {"poster", artOf("shows", show, "poster")},
        // TMDB or local still, else a frame from the video. "-" when none is possible.
        {"still", still.isEmpty() && !(none & 4) ? frameUrl(r) : still},
        // No still: a frame is taken when the tile is shown (PosterCard asks for it with frameItem).
        {"framePending", still.isEmpty() && !(none & 4) && frameWanted(r)},
        {"none", none},
        {"frameItem", r.value("id")},
        {"fanart", artOf("shows", show, "fanart")},
        {"logo", artOf("shows", show, "logo")},
        {"overview",
         r.value("overview").toString().isEmpty() ? show.value("overview").toString() : r.value("overview").toString()},
        // The episode's own, or empty.
        {"episodeOverview", r.value("overview").toString()},
        {"genres", show.value("genres").toString()},
        {"rating", r.value("rating").toDouble()},
        {"runtime", runtimeText(r.value("runtime").toInt())},
        {"progress", progressOf(r)},
        {"watched", watched},
        {"favorite", show.value("favorite").toBool()},
        {"episodeFavorite", r.value("favorite").toBool()},
        {"airDate", r.value("air_date").toString()},
        {"isNew", !watched && isNewSince(r.value("new_since").toLongLong())},
    };
}

QVariantMap Library::nextEpisodeRow(int showId)
{
    return m_db.row("SELECT * FROM items WHERE show_id=? AND missing=0 AND watched=0 AND season>0 AND "
                    "((season*10000+episode)*10+part) > (SELECT COALESCE(MAX((season*10000+episode)*10+part), 0) FROM items "
                    "WHERE show_id=? AND watched=1 AND season>0) ORDER BY season, episode, part LIMIT 1",
                    {showId, showId});
}

// A show nobody has watched for this long was given up. New episodes still bring it back, as recently added.
constexpr qint64 kNextUpDays = 183;

QList<QPair<qint64, QVariantMap>> Library::nextUp(const QSet<int> &excludeShows)
{
    QList<QPair<qint64, QVariantMap>> out;
    const QVariantList shows
        = m_db.rows("SELECT show_id, MAX(last_played) AS lp FROM items WHERE kind='episode' AND missing=0 AND last_played>? "
                    "GROUP BY show_id ORDER BY lp DESC LIMIT 20",
                    {QDateTime::currentSecsSinceEpoch() - kNextUpDays * 86400});
    for (const QVariant &v : shows) {
        const int showId = v.toMap().value("show_id").toInt();
        if (excludeShows.contains(showId))
            continue;
        if (const QVariantMap next = nextEpisodeRow(showId); !next.isEmpty())
            out.append({v.toMap().value("lp").toLongLong(), episodeCard(next, showRow(showId))});
    }
    return out;
}

// Tiles so far, with when each was played or arrived, and the titles already in the row.
struct FeaturedRow {
    QList<QPair<qint64, QVariantMap>> tiles;
    QSet<int> movies, shows; // a film's first part, show ids
};

QVariantList Library::featured(int max)
{
    FeaturedRow row;
    addResumeTiles(row, max);
    addRecentTiles(row, max);
    // Most recent first: resume, next-up episodes, new arrivals.
    std::stable_sort(row.tiles.begin(), row.tiles.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    QVariantList out;
    for (const auto &p : std::as_const(row.tiles))
        out.append(p.second);
    return out.mid(0, max);
}

QStringList Library::screenSaverBackdrops(int max)
{
    const QString backdrop = QStringLiteral("(COALESCE(fanart, '')<>'' OR COALESCE(fanart_path, '')<>'')");
    QVariantList rows
        = m_db.rows("SELECT *, 'items' AS tbl FROM items WHERE kind='movie' AND missing=0 AND hidden=0 AND part<2 AND " + backdrop
                        + " ORDER BY RANDOM() LIMIT ?",
                    {max});
    rows += m_db.rows("SELECT *, 'shows' AS tbl FROM shows WHERE hidden=0 AND " + backdrop
                          + " AND EXISTS(SELECT 1 FROM items WHERE show_id=shows.id AND missing=0) ORDER BY RANDOM() LIMIT ?",
                      {max});
    std::shuffle(rows.begin(), rows.end(), *QRandomGenerator::global());
    QStringList out;
    // The versions of a movie share one backdrop: it comes up once.
    for (const QVariant &v : std::as_const(rows)) {
        const QVariantMap r = v.toMap();
        const QString art = artOf(r.value("tbl").toString(), r, "fanart");
        if (out.size() < max && !out.contains(art))
            out.append(art);
    }
    return out;
}

// Reads rows until max tiles are made. A SQL LIMIT could leave the row short: parts and episodes share a tile.
void Library::takeRows(const QString &sql, int max, const std::function<bool(const QVariantMap &)> &add)
{
    QSqlQuery q = m_db.exec(sql);
    const QSqlRecord rec = q.record();
    for (int added = 0; added < max && q.next();) {
        QVariantMap r;
        for (int i = 0; i < rec.count(); ++i)
            r.insert(rec.fieldName(i), q.value(i));
        added += add(r) ? 1 : 0;
    }
}

// One tile per film, unless it is in the row already.
QVariantMap Library::filmTile(FeaturedRow &row, int itemId)
{
    const int lead = leadOf(itemId);
    if (row.movies.contains(lead))
        return {};
    row.movies.insert(lead);
    const QVariantMap c = cachedCard("movie", lead);
    return c.isEmpty() ? filmCard(lead) : c;
}

// Unfinished movies and the next episode of shows in progress, by when last played.
void Library::addResumeTiles(FeaturedRow &row, int max)
{
    QHash<int, QVariantMap> showRows;
    takeRows("SELECT * FROM items WHERE missing=0 AND position>30 AND hidden=0 "
             "AND show_id NOT IN (SELECT id FROM shows WHERE hidden=1) ORDER BY last_played DESC",
             max, [&](const QVariantMap &r) {
                 const qint64 played = r.value("last_played").toLongLong();
                 QVariantMap c;
                 if (r.value("kind") == "movie") {
                     if (played <= r.value("featured_off").toLongLong())
                         return false;
                     // Finished in another copy since, or another copy is under way: that one speaks for the movie.
                     const QList<int> last = copyPlayedLast(r.value("id").toInt());
                     if (!last.isEmpty() && !last.contains(r.value("id").toInt()))
                         return false;
                     // A film in parts: one tile, whichever part is under way.
                     c = filmTile(row, r.value("id").toInt());
                     if (c.isEmpty())
                         return false;
                 } else {
                     const int sid = r.value("show_id").toInt();
                     if (row.shows.contains(sid))
                         return false;
                     row.shows.insert(sid);
                     auto show = showRows.find(sid);
                     if (show == showRows.end())
                         show = showRows.insert(sid, showRow(sid));
                     if (played <= show->value("featured_off").toLongLong())
                         return false;
                     c = episodeCard(r, *show);
                 }
                 c["resume"] = true;
                 row.tiles.append({played, c});
                 return true;
             });
    // nextUp skips shows already in the row, and hidden ones.
    QSet<int> skip = row.shows;
    QHash<int, qint64> off;
    for (const QVariant &v : m_db.rows("SELECT id, hidden, featured_off FROM shows WHERE hidden=1 OR featured_off>0")) {
        const QVariantMap s = v.toMap();
        if (s.value("hidden").toBool())
            skip.insert(s.value("id").toInt());
        else
            off.insert(s.value("id").toInt(), s.value("featured_off").toLongLong());
    }
    QList<QPair<qint64, QVariantMap>> next = nextUp(skip);
    for (auto &[lp, c] : next) {
        if (lp <= off.value(c.value("showId").toInt()))
            continue;
        row.shows.insert(c.value("showId").toInt());
        c["resume"] = true;
        row.tiles.append({lp, c});
    }
}

// Recently added titles that are neither in the row nor watched. A show counts by its arrival: the later of the file date and the scan.
void Library::addRecentTiles(FeaturedRow &row, int max)
{
    auto arrived = [](const QVariantMap &r) { return qMax(r.value("added_at").toLongLong(), r.value("new_since").toLongLong()); };
    takeRows("SELECT * FROM items WHERE kind='movie' AND missing=0 AND hidden=0 AND watched=0 "
             "ORDER BY MAX(added_at, new_since) DESC",
             max, [&](const QVariantMap &r) {
                 if (arrived(r) <= r.value("featured_off").toLongLong())
                     return false;
                 // Another copy of a movie doesn't make it new.
                 if (!movieCopies(r.value("id").toInt()).constFirst().ids.contains(r.value("id").toInt()))
                     return false;
                 const QVariantMap c = filmTile(row, r.value("id").toInt());
                 if (c.isEmpty() || c.value("watched").toBool())
                     return false;
                 row.tiles.append({arrived(r), c});
                 return true;
             });
    takeRows("SELECT * FROM shows WHERE hidden=0 AND id IN (SELECT show_id FROM items WHERE missing=0 AND watched=0) "
             "ORDER BY MAX(added_at, new_since) DESC",
             max, [&](const QVariantMap &r) {
                 if (row.shows.contains(r.value("id").toInt()) || arrived(r) <= r.value("featured_off").toLongLong())
                     return false;
                 const QVariantMap c = cachedCard("show", r.value("id").toInt());
                 row.tiles.append({arrived(r), c.isEmpty() ? showCard(r) : c});
                 return true;
             });
}

// Category: the title's own setting, else other for Other folders, else movie or show.
QVariantList Library::collect(const QString &what, bool hiddenOnly)
{
    QVariantList out;
    for (const QVariant &v : allCards(hiddenOnly))
        if (matchesCollection(v.toMap(), what))
            out.append(v);
    return out;
}

const QHash<int, QList<int>> &Library::partGroups()
{
    if (m_parts.writes == m_db.writes())
        return m_parts.groups;
    QHash<QString, QList<QPair<int, int>>> byFilm;
    for (const QVariant &v : m_db.rows("SELECT id, path, part, tmdb_id, guess_title, guess_year FROM items "
                                       "WHERE kind='movie' AND part>0 AND missing=0")) {
        const QVariantMap r = v.toMap();
        const int tmdb = r.value("tmdb_id").toInt();
        const QString key = DiscInfo::filmFolder(r.value("path").toString()) + QLatin1Char('#')
            + (tmdb > 0 ? QStringLiteral("t%1").arg(tmdb)
                        : FilenameParser::normalized(r.value("guess_title").toString()) + QLatin1Char('#')
                       + r.value("guess_year").toString());
        byFilm[key].append({r.value("part").toInt(), r.value("id").toInt()});
    }
    m_parts.groups.clear();
    for (auto it = byFilm.begin(); it != byFilm.end(); ++it) {
        if (it->size() < 2)
            continue;
        std::sort(it->begin(), it->end());
        QList<int> ids;
        for (const auto &p : std::as_const(*it))
            ids.append(p.second);
        for (const int id : std::as_const(ids))
            m_parts.groups.insert(id, ids);
    }
    m_parts.writes = m_db.writes();
    return m_parts.groups;
}

QList<int> Library::filmParts(int id)
{
    return partGroups().value(id, {id});
}

// Through the whole film: finished parts count whole.
Library::FilmProgress Library::filmProgress(const QList<QVariantMap> &rows)
{
    FilmProgress out{true};
    double done = 0;
    for (const QVariantMap &r : rows) {
        const bool watched = r.value("watched").toBool();
        out.watched &= watched;
        out.resumable |= r.value("position").toDouble() > 30;
        done += watched ? 1.0 : progressOf(r);
    }
    out.progress = rows.size() == 1 ? progressOf(rows.first()) : out.watched || done <= 0 ? 0.0 : done / double(rows.size());
    return out;
}

QVariantMap Library::filmCardFromRows(const QList<QVariantMap> &rows, bool brief)
{
    QVariantMap c = movieCard(rows.first(), brief);
    // (In several copies, how one of them is split says nothing about the movie: see addMovieState.)
    if (rows.size() < 2 || movieCopies(rows.first().value("id").toInt()).size() > 1)
        return c;
    const FilmProgress p = filmProgress(rows);
    int minutes = 0;
    for (const QVariantMap &r : rows)
        minutes += minutesOf(r);
    c["watched"] = p.watched;
    c["progress"] = p.progress;
    c["resumable"] = p.resumable;
    c["parts"] = int(rows.size());
    c["runtimeMin"] = minutes;
    if (playsJoined(rows))
        return c; // one movie to the viewer: nothing about parts
    QStringList sub;
    if (c.value("year").toInt() > 0)
        sub << QString::number(c.value("year").toInt());
    sub << tr("%1 parts").arg(rows.size());
    c["subtitle"] = sub.join(" · ");
    return c;
}

QVariantMap Library::filmCard(int id, bool brief)
{
    QList<QVariantMap> rows;
    for (const int pid : filmParts(id))
        if (const QVariantMap r = m_db.row("SELECT * FROM items WHERE id=?", {pid}); !r.isEmpty())
            rows.append(r);
    if (rows.isEmpty())
        return {};
    QVariantMap c = filmCardFromRows(rows, brief);
    addMovieState(c, id);
    return c;
}

const QVariantList &Library::allCards(bool hiddenOnly)
{
    CardCache &cache = m_cards[hiddenOnly ? 1 : 0];
    const QStringList other = otherRoots();
    if (cache.writes == m_db.writes() && cache.otherRoots == other)
        return cache.cards;

    QSet<int> otherShows;
    if (!other.isEmpty()) {
        for (const QVariant &v : m_db.rows("SELECT show_id, path FROM items WHERE kind='episode' AND missing=0")) {
            const QVariantMap r = v.toMap();
            if (inOtherRoot(r.value("path").toString(), other))
                otherShows.insert(r.value("show_id").toInt());
        }
    }
    auto section = [](const QVariantMap &r, const QString &automatic) {
        const QString own = r.value("category").toString();
        return own.isEmpty() ? automatic : own;
    };
    QVariantList out;
    // A film in parts is one card: its first part's, the others folded in.
    const QHash<int, QList<int>> &groups = partGroups();
    const QVariantList movieRows
        = m_db.rows("SELECT * FROM items WHERE kind='movie' AND missing=0 AND hidden=?", {hiddenOnly ? 1 : 0});
    QHash<int, QVariantMap> rowById;
    for (const QVariant &v : movieRows)
        rowById.insert(v.toMap().value("id").toInt(), v.toMap());
    for (const QVariant &v : movieRows) {
        const QVariantMap r = v.toMap();
        const auto g = groups.constFind(r.value("id").toInt());
        if (g != groups.constEnd() && g->first() != r.value("id").toInt())
            continue;
        // A movie in several copies is the card of the first one. A version hidden on its own has its own.
        const Movie *movie = movieOf(r.value("id").toInt());
        const bool oneVersion = hiddenOnly && movie && !movie->shown.isEmpty();
        if (!oneVersion && leadOf(r.value("id").toInt()) != r.value("id").toInt())
            continue;
        QList<QVariantMap> rows{r};
        if (g != groups.constEnd())
            for (qsizetype i = 1; i < g->size(); ++i)
                if (rowById.contains(g->at(i)))
                    rows.append(rowById.value(g->at(i)));
        QVariantMap c = filmCardFromRows(rows, true);
        if (oneVersion) {
            qint64 bytes = 0;
            for (const QVariantMap &file : std::as_const(rows))
                bytes += file.value("size").toLongLong();
            c["version"] = true;
            c["code"] = versionName(rows).value("code");
            c["subtitle"] = QStringLiteral("%1 · %2").arg(
                c.value("code").toString(), QLocale().formattedDataSize(bytes, 1, QLocale::DataSizeTraditionalFormat));
        } else {
            addMovieState(c, r.value("id").toInt());
        }
        // Other: in an Other folder, or unidentified and not named like a film (see looksLikeHomeVideo). A movie the user made is not Other.
        const bool homeVideo = r.value("tmdb_id").toInt() <= 0 && !r.value("locked").toBool()
            && r.value("kind_lock").toString().isEmpty() && [&]() {
                   if (r.value("length_check").toInt() == 2) // too short for the film it is named like
                       return looksLikeHomeVideo(r);
                   const QString key = r.value("path").toString() + '|' + r.value("guess_year").toString();
                   auto it = m_homeVideo.find(key);
                   if (it == m_homeVideo.end())
                       it = m_homeVideo.insert(key, looksLikeHomeVideo(r) && !inMoviesFolder(r.value("path").toString()));
                   return *it;
               }();
        const QString where = section(r, homeVideo || inOtherRoot(r.value("path").toString(), other) ? "other" : "movies");
        c.insert("section", where);
        // In Other and nothing identified it (a phone video): A plays it, as there is no page worth opening.
        c.insert("playsDirectly", where == QLatin1String("other") && r.value("tmdb_id").toInt() <= 0);
        out.append(c);
    }
    // All shows' episode totals and first episodes (their picture stands in) in two queries, not two per show.
    QHash<int, QVariantMap> counts;
    for (const QVariant &v : m_db.rows(QLatin1String(kShowCountsSql) + " WHERE missing=0 GROUP BY show_id")) {
        const QVariantMap r = v.toMap();
        counts.insert(r.value("show_id").toInt(), r);
    }
    QHash<int, QVariantMap> firsts;
    for (const QVariant &v : m_db.rows("SELECT * FROM (SELECT *, ROW_NUMBER() OVER (PARTITION BY show_id ORDER BY season=0, "
                                       "season, episode) AS n FROM ("
                                       + QLatin1String(kFirstEpisodeSql) + ")) WHERE n=1")) {
        const QVariantMap r = v.toMap();
        firsts.insert(r.value("show_id").toInt(), r);
    }
    for (const QVariant &v : m_db.rows("SELECT * FROM shows WHERE hidden=?", {hiddenOnly ? 1 : 0})) {
        const QVariantMap r = v.toMap();
        const auto it = counts.constFind(r.value("id").toInt());
        if (it == counts.constEnd())
            continue;
        const auto first = firsts.constFind(r.value("id").toInt());
        QVariantMap c = showCard(r, true, &*it, first == firsts.constEnd() ? nullptr : &*first);
        c.insert("section", section(r, otherShows.contains(r.value("id").toInt()) ? "other" : "shows"));
        out.append(c);
    }
    QHash<QString, int> index;
    for (int i = 0; i < out.size(); ++i) {
        const QVariantMap c = out[i].toMap();
        index.insert(c.value("type").toString() + ':' + c.value("id").toString(), i);
    }
    // Reading the counter after the reads: SELECTs don't move it.
    cache = {out, index, m_db.writes(), other};
    return cache.cards;
}

QVariantMap Library::cachedCard(const QString &type, int id)
{
    allCards(false);
    const CardCache &cache = m_cards[0];
    const auto it = cache.index.constFind(type + ':' + QString::number(id));
    return it == cache.index.constEnd() ? QVariantMap() : cache.cards.at(*it).toMap();
}

QVariantList Library::browse(const QString &what, const QString &sort)
{
    QVariantList out = collect(what);
    sortCards(out, sort);
    return out;
}

QVariantList Library::search(const QString &text, const QString &what)
{
    const QString needle = FilenameParser::normalized(text);
    if (needle.isEmpty())
        return browse(what, m_settings->sortOrder());
    QVariantList out;
    // sortTitle is normalized, like the search needle. Only matches are sorted.
    for (const QVariant &v : collect(what))
        if (v.toMap().value("sortTitle").toString().contains(needle))
            out.append(v);
    sortCards(out, "title");
    return out;
}

int Library::hiddenCount()
{
    return int(allCards(true).size());
}

QVariantList Library::hiddenTitles()
{
    QVariantList out = collect("all", true);
    sortCards(out, "title");
    return out;
}

QString Library::partList(int id)
{
    QStringList ids;
    for (const int pid : filmParts(id))
        ids << QString::number(pid);
    return ids.join(',');
}

QVariantMap Library::details(const QString &type, int id)
{
    return type == "movie" ? filmDetails(id) : showDetails(type, id);
}

// A film's page. For a film in parts, the first part's row, with the parts listed and Play on the part under way.
// Of a movie in several copies, the first one's row, with Play on the copy that comes next.
QVariantMap Library::filmDetails(int id)
{
    const QList<Copy> copies = movieCopies(id);
    if (copies.size() > 1)
        nextQuality(id);
    const QList<int> partIds = copies.first().ids;
    id = partIds.first();
    QHash<int, QVariantMap> partRows;
    for (const QVariant &v : m_db.rows("SELECT * FROM items WHERE id IN (" + partList(id) + ")"))
        partRows.insert(v.toMap().value("id").toInt(), v.toMap());
    const QVariantMap r = partRows.value(id);
    if (r.isEmpty())
        return {};
    QList<QVariantMap> rows;
    for (const int pid : partIds)
        if (partRows.contains(pid))
            rows.append(partRows.value(pid));
    QVariantMap d = filmCardFromRows(rows, false);
    addMovieState(d, id);
    d.insert("overview", r.value("overview").toString());
    d["path"] = r.value("path");
    d["runtimeText"] = runtimeText(r.value("runtime").toInt());
    d["matched"] = r.value("meta_state").toInt() == MetaDone && r.value("tmdb_id").toInt() > 0;
    if (copies.size() > 1) {
        d["versions"] = versionTiles(copies, d);
        id = copyToPlay(id).constFirst();
        d["playTile"] = id; // a copy split into parts plays one of them
        rows.clear();
        for (const int pid : filmParts(id))
            rows.append(m_db.row("SELECT * FROM items WHERE id=?", {pid}));
    }
    QVariantMap play = rows.first();
    if (const QList<QVariantMap> joined = joinedRows(id); !joined.isEmpty()) {
        // One video to the viewer: its place counts from the start of the film.
        play["position"] = joinedPosition(joined);
        play["duration"] = playInfo(id).value("duration");
    } else if (copies.size() > 1) {
        play = partToPlay(rows);
    } else if (rows.size() > 1) {
        d["parts"] = partTiles(rows, d);
        play = partToPlay(rows);
        d["playLabel"] = tr("Part %1").arg(play.value("part").toInt());
    }
    d["position"] = play.value("position").toDouble();
    d["duration"] = play.value("duration").toDouble();
    d["playId"] = play.value("id");
    d["resume"] = play.value("position").toDouble() > 30;
    return d;
}

// The tiles of a film's parts, for its page.
QVariantList Library::partTiles(const QList<QVariantMap> &rows, const QVariantMap &film)
{
    QVariantList parts;
    for (const QVariantMap &p : rows)
        parts.append(QVariantMap{
            {"id", p.value("id")},
            {"type", "part"},
            {"part", p.value("part")},
            {"code", tr("Part %1").arg(p.value("part").toInt())},
            {"episodeTitle", QString()},
            {"title", film.value("title")},
            {"still", frameUrl(p)},
            {"framePending", frameWanted(p)},
            {"frameItem", p.value("id")},
            {"fanart", film.value("fanart")},
            {"runtime", runtimeText(minutesOf(p))},
            {"progress", progressOf(p)},
            {"watched", p.value("watched").toBool()},
        });
    return parts;
}

// The part Play starts: the one in progress (last played), else the first unwatched, else the first.
QVariantMap Library::partToPlay(const QList<QVariantMap> &rows)
{
    QVariantMap next;
    qint64 latest = -1;
    for (const QVariantMap &p : rows)
        if (p.value("position").toDouble() > 30 && p.value("last_played").toLongLong() > latest) {
            latest = p.value("last_played").toLongLong();
            next = p;
        }
    if (!next.isEmpty())
        return next;
    for (const QVariantMap &p : rows)
        if (!p.value("watched").toBool())
            return p;
    return rows.first();
}

QVariantMap Library::showDetails(const QString &type, int id)
{
    const int showId = type == "episode" ? m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt() : id;
    const QVariantMap s = showRow(showId);
    if (s.isEmpty())
        return {};
    QVariantMap d = showCard(s);
    d["matched"] = s.value("tmdb_id").toInt() > 0;
    d["seasons"] = seasonTabs(showId, s);
    const QVariantMap target = episodeToPlay(type == "episode" ? id : 0, showId);
    if (!target.isEmpty()) {
        const QVariantMap ec = episodeCard(target, s);
        d["playId"] = target.value("id");
        d["playLabel"] = ec.value("code");
        d["playSeason"] = target.value("season");
        d["resume"] = target.value("position").toDouble() > 30;
        d["position"] = target.value("position").toDouble();
    }
    return d;
}

// Season tabs: favorite episodes first (their own tab), then the seasons, specials last.
QVariantList Library::seasonTabs(int showId, const QVariantMap &show)
{
    QMap<int, QVariantList> bySeason;
    QVariantList favorites;
    for (const QVariant &v :
         m_db.rows("SELECT * FROM items WHERE show_id=? AND missing=0 ORDER BY season, episode, part, path", {showId})) {
        const QVariantMap card = episodeCard(v.toMap(), show);
        bySeason[v.toMap().value("season").toInt()].append(card);
        if (v.toMap().value("favorite").toBool())
            favorites.append(card);
    }
    QHash<int, QVariantMap> seasonRows;
    for (const QVariant &v : m_db.rows("SELECT * FROM seasons WHERE show_id=?", {showId}))
        seasonRows.insert(v.toMap().value("season").toInt(), v.toMap());
    auto allWatched = [](const QVariantList &eps) {
        return std::all_of(eps.cbegin(), eps.cend(), [](const QVariant &e) { return e.toMap().value("watched").toBool(); });
    };

    QVariantList seasons;
    if (!favorites.isEmpty())
        seasons.append(QVariantMap{{"season", -1},
                                   {"title", tr("Favorites")},
                                   {"favorites", true},
                                   {"episodes", favorites},
                                   {"watched", allWatched(favorites)}});
    QList<int> order = bySeason.keys();
    std::stable_partition(order.begin(), order.end(), [](int n) { return n > 0; });
    for (int n : order) {
        const QVariantMap sr = seasonRows.value(n);
        const QVariantList eps = bySeason.value(n);
        seasons.append(QVariantMap{
            {"season", n},
            {"title",
             n == 0 ? tr("Specials")
                    : (sr.value("title").toString().isEmpty() ? tr("Season %1").arg(n) : sr.value("title").toString())},
            {"poster", artOf("seasons", sr, "poster")},
            {"episodes", eps},
            {"watched", allWatched(eps)},
        });
    }
    return seasons;
}

// The episode for Play: the one asked for, else in progress, else next after the last watched, else first unwatched, else first.
QVariantMap Library::episodeToPlay(int episodeId, int showId)
{
    QVariantMap target;
    if (episodeId > 0)
        target = m_db.row("SELECT * FROM items WHERE id=?", {episodeId});
    if (target.isEmpty())
        target = m_db.row("SELECT * FROM items WHERE show_id=? AND missing=0 AND position>30 ORDER BY last_played DESC LIMIT 1",
                          {showId});
    if (target.isEmpty())
        target = nextEpisodeRow(showId);
    if (target.isEmpty())
        target = m_db.row(
            "SELECT * FROM items WHERE show_id=? AND missing=0 AND watched=0 ORDER BY season=0, season, episode, part LIMIT 1",
            {showId});
    if (target.isEmpty())
        target = m_db.row("SELECT * FROM items WHERE show_id=? AND missing=0 ORDER BY season=0, season, episode, part LIMIT 1",
                          {showId});
    return target;
}
