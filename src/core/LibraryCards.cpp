// What the screens show: cards for the grids, the home row, search, and a title's page.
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
            if ((it.key() == "all" || c.value("section").toString() == it.key()) && passesOptions(c, opts))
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
    for (auto it = genres.cbegin(); it != genres.cend(); ++it)
        g.append(QVariantMap{{"name", it.key()}, {"count", it.value()}});
    std::stable_sort(g.begin(), g.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value("count").toInt() > b.toMap().value("count").toInt();
    });
    for (auto it = decades.cend(); it != decades.cbegin();) {
        --it;
        d.append(QVariantMap{{"decade", it.key()}, {"count", it.value()}});
    }
    return {{"genres", g}, {"decades", d}};
}

// New for a month at most: a title never looked at shouldn't glow forever.
bool Library::isNewSince(qint64 since)
{
    return since > 0 && QDateTime::currentSecsSinceEpoch() - since < 30 * 24 * 3600;
}

void Library::markSeen(const QString &type, int id)
{
    // No refresh: the card already stopped looking new when it was focused.
    // A quiet write plus the same change in the cached cards, so focusing a
    // new title doesn't make every list rebuild.
    if (type == QLatin1String("show"))
        m_db.writeQuiet("UPDATE shows SET new_since=0 WHERE id=?", {id});
    else
        m_db.writeQuiet("UPDATE items SET new_since=0 WHERE id=?", {id});
    // An episode seen: its show's cover counts one new episode fewer.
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
    // The lists behind the page (a grid's cover reads "+2") catch up when it
    // is shown again; a focused episode is rare enough to refresh for.
    if (showId > 0)
        scheduleChanged();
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
    QVariantMap c{
        {"id", r.value("id")},
        {"type", "movie"},
        {"title", displayTitle(r)},
        {"subtitle", sub.join(" · ")},
        {"year", year},
        {"poster", fileUrl(r.value("poster").toString())},
        {"fanart", fileUrl(r.value("fanart").toString())},
        {"logo", fileUrl(r.value("logo").toString())},
        {"trailer", r.value("trailer").toString()},
        {"genres", r.value("genres").toString()},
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

QVariantMap Library::showCard(const QVariantMap &r, bool brief, const QVariantMap *known)
{
    const int id = r.value("id").toInt();
    const QVariantMap counts = known ? *known : m_db.row(QLatin1String(kShowCountsSql) + " WHERE show_id=? AND missing=0", {id});
    const int total = counts.value("total").toInt();
    const int seen = counts.value("seen").toInt();
    const int seasons = counts.value("seasons").toInt();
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
        {"poster", fileUrl(r.value("poster").toString())},
        {"fanart", fileUrl(r.value("fanart").toString())},
        {"logo", fileUrl(r.value("logo").toString())},
        {"trailer", r.value("trailer").toString()},
        {"genres", r.value("genres").toString()},
        {"rating", r.value("rating").toDouble()},
        {"progress", total > 0 && seen > 0 && seen < total ? double(seen) / total : 0.0},
        {"watched", total > 0 && seen == total},
        {"favorite", r.value("favorite").toBool()},
        {"hidden", r.value("hidden").toBool()},
        {"category", r.value("category").toString()},
        {"runtimeText", sub.mid(1).join(" · ")},
        {"runtimeMin", counts.value("minutes").toInt()},
        {"unwatched", total - seen},
        // Unwatched episodes that arrived in a later scan and haven't been looked at (part of "unwatched").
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
        // TMDB or local still, else one taken from the video ("-" = none possible).
        {"still", r.value("still").toString().isEmpty() ? frameUrl(r) : fileUrl(r.value("still").toString())},
        {"fanart", fileUrl(show.value("fanart").toString())},
        {"logo", fileUrl(show.value("logo").toString())},
        {"overview",
         r.value("overview").toString().isEmpty() ? show.value("overview").toString() : r.value("overview").toString()},
        // The episode's own, empty when it has none (the title page then says so, not the series').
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
                    "(season*10000+episode) > (SELECT COALESCE(MAX(season*10000+episode), 0) FROM items "
                    "WHERE show_id=? AND watched=1 AND season>0) ORDER BY season, episode LIMIT 1",
                    {showId, showId});
}

QList<QPair<qint64, QVariantMap>> Library::nextUp(const QSet<int> &excludeShows)
{
    QList<QPair<qint64, QVariantMap>> out;
    const QVariantList shows
        = m_db.rows("SELECT show_id, MAX(last_played) AS lp FROM items WHERE kind='episode' AND missing=0 AND last_played>0 "
                    "GROUP BY show_id ORDER BY lp DESC LIMIT 20");
    for (const QVariant &v : shows) {
        const int showId = v.toMap().value("show_id").toInt();
        if (excludeShows.contains(showId))
            continue;
        if (const QVariantMap next = nextEpisodeRow(showId); !next.isEmpty())
            out.append({v.toMap().value("lp").toLongLong(), episodeCard(next, showRow(showId))});
    }
    return out;
}

// The home row's tiles so far, with when each was last played or arrived,
// and the titles already in it.
struct FeaturedRow {
    QList<QPair<qint64, QVariantMap>> tiles;
    QSet<int> movies, shows; // a film's first part, show ids
};

QVariantList Library::featured(int max)
{
    FeaturedRow row;
    addResumeTiles(row, max);
    addRecentTiles(row, max);
    // One row, most recent first: what you were watching last, the next
    // episode of a show you're on, and what just arrived, by when.
    std::stable_sort(row.tiles.begin(), row.tiles.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    QVariantList out;
    for (const auto &p : std::as_const(row.tiles))
        out.append(p.second);
    return out.mid(0, max);
}

// Reads rows until `max` of them made a tile (add returns whether one did).
// A LIMIT in the SQL could leave the row short: parts of one film and
// episodes of one show share a tile, and a title can already be in the row.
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

// The film's tile (one for all its parts), unless it's in the row already.
QVariantMap Library::filmTile(FeaturedRow &row, int itemId)
{
    const int lead = filmParts(itemId).constFirst();
    if (row.movies.contains(lead))
        return {};
    row.movies.insert(lead);
    const QVariantMap c = cachedCard("movie", lead);
    return c.isEmpty() ? filmCard(lead) : c;
}

// Started but not finished, and the next episode of shows being watched,
// by when they were last played.
void Library::addResumeTiles(FeaturedRow &row, int max)
{
    QHash<int, QVariantMap> showRows;
    takeRows("SELECT * FROM items WHERE missing=0 AND position>30 AND hidden=0 "
             "AND show_id NOT IN (SELECT id FROM shows WHERE hidden=1) ORDER BY last_played DESC",
             max, [&](const QVariantMap &r) {
                 QVariantMap c;
                 if (r.value("kind") == "movie") {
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
                     c = episodeCard(r, *show);
                 }
                 c["resume"] = true;
                 row.tiles.append({r.value("last_played").toLongLong(), c});
                 return true;
             });
    QSet<int> skip = row.shows; // nextUp leaves these out: in the row, or hidden
    for (const QVariant &v : m_db.rows("SELECT id FROM shows WHERE hidden=1"))
        skip.insert(v.toMap().value("id").toInt());
    QList<QPair<qint64, QVariantMap>> next = nextUp(skip);
    for (auto &[lp, c] : next) {
        row.shows.insert(c.value("showId").toInt());
        c["resume"] = true;
        row.tiles.append({lp, c});
    }
}

// Recently added titles that aren't in the row yet and aren't watched (a
// show: not every episode). When a title arrived is the later of its
// file's date and the scan that found it.
void Library::addRecentTiles(FeaturedRow &row, int max)
{
    auto arrived = [](const QVariantMap &r) { return qMax(r.value("added_at").toLongLong(), r.value("new_since").toLongLong()); };
    takeRows("SELECT * FROM items WHERE kind='movie' AND missing=0 AND hidden=0 AND watched=0 "
             "ORDER BY MAX(added_at, new_since) DESC",
             max, [&](const QVariantMap &r) {
                 const QVariantMap c = filmTile(row, r.value("id").toInt());
                 if (c.isEmpty() || c.value("watched").toBool())
                     return false;
                 row.tiles.append({arrived(r), c});
                 return true;
             });
    takeRows("SELECT * FROM shows WHERE hidden=0 AND id IN (SELECT show_id FROM items WHERE missing=0 AND watched=0) "
             "ORDER BY MAX(added_at, new_since) DESC",
             max, [&](const QVariantMap &r) {
                 if (row.shows.contains(r.value("id").toInt()))
                     return false;
                 const QVariantMap c = cachedCard("show", r.value("id").toInt());
                 row.tiles.append({arrived(r), c.isEmpty() ? showCard(r) : c});
                 return true;
             });
}

// Movies and shows of one category. A title's category is its own setting
// when set, otherwise "other" for titles in Other folders, else movie/show.
QVariantList Library::collect(const QString &what, bool hiddenOnly)
{
    QVariantList out;
    for (const QVariant &v : allCards(hiddenOnly))
        if (what == "all" || v.toMap().value("section").toString() == what)
            out.append(v);
    return out;
}

const QHash<int, QList<int>> &Library::partGroups()
{
    if (m_parts.writes == m_db.writes())
        return m_parts.groups;
    QHash<QString, QList<QPair<int, int>>> byFilm; // key -> (part, id)
    for (const QVariant &v : m_db.rows("SELECT id, path, part, tmdb_id, guess_title, guess_year FROM items "
                                       "WHERE kind='movie' AND part>0 AND missing=0")) {
        const QVariantMap r = v.toMap();
        const int tmdb = r.value("tmdb_id").toInt();
        const QString key = QFileInfo(r.value("path").toString()).absolutePath() + QLatin1Char('#')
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

QVariantMap Library::filmCardFromRows(const QList<QVariantMap> &rows, bool brief)
{
    QVariantMap c = movieCard(rows.first(), brief);
    if (rows.size() < 2)
        return c;
    // Progress through the whole film: finished parts count whole.
    double done = 0;
    bool all = true, any = false;
    int minutes = 0;
    for (const QVariantMap &r : rows) {
        const bool watched = r.value("watched").toBool();
        const double pos = r.value("position").toDouble();
        all &= watched;
        any |= pos > 30;
        done += watched ? 1.0 : progressOf(r);
        minutes += minutesOf(r);
    }
    c["watched"] = all;
    c["progress"] = all || done <= 0 ? 0.0 : done / rows.size();
    c["resumable"] = any;
    c["parts"] = int(rows.size());
    c["runtimeMin"] = minutes;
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
    return rows.isEmpty() ? QVariantMap() : filmCardFromRows(rows, brief);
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
        QList<QVariantMap> rows{r};
        if (g != groups.constEnd())
            for (qsizetype i = 1; i < g->size(); ++i)
                if (rowById.contains(g->at(i)))
                    rows.append(rowById.value(g->at(i)));
        QVariantMap c = filmCardFromRows(rows, true);
        // Other: in a library folder of type Other, or a file that isn't
        // identified and isn't named like a film (see looksLikeHomeVideo).
        // (Not one the user made a movie: they said what it is.)
        const bool homeVideo = r.value("tmdb_id").toInt() <= 0 && !r.value("locked").toBool()
            && r.value("kind_lock").toString().isEmpty() && [&]() {
                   const QString key = r.value("path").toString() + '|' + r.value("guess_year").toString();
                   auto it = m_homeVideo.find(key);
                   if (it == m_homeVideo.end())
                       it = m_homeVideo.insert(key, looksLikeHomeVideo(r));
                   return *it;
               }();
        c.insert("section", section(r, homeVideo || inOtherRoot(r.value("path").toString(), other) ? "other" : "movies"));
        out.append(c);
    }
    // All shows' episode totals in one query, not one query per show.
    QHash<int, QVariantMap> counts;
    for (const QVariant &v : m_db.rows(QLatin1String(kShowCountsSql) + " WHERE missing=0 GROUP BY show_id")) {
        const QVariantMap r = v.toMap();
        counts.insert(r.value("show_id").toInt(), r);
    }
    for (const QVariant &v : m_db.rows("SELECT * FROM shows WHERE hidden=?", {hiddenOnly ? 1 : 0})) {
        const QVariantMap r = v.toMap();
        const auto it = counts.constFind(r.value("id").toInt());
        if (it == counts.constEnd())
            continue; // nothing on disk
        QVariantMap c = showCard(r, true, &*it);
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
    // sortTitle is the normalized title, the form the needle is in. Only the
    // matches are sorted.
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

// A film's page. A film in parts: the page is the film's (its first part's
// row), with the parts listed and Play going to the part under way.
QVariantMap Library::filmDetails(int id)
{
    const QList<int> partIds = filmParts(id);
    id = partIds.first();
    QHash<int, QVariantMap> partRows; // every part's row, in one query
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
    d.insert("overview", r.value("overview").toString());
    d["path"] = r.value("path");
    d["runtimeText"] = runtimeText(r.value("runtime").toInt());
    d["matched"] = r.value("meta_state").toInt() == MetaDone && r.value("tmdb_id").toInt() > 0;
    QVariantMap play = r;
    if (rows.size() > 1) {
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
            {"fanart", film.value("fanart")},
            {"runtime", runtimeText(minutesOf(p))},
            {"progress", progressOf(p)},
            {"watched", p.value("watched").toBool()},
        });
    return parts;
}

// The part Play starts: the one in progress (the latest played), else the
// first unwatched, else the first.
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

// A show's season tabs with their episodes: favourite episodes first (a
// tab of their own), then the regular seasons, specials last.
QVariantList Library::seasonTabs(int showId, const QVariantMap &show)
{
    QMap<int, QVariantList> bySeason;
    QVariantList favorites;
    for (const QVariant &v :
         m_db.rows("SELECT * FROM items WHERE show_id=? AND missing=0 ORDER BY season, episode, path", {showId})) {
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
            {"poster", fileUrl(sr.value("poster").toString())},
            {"episodes", eps},
            {"watched", allWatched(eps)},
        });
    }
    return seasons;
}

// The episode the big Play button plays: the one asked for (episodeId), else
// the one in progress, else the next after the last watched, else the first
// unwatched, else the first.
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
            "SELECT * FROM items WHERE show_id=? AND missing=0 AND watched=0 ORDER BY season=0, season, episode LIMIT 1",
            {showId});
    if (target.isEmpty())
        target
            = m_db.row("SELECT * FROM items WHERE show_id=? AND missing=0 ORDER BY season=0, season, episode LIMIT 1", {showId});
    return target;
}
