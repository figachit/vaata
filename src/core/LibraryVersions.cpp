// The copies of one movie (4K and 1080p, on two drives): which files they are, which one plays, and what they share.
#include "Library.h"
#include "LibraryInternal.h"

#include "AppSettings.h"
#include "DiscInfo.h"
#include "FilenameParser.h"
#include "MediaProbe.h"
#include "MovieVersion.h"

#include <QFileInfo>
#include <QtConcurrent>
#include <algorithm>

using namespace LibraryInternal;

namespace {

bool isWatched(const QList<QVariantMap> &rows)
{
    return std::all_of(rows.cbegin(), rows.cend(), [](const QVariantMap &r) { return r.value("watched").toBool(); });
}

qint64 playedAt(const QList<QVariantMap> &rows)
{
    qint64 last = 0;
    for (const QVariantMap &r : rows)
        last = qMax(last, r.value("last_played").toLongLong());
    return last;
}

// Under way: a place in one of its files, or a film in parts watched up to some part.
bool isStarted(const QList<QVariantMap> &rows)
{
    qsizetype seen = 0;
    for (const QVariantMap &r : rows) {
        if (r.value("position").toDouble() > 30)
            return true;
        seen += r.value("watched").toBool() ? 1 : 0;
    }
    return seen > 0 && seen < rows.size();
}

// The copy as one file, for comparing: a film in parts has the size and length of all of them.
QVariantMap asOneFile(const QList<QVariantMap> &rows)
{
    QVariantMap out = rows.first();
    double seconds = 0;
    qint64 bytes = 0;
    for (const QVariantMap &r : rows) {
        seconds += r.value("duration").toDouble();
        bytes += r.value("size").toLongLong();
    }
    out["duration"] = seconds;
    out["size"] = bytes;
    return out;
}

// "copy" is only the mark another copy passed on.
bool isOwnMark(const QString &via)
{
    return via == QLatin1String("play") || via == QLatin1String("mark");
}

QString joined(const QList<int> &ids)
{
    QStringList out;
    for (const int id : ids)
        out << QString::number(id);
    return out.join(',');
}
} // namespace

// (A movie named by hand has an id of its own below 0, see setManualTitle.)
const Library::Movie *Library::movieOf(int id)
{
    if (!m_settings->groupVersions())
        return nullptr;
    if (m_movies.writes != m_db.writes()) {
        m_movies.list.clear();
        m_movies.index.clear();
        // Only the films with several files: most have one.
        QHash<int, QVariantMap> rows;
        QMap<int, QList<int>> byFilm;
        for (const QVariant &v : m_db.rows(
                 "SELECT id, part, tmdb_id, hidden, missing, watched, favorite, position, duration, runtime, last_played "
                 "FROM items WHERE kind='movie' AND tmdb_id IN (SELECT tmdb_id FROM items WHERE kind='movie' AND tmdb_id<>0 "
                 "GROUP BY tmdb_id HAVING COUNT(*)>1) ORDER BY id")) {
            const QVariantMap r = v.toMap();
            rows.insert(r.value("id").toInt(), r);
            byFilm[r.value("tmdb_id").toInt()].append(r.value("id").toInt());
        }
        for (const QList<int> &ids : std::as_const(byFilm)) {
            Movie m;
            for (const int item : ids) {
                const QVariantMap r = rows.value(item);
                m.favorite |= r.value("favorite").toBool();
                if (r.value("missing").toBool()) {
                    m.away.append(item);
                    // (Of a film in parts, this may be one of them: not the whole film.)
                    m.watched |= r.value("part").toInt() == 0 && r.value("watched").toBool();
                    continue;
                }
                const QList<int> parts = filmParts(item);
                if (parts.first() != item)
                    continue;
                Copy copy{parts, {}};
                for (const int part : parts)
                    copy.rows.append(rows.value(part));
                m.watched |= isWatched(copy.rows);
                (r.value("hidden").toBool() ? m.hidden : m.shown).append(copy);
            }
            if (m.shown.size() + m.hidden.size() + m.away.size() < 2)
                continue; // a film in parts, and no other copy
            for (const int item : ids)
                m_movies.index.insert(item, m_movies.list.size());
            m_movies.list.append(m);
        }
        m_movies.writes = m_db.writes();
    }
    const auto it = m_movies.index.constFind(id);
    return it == m_movies.index.constEnd() ? nullptr : &m_movies.list.at(*it);
}

QList<Library::Copy> Library::movieCopies(int id)
{
    if (const Movie *m = movieOf(id)) {
        if (!m->shown.isEmpty())
            return m->shown;
        if (!m->hidden.isEmpty())
            return m->hidden;
    }
    return {{filmParts(id), {}}};
}

QList<int> Library::movieIds(int id)
{
    const Movie *m = movieOf(id);
    if (!m)
        return filmParts(id);
    QList<int> ids = m->away;
    for (const auto &copies : {m->shown, m->hidden})
        for (const Copy &c : copies)
            ids += c.ids;
    return ids;
}

int Library::leadOf(int id)
{
    return movieCopies(id).constFirst().ids.constFirst();
}

QList<int> Library::copyPlayedLast(int id)
{
    const Movie *m = movieOf(id);
    const Copy *last = nullptr;
    qint64 at = 0;
    if (m)
        for (const Copy &c : m->shown)
            if (const qint64 played = playedAt(c.rows); played > at) {
                at = played;
                last = &c;
            }
    return last ? last->ids : QList<int>();
}

QList<int> Library::copyToPlay(int id)
{
    const QList<Copy> copies = movieCopies(id);
    if (copies.size() < 2)
        return copies.first().ids;
    const QList<int> last = copyPlayedLast(id);
    for (const Copy &c : copies)
        if (c.ids == last && isStarted(c.rows))
            return c.ids;
    return bestFirst(copies).constFirst().ids;
}

QList<Library::Copy> Library::bestFirst(QList<Copy> copies)
{
    QHash<int, QVariantMap> files;
    for (Copy &c : copies) {
        c.rows.clear();
        for (const int part : std::as_const(c.ids))
            c.rows.append(m_db.row("SELECT * FROM items WHERE id=?", {part}));
        files.insert(c.ids.first(), asOneFile(c.rows));
    }
    std::sort(copies.begin(), copies.end(), [&files](const Copy &a, const Copy &b) {
        return MovieVersion::better(files.value(a.ids.first()), files.value(b.ids.first()));
    });
    return copies;
}

// "movie": every copy, also hidden ones and those on drives that are away. "version": this one.
QString Library::titleIds(const QString &type, int id)
{
    return joined(type == QLatin1String("version") ? filmParts(id) : movieIds(id));
}

// What the copies share, on the card of the first.
void Library::addMovieState(QVariantMap &card, int id)
{
    const Movie *m = movieOf(id);
    if (!m)
        return;
    card["watched"] = m->watched;
    card["favorite"] = m->favorite;
    const QList<Copy> copies = movieCopies(id);
    if (copies.size() < 2)
        return;
    // The place of the copy played last, while it is under way.
    const QList<int> last = copyPlayedLast(id);
    FilmProgress p;
    for (const Copy &c : copies)
        if (c.ids == last && isStarted(c.rows))
            p = filmProgress(c.rows);
    card["progress"] = p.progress;
    card["resumable"] = p.resumable;
}

QVariantMap Library::versionName(const QList<QVariantMap> &rows)
{
    const QVariantMap &r = rows.first();
    const QString path = r.value("path").toString();
    const QFileInfo file(path);
    QString quality
        = MovieVersion::quality(r.value("video_width").toInt(), r.value("video_height").toInt(), r.value("hdr").toBool());
    if (quality.isEmpty() && r.value("quality_checked").toInt() == 2) {
        const QString type = file.suffix().toLower();
        if (type == QLatin1String("iso") || type == QLatin1String("img") || !FilenameParser::isVideoFile(path))
            quality = tr("Disc");
    }
    const QString edition = FilenameParser::edition(file.fileName(), QFileInfo(DiscInfo::filmFolder(path)).fileName());
    QStringList both{quality, edition};
    both.removeAll(QString());
    return {{"quality", quality},
            {"edition", edition},
            {"code", both.isEmpty() ? file.completeBaseName() : both.join(QStringLiteral(" · "))}};
}

QVariantList Library::versionTiles(const QList<Copy> &copies, const QVariantMap &film)
{
    QVariantList out;
    for (const Copy &c : bestFirst(copies)) {
        const QVariantMap file = asOneFile(c.rows);
        QVariantMap tile{
            {"id", c.ids.first()},
            {"type", "version"},
            {"episodeTitle", QString()},
            {"title", film.value("title")},
            {"still", frameUrl(file)},
            {"framePending", frameWanted(file)},
            {"frameItem", c.ids.first()},
            {"fanart", film.value("fanart")},
            {"runtime", runtimeText(qRound(file.value("duration").toDouble() / 60))},
            {"bytes", file.value("size")},
            {"drive", driveName(file.value("path").toString())},
            {"progress", filmProgress(c.rows).progress},
            {"watched", false}, // the movie is, not a file of it
            {"hidden", file.value("hidden").toBool()},
        };
        tile.insert(versionName(c.rows));
        out.append(tile);
    }
    return out;
}

// Watched to the end in one copy: the others are watched too, and keep their place.
void Library::shareWatched(int id)
{
    if (!movieOf(id) || m_db.scalar("SELECT MIN(watched) FROM items WHERE id IN (" + partList(id) + ")").toInt() == 0)
        return; // a film in parts may have more to come
    m_db.write("UPDATE items SET watched_via=CASE WHEN watched=1 THEN watched_via ELSE 'copy' END, watched=1 WHERE id IN ("
               + titleIds("movie", id) + ") AND id NOT IN (" + partList(id) + ")");
}

// A file that was just matched joins the copies already there: what was chosen for the movie holds for it too, and it doesn't
// make the movie new again.
void Library::joinMovie(int id, bool first)
{
    // Most films have one file: asked first, as this runs for every film TMDB answers for.
    if (m_db.scalar("SELECT COUNT(*) FROM items WHERE kind='movie' AND tmdb_id=(SELECT tmdb_id FROM items WHERE id=?)", {id})
            .toInt()
        < 2)
        return;
    const Movie *m = movieOf(id);
    if (!m)
        return;
    const QList<int> own = filmParts(id);
    QList<int> others = m->away;
    bool watched = false;
    for (const auto &copies : {m->shown, m->hidden})
        for (const Copy &c : copies)
            if (c.ids != own) {
                others += c.ids;
                watched |= isWatched(c.rows);
            }
    others.removeIf([&own](int other) { return own.contains(other); });
    if (others.isEmpty())
        return;
    const QString list = joined(others), mine = joined(own);
    watched |= m_db.scalar("SELECT MAX(watched) FROM items WHERE missing=1 AND part=0 AND id IN (" + list + ")").toBool();
    const QVariantMap s = m_db.row("SELECT MAX(favorite) AS favorite, MIN(hidden) AS hidden, MAX(category) AS category, "
                                   "MAX(featured_off) AS featured_off, MIN(added_at) AS added_at, MIN(new_since) AS new_since "
                                   "FROM items WHERE id IN ("
                                   + list + ")");
    m_db.write("UPDATE items SET favorite=MAX(favorite, ?), hidden=MAX(hidden, ?), category=COALESCE(NULLIF(category,''), ?), "
               "featured_off=?, added_at=MIN(added_at, ?), new_since=MIN(new_since, ?) WHERE id IN ("
                   + mine + ")",
               {s.value("favorite"), first ? s.value("hidden") : 0, s.value("category"), s.value("featured_off"),
                s.value("added_at"), s.value("new_since")});
    if (watched)
        m_db.write("UPDATE items SET watched=1, watched_via='copy' WHERE watched=0 AND id IN (" + mine + ")");
    // Pictures chosen by hand.
    const QVariantMap art = m_db.row("SELECT poster, poster_path, fanart, fanart_path, art_locked FROM items WHERE art_locked&3 "
                                     "AND id IN ("
                                     + list + ") ORDER BY id LIMIT 1");
    if (!art.isEmpty())
        m_db.write("UPDATE items SET poster=?, poster_path=?, fanart=?, fanart_path=?, art_locked=? WHERE id IN (" + mine + ")",
                   {art.value("poster"), art.value("poster_path"), art.value("fanart"), art.value("fanart_path"),
                    art.value("art_locked")});
}

void Library::leaveMovie(int id)
{
    const Movie *m = movieOf(id);
    if (!m)
        return;
    const bool favorite = m->favorite;
    const QList<int> own = filmParts(id);
    QList<int> others = movieIds(id);
    others.removeIf([&own](int other) { return own.contains(other); });
    if (others.isEmpty())
        return;
    const QString mine = joined(own), rest = joined(others);

    // What was chosen for the movie stays with it, also when only this file had it.
    const QVariantMap r
        = m_db.row("SELECT MAX(category) AS category, MAX(watched_via='mark') AS marked FROM items WHERE id IN (" + mine + ")");
    m_db.write("UPDATE items SET favorite=MAX(favorite, ?), category=COALESCE(NULLIF(category,''), ?) WHERE id IN (" + rest + ")",
               {favorite, r.value("category")});
    const QVariantMap art = m_db.row(
        "SELECT poster, poster_path, fanart, fanart_path, art_locked FROM items WHERE art_locked&3 AND id IN (" + mine + ")");
    if (!art.isEmpty())
        m_db.write("UPDATE items SET poster=?, poster_path=?, fanart=?, fanart_path=?, art_locked=? WHERE (art_locked&3)=0 "
                   "AND id IN ("
                       + rest + ")",
                   {art.value("poster"), art.value("poster_path"), art.value("fanart"), art.value("fanart_path"),
                    art.value("art_locked")});
    // A mark set by hand is the movie's. One earned by playing this file isn't: that was the other movie.
    if (r.value("marked").toBool())
        m_db.write("UPDATE items SET watched_via='mark' WHERE watched=1 AND watched_via='copy' AND id=?", {others.first()});
    bool earned = false;
    for (const int other : std::as_const(others))
        earned |= isOwnMark(m_db.scalar("SELECT watched_via FROM items WHERE id=?", {other}).toString());
    if (!earned)
        m_db.write("UPDATE items SET watched=0, watched_via='' WHERE watched_via='copy' AND id IN (" + rest + ")");

    m_db.write("UPDATE items SET watched=0, watched_via='' WHERE watched_via<>'play' AND id IN (" + mine + ")");
    m_db.write("UPDATE items SET favorite=0, hidden=0, category='', featured_off=0, poster=NULL, fanart=NULL, fanart_path=NULL, "
               "art_locked=0, refreshed_at=0 WHERE id IN ("
               + mine + ")");
}

int Library::moviesWithout(const QList<int> &items)
{
    QSet<int> movies;
    for (const int item : items) {
        const Movie *m = movieOf(item);
        bool another = false;
        const QList<Copy> here = m ? m->shown + m->hidden : QList<Copy>();
        for (const Copy &c : here)
            another |= !items.contains(c.ids.first());
        if (!another) {
            const QList<int> ids = m ? movieIds(item) : QList<int>{item};
            movies.insert(*std::min_element(ids.cbegin(), ids.cend()));
        }
    }
    return int(movies.size());
}

void Library::nextQuality(int firstId)
{
    if (firstId > 0)
        m_qualityFirst = firstId;
    if (m_readingQuality || m_playing || !m_settings->groupVersions())
        return;
    QVariantMap next;
    for (const QVariant &v : m_db.rows(
             "SELECT id, path FROM items WHERE kind='movie' AND missing=0 AND quality_checked=0 AND tmdb_id IN (SELECT tmdb_id "
             "FROM items WHERE kind='movie' AND tmdb_id<>0 GROUP BY tmdb_id HAVING COUNT(*)>1) "
             "ORDER BY tmdb_id=(SELECT tmdb_id FROM items WHERE id=?) DESC, id",
             {m_qualityFirst}))
        if (!m_qualityTried.contains(v.toMap().value("id").toInt())) {
            next = v.toMap();
            break;
        }
    if (next.isEmpty()) {
        m_qualityFirst = 0;
        return;
    }
    m_readingQuality = true;
    const int id = next.value("id").toInt();
    m_qualityTried.insert(id);
    QtConcurrent::run(&m_framePool, [path = next.value("path").toString()]() {
        return QFileInfo::exists(path) ? MediaProbe::probe(path) : QVariantMap();
    }).then(this, [this, id](const QVariantMap &file) {
        m_readingQuality = false;
        if (!file.isEmpty()) {
            const QVariantMap video = file.value("video").toList().value(0).toMap();
            m_db.write("UPDATE items SET video_width=?, video_height=?, hdr=?, bitrate=?, "
                       "duration=CASE WHEN ?>0 THEN ? ELSE duration END, quality_checked=? WHERE id=?",
                       {video.value("width").toInt(), video.value("height").toInt(), video.value("hdr").toBool(),
                        file.value("bitrate").toLongLong(), file.value("duration").toDouble(), file.value("duration").toDouble(),
                        file.contains("container") ? 1 : 2, id});
            // An open page fills in soon; a whole library quietly.
            if (m_qualityFirst > 0)
                scheduleChanged();
            else
                scheduleBackgroundChanged();
        }
        nextQuality();
    });
}
