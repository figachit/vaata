// Watching: what to play next, progress, watch state, play history, and a title's own flags.
#include "Library.h"
#include "LibraryInternal.h"

#include "AppSettings.h"
#include "BlackBorders.h"
#include "DiscInfo.h"
#include "FileHash.h"
#include "FilenameParser.h"
#include "FrameGrabber.h"
#include "IntroFinder.h"
#include "JoinedFilm.h"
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

void Library::setTitleColumn(const QString &type, int id, const QString &column, const QVariant &value)
{
    if (type == "movie" || type == "version")
        m_db.write("UPDATE items SET " + column + "=? WHERE id IN (" + titleIds(type, id) + ")", {value});
    else
        m_db.write("UPDATE shows SET " + column + "=? WHERE id=?", {value, showIdOf(type, id)});
    scheduleChanged();
}

void Library::setHidden(const QString &type, int id, bool hidden)
{
    setTitleColumn(type, id, QStringLiteral("hidden"), hidden ? 1 : 0);
}

void Library::removeFromFeatured(const QString &type, int id)
{
    setTitleColumn(type, id, QStringLiteral("featured_off"), QDateTime::currentSecsSinceEpoch());
}

void Library::setCategory(const QString &type, int id, const QString &category)
{
    setTitleColumn(type, id, QStringLiteral("category"), category);
}

// --- Playback state ---
QList<QVariantMap> Library::joinedRows(int itemId)
{
    const QList<int> ids = filmParts(itemId);
    if (ids.size() < 2 || !m_settings->joinParts())
        return {};
    QList<QVariantMap> rows;
    for (const int id : ids)
        rows.append(m_db.row("SELECT * FROM items WHERE id=?", {id}));
    return playsJoined(rows) ? rows : QList<QVariantMap>();
}

bool Library::playsJoined(const QList<QVariantMap> &rows) const
{
    return m_settings->joinParts() && rows.size() > 1 && std::all_of(rows.cbegin(), rows.cend(), [](const QVariantMap &r) {
               return JoinedFilm::canJoin(r.value("path").toString());
           });
}

QString Library::sameTrack(const QVariantList &files, const QString &type, int from, int to, const QString &id)
{
    return JoinedFilm::sameTrack(files, type, from, to, id);
}

// Each part keeps its own place, so nothing is lost when a part goes away or the setting is switched off. The film's is the
// one under way, after the parts before it.
double Library::joinedPosition(const QList<QVariantMap> &rows)
{
    const QVariantMap at = partToPlay(rows);
    double before = 0;
    for (const QVariantMap &r : rows) {
        if (r.value("id") == at.value("id"))
            break;
        before += r.value("duration").toDouble();
    }
    return before + at.value("position").toDouble();
}

void Library::requestJoined(int itemId)
{
    struct File {
        int id = 0;
        JoinedFilm::Part part;
    };
    struct Result {
        QList<File> files;
        QString url, plainUrl;
        QVariantList tracks;
    };
    QList<File> files;
    for (const QVariantMap &r : joinedRows(itemId))
        files.append({r.value("id").toInt(), {r.value("path").toString(), 0, tr("Part %1").arg(r.value("part").toInt())}});
    const QString blank = m_framesDir + QStringLiteral("/blank.srt");
    auto *watcher = new QFutureWatcher<Result>(this);
    connect(watcher, &QFutureWatcher<Result>::finished, this, [this, watcher, itemId]() {
        watcher->deleteLater();
        const Result result = watcher->result();
        QVariantList list;
        double start = 0;
        for (const File &f : result.files) {
            // Kept, so the film's place is right on its page too. Only when it changed: a write renews the cards.
            if (std::abs(m_db.scalar("SELECT duration FROM items WHERE id=?", {f.id}).toDouble() - f.part.seconds) > 0.01)
                m_db.write("UPDATE items SET duration=? WHERE id=?", {f.part.seconds, f.id});
            list.append(QVariantMap{{"id", f.id}, {"path", f.part.path}, {"start", start}});
            start += f.part.seconds;
        }
        m_joined = list;
        QList<QVariantMap> rows; // of the files that are there
        for (const QVariantMap &r : joinedRows(itemId))
            if (std::any_of(list.cbegin(), list.cend(),
                            [&r](const QVariant &f) { return f.toMap().value("id") == r.value("id"); }))
                rows.append(r);
        emit joinedReady(itemId,
                         {{"url", result.url},
                          {"plainUrl", result.plainUrl},
                          {"position", rows.isEmpty() ? 0.0 : joinedPosition(rows)},
                          {"files", list},
                          {"tracks", result.tracks}});
    });
    watcher->setFuture(QtConcurrent::run([files, blank]() {
        Result out;
        QList<JoinedFilm::Part> parts;
        QStringList paths;
        for (File f : files) {
            f.part.seconds = MediaProbe::duration(f.part.path);
            // One that is gone or damaged is left out: mpv plays none of them otherwise.
            if (f.part.seconds <= 0) {
                qWarning() << "Left out of the film:" << f.part.path;
                continue;
            }
            out.files.append(f);
            parts.append(f.part);
            paths.append(f.part.path);
            out.tracks.append(QVariant(MediaProbe::tracks(f.part.path)));
        }
        if (!JoinedFilm::tracksDiffer(out.tracks))
            out.tracks.clear();
        if (parts.isEmpty())
            return out;
        out.plainUrl = JoinedFilm::url(parts);
        if (QFile f(blank); !f.exists() && f.open(QIODevice::WriteOnly))
            f.write("1\n00:00:00,000 --> 00:00:00,001\n\xe2\x80\x8b\n"); // a zero-width space
        out.url = JoinedFilm::url(parts, JoinedFilm::subtitles(paths), blank);
        return out;
    }));
}

QVariantMap Library::playInfo(int itemId)
{
    QVariantMap r = m_db.row("SELECT * FROM items WHERE id=?", {itemId});
    if (r.isEmpty())
        return {};
    const QList<QVariantMap> joined = joinedRows(itemId);
    if (!joined.isEmpty()) {
        r = joined.first();
        itemId = r.value("id").toInt();
    }
    QVariantMap out{
        {"id", itemId},
        {"path", r.value("path")},
        {"position", r.value("position").toDouble()},
        {"duration", r.value("duration").toDouble()},
        {"subDelay", r.value("sub_delay").toDouble()},
        {"sid", r.value("sid").toString()},
        {"aid", r.value("aid").toString()},
        {"subFile", r.value("sub_file").toString()},
        {"fill", r.value("fill").toBool()},
        {"kind", r.value("kind")},
        {"nextId", nextEpisode(itemId)},
        {"prevId", prevEpisode(itemId)},
        {"season", r.value("kind") == "episode" ? r.value("season").toInt() : 0},
        {"episode", r.value("kind") == "episode" ? r.value("episode").toInt() : 0},
        {"showId", r.value("show_id").toInt()},
    };
    if (r.value("kind") == "episode") {
        const QVariantMap show = showRow(r.value("show_id").toInt());
        out["fill"] = show.value("fill").toBool();
        const QVariantMap c = episodeCard(r, show);
        out["title"] = c.value("title");
        out["subtitle"] = c.value("subtitle");
        out["searchTitle"] = c.value("title");
        out["still"] = c.value("still");
        out["code"] = c.value("code");
        out["episodeTitle"] = c.value("episodeTitle");
        out["logo"] = c.value("logo");
    } else {
        out["title"] = displayTitle(r);
        out["subtitle"] = displayYear(r) > 0 ? QString::number(displayYear(r)) : QString();
        out["logo"] = artOf("items", r, "logo");
        out["movieId"] = leadOf(itemId); // whose card shows it
        if (!joined.isEmpty()) {
            out["joined"] = true;
            out["position"] = joinedPosition(joined);
            out["duration"] = std::accumulate(joined.cbegin(), joined.cend(), 0.0, [](double sum, const QVariantMap &p) {
                return sum + p.value("duration").toDouble();
            });
            // Downloaded subtitles are for the whole film, so they are looked for by title and not named after one part
            // (nor is one saved for a part, before the parts were joined, put over the whole film).
            const QString path = r.value("path").toString();
            QString name = out.value("title").toString();
            out["subtitlesFor"] = DiscInfo::filmFolder(path) + QLatin1Char('/') + name.replace(QLatin1Char('/'), QLatin1Char('-'))
                + QStringLiteral(".mkv");
            if (QFileInfo(r.value("sub_file").toString()).fileName().startsWith(QFileInfo(path).completeBaseName()))
                out["subFile"] = QString();
        } else if (const int part = r.value("part").toInt(); part > 0 && filmParts(itemId).size() > 1) {
            out["part"] = part;
            out["parts"] = int(filmParts(itemId).size());
            out["code"] = tr("Part %1").arg(part);
            out["still"] = frameUrl(r);
        }
    }
    return out;
}

// Where an episode comes in its show, as the queries below count it. Halves of one episode ("S01E01a") follow each other.
static int episodeOrder(const QVariantMap &r)
{
    return (r.value("season").toInt() * 10000 + r.value("episode").toInt()) * 10 + r.value("part").toInt();
}

int Library::nextEpisode(int itemId)
{
    const QVariantMap r = m_db.row("SELECT show_id, season, episode, part, kind FROM items WHERE id=?", {itemId});
    if (r.value("kind") == "movie") {
        // A film in parts: the next part, as the next episode would be. Joined, it has none.
        const QList<int> parts = joinedRows(itemId).isEmpty() ? filmParts(itemId) : QList<int>();
        const qsizetype i = parts.indexOf(itemId);
        return i >= 0 && i + 1 < parts.size() ? parts.at(i + 1) : -1;
    }
    if (r.value("kind") != "episode")
        return -1;
    const QVariant next
        = m_db.scalar("SELECT id FROM items WHERE show_id=? AND missing=0 AND season>0 AND ((season*10000+episode)*10+part) > ? "
                      "ORDER BY season, episode, part LIMIT 1",
                      {r.value("show_id"), episodeOrder(r)});
    return next.isValid() ? next.toInt() : -1;
}

int Library::prevEpisode(int itemId)
{
    const QVariantMap r = m_db.row("SELECT show_id, season, episode, part, kind FROM items WHERE id=?", {itemId});
    if (r.value("kind") == "movie") {
        const QList<int> parts = joinedRows(itemId).isEmpty() ? filmParts(itemId) : QList<int>();
        const qsizetype i = parts.indexOf(itemId);
        return i > 0 ? parts.at(i - 1) : -1;
    }
    if (r.value("kind") != "episode")
        return -1;
    // Specials (season 0) are skipped, as in nextEpisode(), so both walk the same list.
    if (r.value("season").toInt() <= 0)
        return -1;
    const QVariant prev
        = m_db.scalar("SELECT id FROM items WHERE show_id=? AND missing=0 AND season>0 AND ((season*10000+episode)*10+part) < ? "
                      "ORDER BY season DESC, episode DESC, part DESC LIMIT 1",
                      {r.value("show_id"), episodeOrder(r)});
    return prev.isValid() ? prev.toInt() : -1;
}

// `rows`: the parts that are playing. The ones before the place count as watched, the ones after it as not started, unless the
// whole film was watched already (watching it again leaves that).
bool Library::saveJoinedProgress(const QList<QVariantMap> &rows, double position, double duration)
{
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    const bool was = std::all_of(rows.cbegin(), rows.cend(), [](const QVariantMap &r) { return r.value("watched").toBool(); });
    const bool finished = duration > 0 && position / duration >= kWatchedThreshold;
    qsizetype at = 0;
    for (qsizetype i = 0; i < rows.size(); ++i)
        if (position >= rows.at(i).value("start").toDouble())
            at = i;
    for (qsizetype i = 0; i < rows.size(); ++i) {
        const QVariantMap &r = rows.at(i);
        const bool watched = was || finished || i < at;
        const double local = i == at && !finished ? position - r.value("start").toDouble() : 0;
        const double place = local < 10 ? 0 : local;
        const bool newly = watched && !r.value("watched").toBool();
        if (i != at && !newly && !finished && watched == r.value("watched").toBool() && r.value("position").toDouble() == 0)
            continue; // as it was: this runs every few seconds
        m_db.write(
            "UPDATE items SET watched=?, watched_via=CASE WHEN ? THEN 'play' WHEN ? THEN watched_via ELSE '' END, position=?, "
            "last_played=?, play_count=play_count+? WHERE id=?",
            {watched, newly || finished, watched, place, now, newly ? 1 : 0, r.value("id")});
    }
    if (finished)
        shareWatched(rows.first().value("id").toInt());
    scheduleChanged();
    return finished && !was;
}

bool Library::saveProgress(int itemId, double position, double duration)
{
    // The files joined last are the ones playing; one that was left out keeps its place.
    if (!m_joined.isEmpty()) {
        QList<QVariantMap> playing;
        for (QVariantMap r : joinedRows(itemId))
            for (const QVariant &f : std::as_const(m_joined))
                if (f.toMap().value("id") == r.value("id")) {
                    r["start"] = f.toMap().value("start");
                    playing.append(r);
                }
        if (!playing.isEmpty())
            return saveJoinedProgress(playing, position, duration);
    }
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    if (duration > 0 && position / duration >= kWatchedThreshold) {
        const bool was = m_db.scalar("SELECT watched FROM items WHERE id=?", {itemId}).toBool();
        // Played to the end: watched by playing, whatever it was before.
        m_db.write("UPDATE items SET watched=1, watched_via='play', position=0, duration=?, last_played=?, "
                   "play_count=play_count+? WHERE id=?",
                   {duration, now, was ? 0 : 1, itemId});
        shareWatched(itemId);
        scheduleChanged();
        return !was;
    }
    m_db.write("UPDATE items SET position=?, duration=?, last_played=? WHERE id=?",
               {position < 10 ? 0.0 : position, duration, now, itemId});
    scheduleChanged();
    return false;
}

void Library::recordSession(int itemId, double seconds, bool completed)
{
    // A peek (under half a minute) isn't a viewing.
    if (itemId <= 0 || seconds < 30)
        return;
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    m_db.writeQuiet("INSERT INTO plays(item_id, at, seconds, completed) VALUES(?,?,?,?)",
                    {itemId, now - qint64(seconds), seconds, completed});
}

QVariantMap Library::stats(qint64 since)
{
    QVariantMap out;
    // Watched titles, by how: played (to the end, in the app) or marked.
    const QVariantMap w = m_db.row(
        "SELECT COUNT(DISTINCT CASE WHEN kind='movie' AND watched_via='play' THEN COALESCE(NULLIF(tmdb_id,0),-id) END) "
        "AS mp, "
        "COUNT(DISTINCT CASE WHEN kind='movie' AND watched_via='mark' THEN COALESCE(NULLIF(tmdb_id,0),-id) END) AS mm, "
        "SUM(kind='episode' AND watched_via='play') AS ep, SUM(kind='episode' AND watched_via='mark') AS em "
        "FROM items WHERE watched=1 AND (?=0 OR last_played>=?)",
        {since, since});
    out["moviesPlayed"] = w.value("mp").toInt();
    out["moviesMarked"] = w.value("mm").toInt();
    out["episodesPlayed"] = w.value("ep").toInt();
    out["episodesMarked"] = w.value("em").toInt();
    out["showsPlayed"] = m_db.scalar("SELECT COUNT(DISTINCT show_id) FROM items WHERE kind='episode' AND watched_via='play' "
                                     "AND (?=0 OR last_played>=?)",
                                     {since, since})
                             .toInt();
    // Shows finished: every episode watched, at least one of them played.
    out["showsFinished"] = m_db.scalar("SELECT COUNT(*) FROM (SELECT show_id FROM items WHERE kind='episode' AND missing=0 "
                                       "GROUP BY show_id HAVING MIN(watched)=1 AND SUM(watched_via='play')>0)")
                               .toInt();

    // Time actually spent watching, and on what.
    const QVariantList sessions
        = m_db.rows("SELECT p.seconds, p.item_id, i.kind, i.genres, i.year, i.directors, s.genres AS sgenres, s.year AS syear, "
                    "s.creators FROM plays p JOIN items i ON i.id=p.item_id LEFT JOIN shows s ON s.id=i.show_id "
                    "WHERE ?=0 OR p.at>=?",
                    {since, since});
    double total = 0;
    QHash<QString, double> genres, decades;
    // director -> movies of theirs played.
    QHash<QString, QSet<int>> directors;
    for (const QVariant &v : sessions) {
        const QVariantMap r = v.toMap();
        const double secs = r.value("seconds").toDouble();
        total += secs;
        const bool movie = r.value("kind") == QLatin1String("movie");
        const QString g = movie ? r.value("genres").toString() : r.value("sgenres").toString();
        for (const QString &name : g.split(QStringLiteral(", "), Qt::SkipEmptyParts))
            genres[name] += secs;
        const int year = movie ? r.value("year").toInt() : r.value("syear").toInt();
        if (year > 0)
            decades[QString::number(year / 10 * 10)] += secs;
        if (movie)
            for (const QString &d : r.value("directors").toString().split(kCreditSeparator, Qt::SkipEmptyParts))
                directors[d].insert(r.value("item_id").toInt());
    }
    auto top = [](const QHash<QString, double> &h) {
        QString best;
        double most = 0;
        for (auto it = h.cbegin(); it != h.cend(); ++it)
            if (it.value() > most) {
                most = it.value();
                best = it.key();
            }
        return best;
    };
    out["hours"] = total / 3600.0;
    out["sessions"] = sessions.size();
    out["topGenre"] = top(genres);
    out["topDecade"] = top(decades).isEmpty() ? 0 : top(decades).toInt();
    // The top director needs two or more films played.
    QString director;
    qsizetype most = 1;
    for (auto it = directors.cbegin(); it != directors.cend(); ++it)
        if (it.value().size() > most) {
            most = it.value().size();
            director = it.key();
        }
    out["topDirector"] = director;
    out["topDirectorMovies"] = director.isEmpty() ? 0 : int(most);
    out["firstPlayed"] = m_db.scalar("SELECT MIN(at) FROM plays").toLongLong();
    return out;
}

void Library::saveTrackPrefs(int itemId, const QString &sid, const QString &aid, double subDelay, const QString &subFile)
{
    m_db.writeQuiet("UPDATE items SET sid=?, aid=?, sub_delay=?, sub_file=? WHERE id=?", {sid, aid, subDelay, subFile, itemId});
}

void Library::setFill(int itemId, bool fill)
{
    const QVariantMap r = m_db.row("SELECT kind, show_id FROM items WHERE id=?", {itemId});
    if (r.isEmpty())
        return;
    if (r.value("kind") == "episode")
        m_db.writeQuiet("UPDATE shows SET fill=? WHERE id=?", {fill ? 1 : 0, r.value("show_id")});
    else
        m_db.writeQuiet("UPDATE items SET fill=? WHERE id IN (" + partList(itemId) + ")", {fill ? 1 : 0});
}

void Library::requestCrop(int itemId)
{
    const QString path = m_db.scalar("SELECT path FROM items WHERE id=?", {itemId}).toString();
    if (path.isEmpty())
        return;
    auto *watcher = new QFutureWatcher<QString>(this);
    connect(watcher, &QFutureWatcher<QString>::finished, this, [this, watcher, itemId]() {
        emit cropFound(itemId, watcher->result());
        watcher->deleteLater();
    });
    watcher->setFuture(QtConcurrent::run([path]() { return BlackBorders::detect(path); }));
}

namespace {
// What is kept of an episode's intro and credits, as segmentsFound gives it: -1 where none was found, or none by this
// version of the finder; the votes say how many compared episodes found it (-1 not looked for).
QVariantMap segmentsOf(const QVariantMap &r)
{
    const bool current = r.value("segments_version").toInt() == IntroFinder::kVersion;
    QVariantMap out;
    for (const char *part : {"intro", "credits"}) {
        const QString p = QString::fromLatin1(part);
        const int votes = current ? r.value(p + "_votes", -1).toInt() : -1;
        out[p + "Votes"] = votes;
        out[p + "Start"] = votes > 0 ? r.value(p + "_start", -1) : -1;
        out[p + "End"] = votes > 0 ? r.value(p + "_end", -1) : -1;
    }
    return out;
}
} // namespace

void Library::requestSegments(int itemId)
{
    const QVariantMap r = m_db.row("SELECT path, kind, show_id, season, episode, intro_start, intro_end, credits_start, "
                                   "credits_end, intro_votes, credits_votes, segments_version, segments_checked FROM "
                                   "items WHERE id=?",
                                   {itemId});
    if (r.value("kind") != "episode" || r.value("show_id").toInt() <= 0)
        return;
    const QVariantList others = m_db.rows("SELECT id, path, episode FROM items WHERE kind='episode' AND missing=0 AND "
                                          "show_id=? AND season=? AND id<>?",
                                          {r.value("show_id"), r.value("season"), itemId});
    SegmentJob job;
    job.itemId = itemId;
    job.episodes = int(others.size()) + 1;
    job.mine = segmentsOf(r);
    // A part is looked for when it never was, or when nothing or only one episode backed it while the season had fewer
    // episodes: more of them may now agree.
    const int checked = r.value("segments_checked").toInt();
    for (const auto &[key, part] : {std::pair{"introVotes", IntroFinder::Intro}, {"creditsVotes", IntroFinder::Credits}}) {
        const int votes = job.mine.value(key).toInt();
        if (votes < 0 || (votes < 2 && checked < job.episodes))
            job.parts |= part;
    }
    // Only the episode asked for last is analysed: the others' steps stop, and are taken up when they are played again.
    for (auto it = m_segmentJobs.cbegin(); it != m_segmentJobs.cend(); ++it)
        if (it.key() != itemId)
            *it.value() = true;
    // Nothing to look for, or already being looked for (played again meanwhile): what is kept so far.
    // (A job stopped for another episode still holds its place until its step returns: a new one starts beside it.)
    const auto running = m_segmentJobs.value(itemId);
    if (job.parts == 0 || others.isEmpty() || (running && !*running)) {
        QMetaObject::invokeMethod(
            this, [this, itemId, found = job.mine]() { emit segmentsFound(itemId, found); }, Qt::QueuedConnection);
        return;
    }
    job.cancel = std::make_shared<std::atomic_bool>(false);
    m_segmentJobs.insert(itemId, job.cancel);
    // The nearest episodes by number: the same season's intro, before a later one may change it.
    QList<QVariantMap> near;
    for (const QVariant &v : others)
        near.append(v.toMap());
    const int episode = r.value("episode").toInt();
    std::stable_sort(near.begin(), near.end(), [episode](const QVariantMap &x, const QVariantMap &y) {
        return qAbs(x.value("episode").toInt() - episode) < qAbs(y.value("episode").toInt() - episode);
    });
    job.path = r.value("path").toString();
    for (const QVariantMap &n : near.mid(0, 3)) {
        job.neighbours.append(n.value("path").toString());
        job.ids.insert(job.neighbours.last(), n.value("id").toInt());
    }
    job.ids.insert(job.path, itemId);
    // What is kept already (an intro saved on the way through a neighbour) comes at once, not after the step.
    QMetaObject::invokeMethod(
        this, [this, itemId, found = job.mine]() { emit segmentsFound(itemId, found); }, Qt::QueuedConnection);
    findSegments(job);
}

// Its place among the jobs, unless a new job for the same episode has taken it.
void Library::forgetSegmentJob(const SegmentJob &job)
{
    if (m_segmentJobs.value(job.itemId) == job.cancel)
        m_segmentJobs.remove(job.itemId);
}

// One step: the first part still to look for, then the next step for the rest, each answered as it comes.
void Library::findSegments(SegmentJob job)
{
    struct Step {
        int part = 0; // looked for in this step, 0 for none
        int rest = 0; // left for the next steps
        QHash<QString, IntroFinder::Found> found;
        bool allThere = true; // every file compared was there (not a share that isn't mounted yet)
    };
    auto *watcher = new QFutureWatcher<Step>(this);
    connect(watcher, &QFutureWatcher<Step>::finished, this, [this, watcher, job]() mutable {
        watcher->deleteLater();
        const Step step = watcher->result();
        // Stopped: what it has is cut short, and isn't kept.
        if (m_stopping || *job.cancel) {
            forgetSegmentJob(job);
            return;
        }
        if (step.part != 0)
            keepSegments(job, step.part, step.found, step.allThere);
        if (step.part != 0) {
            const IntroFinder::Found mine = step.found.value(job.path);
            const bool intro = step.part == IntroFinder::Intro;
            const IntroFinder::Range &range = intro ? mine.intro : mine.credits;
            const QString p = intro ? QStringLiteral("intro") : QStringLiteral("credits");
            job.mine[p + "Votes"] = range.valid() ? (intro ? mine.introVotes : mine.creditsVotes) : (step.allThere ? 0 : -1);
            job.mine[p + "Start"] = range.valid() ? range.start : -1.0;
            job.mine[p + "End"] = range.valid() ? range.end : -1.0;
        }
        emit segmentsFound(job.itemId, job.mine);
        job.parts = step.rest;
        job.checkChapters = false;
        if (job.parts != 0)
            findSegments(job);
        else
            forgetSegmentJob(job);
    });
    watcher->setFuture(QtConcurrent::run(&m_introPool, [job]() {
        Step s;
        if (*job.cancel)
            return s;
        int parts = job.parts;
        // What the chapters name, the player takes from them: not looked for.
        if (job.checkChapters)
            parts &= ~IntroFinder::namedParts(job.path);
        s.part = (parts & IntroFinder::Intro) ? IntroFinder::Intro : (parts & IntroFinder::Credits);
        s.rest = parts & ~s.part;
        if (s.part == 0)
            return s;
        s.found = IntroFinder::find(job.path, job.neighbours, job.cancel.get(), s.part);
        s.allThere = QFileInfo::exists(job.path)
            && std::all_of(job.neighbours.cbegin(), job.neighbours.cend(), [](const QString &n) { return QFileInfo::exists(n); });
        return s;
    }));
} // NOLINT(clang-analyzer-cplusplus.NewDeleteLeaks): the watcher is the library's child and deletes itself when done

// Saves one part: the episode's answer, and the neighbours' that agreed, where nothing was looked for in them yet.
void Library::keepSegments(const SegmentJob &job, int part, const QHash<QString, IntroFinder::Found> &found, bool allThere)
{
    const bool intro = part == IntroFinder::Intro;
    const QString p = intro ? QStringLiteral("intro") : QStringLiteral("credits");
    const QString other = intro ? QStringLiteral("credits") : QStringLiteral("intro");
    // Saved by another version: the other part is looked for again too.
    const QString set = QStringLiteral("UPDATE items SET %1_start=?, %1_end=?, %1_votes=?, %2_votes=CASE WHEN "
                                       "segments_version=? THEN %2_votes ELSE -1 END, segments_version=?")
                            .arg(p, other);
    for (auto it = found.cbegin(); it != found.cend(); ++it) {
        const int id = job.ids.value(it.key());
        const IntroFinder::Found &f = it.value();
        const IntroFinder::Range &range = intro ? f.intro : f.credits;
        const int votes = range.valid() ? (intro ? f.introVotes : f.creditsVotes) : 0;
        const QVariantList binds = {range.valid() ? range.start : -1.0, range.valid() ? range.end : -1.0, votes,
                                    IntroFinder::kVersion, IntroFinder::kVersion};
        if (id == job.itemId) {
            // Nothing found while a file was missing says nothing: looked for again next time.
            if (votes == 0 && !allThere)
                continue;
            m_db.writeQuiet(set + QStringLiteral(", segments_checked=? WHERE id=?"), binds + QVariantList{job.episodes, id});
        } else if (votes > 0) {
            m_db.writeQuiet(set + QStringLiteral(" WHERE id=? AND (%1_votes<0 OR segments_version<>?)").arg(p),
                            binds + QVariantList{id, IntroFinder::kVersion});
        }
    }
}

void Library::setWatched(const QString &type, int id, bool watched)
{
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    // Marked by hand. A title already watched by playing keeps that. Unmarking clears it. A movie's other copies only follow.
    const QString via = QStringLiteral("watched_via=CASE WHEN ? THEN (CASE WHEN watched=1 THEN watched_via%1 ELSE 'mark' END) "
                                       "ELSE '' END")
                            .arg(type != "movie" || !movieOf(id)
                                     ? QString()
                                     : " WHEN id NOT IN (" + partList(copyToPlay(id).constFirst()) + ") THEN 'copy'");
    if (type == "show")
        m_db.write("UPDATE items SET " + via
                       + ", watched=?, position=0, last_played=CASE WHEN ? THEN ? ELSE last_played END "
                         "WHERE show_id=?",
                   {watched, watched, watched, now, id});
    else // a film in parts: all of them ("episode" is one part, from its tile)
        m_db.write("UPDATE items SET " + via
                       + ", watched=?, position=0, last_played=CASE WHEN ? THEN ? ELSE last_played END WHERE id IN ("
                       + (type == "movie" ? titleIds(type, id) : QString::number(id)) + ")",
                   {watched, watched, watched, now});
    scheduleChanged();
}

void Library::setSeasonWatched(int showId, int season, bool watched)
{
    // Set last_played as setWatched() does, so the show moves up in Continue watching.
    m_db.write("UPDATE items SET watched_via=CASE WHEN ? THEN (CASE WHEN watched=1 THEN watched_via ELSE 'mark' END) "
               "ELSE '' END, watched=?, position=0, last_played=CASE WHEN ? THEN ? ELSE last_played END "
               "WHERE show_id=? AND season=?",
               {watched, watched, watched, QDateTime::currentSecsSinceEpoch(), showId, season});
    scheduleChanged();
}

void Library::toggleEpisodeFavorite(int itemId)
{
    m_db.write("UPDATE items SET favorite=1-favorite WHERE id=? AND kind='episode'", {itemId});
    scheduleChanged();
}

void Library::toggleFavorite(const QString &type, int id)
{
    // A film in parts: every part follows the first. In several copies: one if any copy is.
    const Movie *movie = type == "movie" ? movieOf(id) : nullptr;
    const bool on = movie ? !movie->favorite
        : type == "movie" ? !m_db.scalar("SELECT favorite FROM items WHERE id=?", {filmParts(id).constFirst()}).toBool()
                          : !m_db.scalar("SELECT favorite FROM shows WHERE id=?", {showIdOf(type, id)}).toBool();
    setTitleColumn(type, id, QStringLiteral("favorite"), on);
}
