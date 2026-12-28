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
// Set to None by the user, so never a stand-in: 1 cover, 2 backdrop, 4 still.
int noneOf(const QVariantMap &r)
{
    const int locked = r.value("art_locked").toInt();
    int none = 0;
    for (const auto &[bit, column] : {std::pair{1, "poster"}, std::pair{2, "fanart"}, std::pair{4, "still"}})
        if ((locked & bit) && r.value(column).toString().isEmpty())
            none |= bit;
    return none;
}

bool matchesCollection(const QVariantMap &card, const QString &what)
{
    if (what == QLatin1String("all"))
        return true;
    return card.value("section").toString() == what;
}
} // namespace

QVariantList Library::browseGrid(const QString &what, const QVariantMap &opts)
{
    QVariantList out;
    for (const QVariant &v : collect(what))
        if (passesOptions(v.toMap(), opts))
            out.append(v);
    sortCards(out, opts.value("sort", "title").toString(), opts.value("reverse").toBool());
    return out;
}

CardList *Library::gridList(const QString &what, const QVariantMap &opts)
{
    // A cover on its way out may still read the old list.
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

QVariantMap Library::tabCounts(const QString &section, const QVariantList &tabs)
{
    QVariantMap out;
    const QVariantList cards = collect(section);
    for (const QVariant &v : tabs) {
        const QVariantMap tab = v.toMap();
        const QVariantMap opts = tab.value("opts").toMap();
        out.insert(tab.value("id").toString(), int(std::count_if(cards.cbegin(), cards.cend(), [&](const QVariant &c) {
                       return passesOptions(c.toMap(), opts);
                   })));
    }
    return out;
}

QVariantList Library::tabIdeas(const QString &section, const QVariantList &tabs)
{
    QVariantList ideas;
    const auto add = [&ideas](const QVariantMap &opts, int least) {
        ideas.append(QVariantMap{{"id", QString::number(ideas.size())}, {"opts", opts}, {"least", least}});
    };
    add({{"show", "favorites"}}, 1);
    add({{"show", "unwatched"}}, 1);
    if (section == QLatin1String("movies")) {
        add({{"under", 90}}, 2);
        add({{"under", 40}}, 1);
    }
    const QVariantMap facets = gridFacets(section);
    const auto mostCommon = [&](const QString &list, const QString &name, const QString &option, int max) {
        QVariantList found = facets.value(list).toList();
        std::stable_sort(found.begin(), found.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap().value("count").toInt() > b.toMap().value("count").toInt();
        });
        for (const QVariant &v : found.mid(0, max))
            add({{option, QVariantList{v.toMap().value(name)}}}, 2);
    };
    mostCommon("genres", "name", "genres", 3);
    mostCommon("decades", "decade", "decades", 2);

    QList<QVariantMap> have;
    for (const QVariant &v : tabs)
        have.append(AppSettings::filterOf(v.toMap().value("opts").toMap()));
    const QVariantMap counts = tabCounts(section, ideas);
    const qsizetype all = collect(section).size();
    QVariantList out;
    for (const QVariant &v : std::as_const(ideas)) {
        const QVariantMap idea = v.toMap();
        const int count = counts.value(idea.value("id").toString()).toInt(), least = idea.value("least").toInt();
        if (count < least || (least > 1 && count == all) || have.contains(AppSettings::filterOf(idea.value("opts").toMap())))
            continue;
        out.append(QVariantMap{{"opts", idea.value("opts")}, {"count", count}});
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

bool Library::isNewSince(qint64 since)
{
    return since > 0 && QDateTime::currentSecsSinceEpoch() - since < 30 * 24 * 3600;
}

void Library::markSeen(const QString &type, int id)
{
    // Quiet: the card already stopped looking new.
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
        {"poster", poster},
        {"fanart", fanart.isEmpty() && poster.isEmpty() && !(noneOf(r) & 2) ? frameUrl(r) : fanart},
        {"none", noneOf(r)},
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
    if (const int part = r.value("part").toInt(); part > 0)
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
        {"still", still.isEmpty() && !(none & 4) ? frameUrl(r) : still},
        {"framePending", still.isEmpty() && !(none & 4) && frameWanted(r)},
        {"none", none},
        {"frameItem", r.value("id")},
        {"fanart", artOf("shows", show, "fanart")},
        {"logo", artOf("shows", show, "logo")},
        {"overview",
         r.value("overview").toString().isEmpty() ? show.value("overview").toString() : r.value("overview").toString()},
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

// Given up. New episodes still bring it back.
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

struct FeaturedRow {
    QList<QPair<qint64, QVariantMap>> tiles;
    QSet<int> movies, shows;
    // The titles of the section. Null: any.
    std::unique_ptr<QSet<QString>> only;
    bool wants(const char *type, int id) const { return !only || only->contains(QLatin1String(type) + QString::number(id)); }
};

QVariantList Library::featured(int max, const QString &section)
{
    FeaturedRow row;
    if (section != QLatin1String("all")) {
        row.only = std::make_unique<QSet<QString>>();
        for (const QVariant &v : collect(section)) {
            const QVariantMap c = v.toMap();
            row.only->insert(c.value("type").toString() + c.value("id").toString());
        }
    }
    addResumeTiles(row, max);
    addRecentTiles(row, max);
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
    for (const QVariant &v : std::as_const(rows)) {
        const QVariantMap r = v.toMap();
        const QString art = artOf(r.value("tbl").toString(), r, "fanart");
        if (out.size() < max && !out.contains(art))
            out.append(art);
    }
    return out;
}

// A SQL LIMIT could leave the row short: parts and episodes share a tile.
void Library::takeRows(const QString &sql, int max, const std::function<bool(const QVariantMap &)> &add,
                       const std::function<bool(int)> &wanted)
{
    QSqlQuery q = m_db.exec(sql);
    const QSqlRecord rec = q.record();
    const int idAt = rec.indexOf("id");
    for (int added = 0; added < max && q.next();) {
        if (wanted && !wanted(q.value(idAt).toInt()))
            continue;
        QVariantMap r;
        for (int i = 0; i < rec.count(); ++i)
            r.insert(rec.fieldName(i), q.value(i));
        added += add(r) ? 1 : 0;
    }
}

QVariantMap Library::filmTile(FeaturedRow &row, int itemId)
{
    const int lead = leadOf(itemId);
    if (row.movies.contains(lead))
        return {};
    row.movies.insert(lead);
    const QVariantMap c = cachedCard("movie", lead);
    return c.isEmpty() ? filmCard(lead) : c;
}

void Library::addResumeTiles(FeaturedRow &row, int max)
{
    QHash<int, QVariantMap> showRows;
    takeRows("SELECT * FROM items WHERE missing=0 AND position>30 AND hidden=0 "
             "AND show_id NOT IN (SELECT id FROM shows WHERE hidden=1) ORDER BY last_played DESC",
             max, [&](const QVariantMap &r) {
                 const qint64 played = r.value("last_played").toLongLong();
                 QVariantMap c;
                 if (r.value("kind") == "movie") {
                     if (played <= r.value("featured_off").toLongLong() || !row.wants("movie", leadOf(r.value("id").toInt())))
                         return false;
                     // Another copy was finished since, or is under way.
                     const QList<int> last = copyPlayedLast(r.value("id").toInt());
                     if (!last.isEmpty() && !last.contains(r.value("id").toInt()))
                         return false;
                     c = filmTile(row, r.value("id").toInt());
                     if (c.isEmpty())
                         return false;
                 } else {
                     const int sid = r.value("show_id").toInt();
                     if (row.shows.contains(sid) || !row.wants("show", sid))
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
        if (lp <= off.value(c.value("showId").toInt()) || !row.wants("show", c.value("showId").toInt()))
            continue;
        row.shows.insert(c.value("showId").toInt());
        c["resume"] = true;
        row.tiles.append({lp, c});
    }
}

void Library::addRecentTiles(FeaturedRow &row, int max)
{
    auto arrived = [](const QVariantMap &r) { return qMax(r.value("added_at").toLongLong(), r.value("new_since").toLongLong()); };
    takeRows(
        "SELECT * FROM items WHERE kind='movie' AND missing=0 AND hidden=0 AND watched=0 "
        "ORDER BY MAX(added_at, new_since) DESC",
        max,
        [&](const QVariantMap &r) {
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
        },
        [&](int id) { return row.wants("movie", leadOf(id)); });
    takeRows(
        "SELECT * FROM shows WHERE hidden=0 AND id IN (SELECT show_id FROM items WHERE missing=0 AND watched=0) "
        "ORDER BY MAX(added_at, new_since) DESC",
        max,
        [&](const QVariantMap &r) {
            if (row.shows.contains(r.value("id").toInt()) || arrived(r) <= r.value("featured_off").toLongLong())
                return false;
            const QVariantMap c = cachedCard("show", r.value("id").toInt());
            row.tiles.append({arrived(r), c.isEmpty() ? showCard(r) : c});
            return true;
        },
        [&](int id) { return row.wants("show", id); });
}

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
        return c;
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
        const bool homeVideo = r.value("tmdb_id").toInt() <= 0 && !r.value("locked").toBool()
            && r.value("kind_lock").toString().isEmpty() && [&]() {
                   if (r.value("length_check").toInt() == 2)
                       return looksLikeHomeVideo(r);
                   const QString key = r.value("path").toString() + '|' + r.value("guess_year").toString();
                   auto it = m_homeVideo.find(key);
                   if (it == m_homeVideo.end())
                       it = m_homeVideo.insert(key, looksLikeHomeVideo(r) && !inMoviesFolder(r.value("path").toString()));
                   return *it;
               }();
        const QString where = section(r, homeVideo || inOtherRoot(r.value("path").toString(), other) ? "other" : "movies");
        c.insert("section", where);
        // No page worth opening (a phone video): A plays it.
        c.insert("playsDirectly", where == QLatin1String("other") && r.value("tmdb_id").toInt() <= 0);
        out.append(c);
    }
    // Two queries for all shows, not two per show.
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
        d["playTile"] = id;
        rows.clear();
        for (const int pid : filmParts(id))
            rows.append(m_db.row("SELECT * FROM items WHERE id=?", {pid}));
    }
    QVariantMap play = rows.first();
    if (const QList<QVariantMap> joined = joinedRows(id); !joined.isEmpty()) {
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
