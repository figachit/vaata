#include "Library.h"
#include "LibraryText.h"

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
#include <QStandardPaths>
#include <QStorageInfo>
#include <QUrl>
#include <QtConcurrent>
#include <algorithm>
#include <limits>
#include <memory>
#include <numeric>

namespace {

constexpr double kWatchedThreshold = 0.90;
// Bump to fetch logos/trailers/backdrop paths again for matched titles.
constexpr int kExtrasVersion = 1;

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

// The search result most likely to be the title the file names, and how
// sure that is (MatchScore, 0-100). Popularity only breaks ties.
QPair<QJsonObject, int> bestMatch(const QJsonArray &results, const QString &title, int year, bool tv)
{
    QJsonObject best;
    int bestScore = -1;
    double bestPopularity = -1;
    for (int i = 0; i < results.size(); ++i) {
        const QJsonObject r = results[i].toObject();
        const int s = MatchScore::score(title, year, r.value(tv ? "name" : "title").toString(),
                                        r.value(tv ? "original_name" : "original_title").toString(),
                                        yearOf(r.value(tv ? "first_air_date" : "release_date").toString()).toInt(), i);
        const double popularity = r.value("popularity").toDouble();
        if (s > bestScore || (s == bestScore && popularity > bestPopularity)) {
            bestScore = s;
            bestPopularity = popularity;
            best = r;
        }
    }
    return {best, bestScore};
}

// Named like a home video or a clip ("VID_20230514_181203.mp4"), not a film:
// no year and no release tags in the file name, and no year in its folder's.
bool looksLikeHomeVideo(const QVariantMap &r)
{
    const QFileInfo fi(r.value("path").toString());
    if (r.value("guess_year").toInt() > 0 || FilenameParser::parse(fi.fileName()).release)
        return false;
    return FilenameParser::parse(QFileInfo(fi.absolutePath()).fileName()).year <= 0;
}

QString sortKey(const QString &title)
{
    return FilenameParser::normalized(title);
}

// The sort key: stored with a matched or named title (every place that sets
// the title sets it too); worked out for titles still shown by their file
// name, whose name can change on a rescan.
QString sortTitleOf(const QVariantMap &r)
{
    const QString stored = r.value("sort_title").toString();
    return stored.isEmpty() || r.value("title").toString().isEmpty() ? sortKey(displayTitle(r)) : stored;
}

// Episode totals for show cards; add " WHERE ..." or " WHERE ... GROUP BY show_id".
constexpr char kShowCountsSql[] = "SELECT show_id, COUNT(*) AS total, SUM(watched) AS seen, COUNT(DISTINCT season) AS seasons, "
                                  "SUM(CASE WHEN runtime>0 THEN runtime ELSE CAST(duration/60 AS INT) END) AS minutes "
                                  "FROM items";

// Grid options a card must pass: {show, genre, decade}. show: "" (all),
// "unwatched", "watched" or "favorites"; the older hideWatched means
// "unwatched".
bool passesOptions(const QVariantMap &c, const QVariantMap &opts)
{
    QString show = opts.value("show").toString();
    if (show.isEmpty() && opts.value("hideWatched").toBool())
        show = QStringLiteral("unwatched");
    const bool watched = c.value("watched").toBool();
    if ((show == QLatin1String("unwatched") && watched) || (show == QLatin1String("watched") && !watched)
        || (show == QLatin1String("favorites") && !c.value("favorite").toBool()))
        return false;
    const QString genre = opts.value("genre").toString();
    if (!genre.isEmpty() && !c.value("genres").toString().split(", ").contains(genre, Qt::CaseInsensitive))
        return false;
    const int decade = opts.value("decade").toInt();
    return decade <= 0 || c.value("year").toInt() / 10 * 10 == decade;
}

// Sorts cards by sort: title|year|added|unwatched|runtime, with favorites
// first if asked. The keys are read out of each card once, not on every
// comparison.
void sortCards(QVariantList &cards, const QString &sort, bool reverse, bool favoritesFirst)
{
    struct Key {
        bool favorite;
        qint64 value; // the sort's own key, smaller first
        QString title;
    };
    QList<Key> keys;
    keys.reserve(cards.size());
    for (const QVariant &v : std::as_const(cards)) {
        const QVariantMap c = v.toMap();
        qint64 value = 0;
        if (sort == "year") {
            const int y = c.value("year").toInt();
            value = y == 0 ? std::numeric_limits<qint64>::max() : -y; // newest first, unknown last
        } else if (sort == "added") {
            value = -c.value("addedAt").toLongLong();
        } else if (sort == "unwatched") {
            // in progress, then not started, then watched
            value = c.value("watched").toBool() ? 2 : c.value("progress").toDouble() > 0 ? 0 : 1;
        } else if (sort == "runtime") {
            const int m = c.value("runtimeMin").toInt();
            value = m == 0 ? std::numeric_limits<qint64>::max() : m; // shortest first, unknown last
        }
        keys.append({favoritesFirst && c.value("favorite").toBool(), value, c.value("sortTitle").toString()});
    }
    QList<qsizetype> order(cards.size());
    std::iota(order.begin(), order.end(), 0);
    std::stable_sort(order.begin(), order.end(), [&](qsizetype ia, qsizetype ib) {
        const Key &a = keys[ia], &b = keys[ib];
        if (a.favorite != b.favorite)
            return a.favorite; // favorites first, whatever the order
        int cmp = a.value < b.value ? -1 : a.value > b.value ? 1 : 0;
        if (cmp == 0)
            cmp = a.title.compare(b.title);
        return reverse ? cmp > 0 : cmp < 0;
    });
    QVariantList sorted;
    sorted.reserve(cards.size());
    for (qsizetype i : std::as_const(order))
        sorted.append(cards[i]);
    cards = sorted;
}

} // namespace

namespace LibraryText {
QString sortKey(const QString &title)
{
    return ::sortKey(title);
}
QString yearOf(const QString &date)
{
    return ::yearOf(date);
}
QStringList genreNames(const QJsonArray &genres)
{
    return ::genreNames(genres);
}
} // namespace LibraryText

Library::Library(AppSettings *settings, const QString &dataDir, const QString &cacheDir, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
    , m_tmdb(&m_nam)
    , m_images(&m_nam, cacheDir + "/images")
    , m_imagesDir(cacheDir + "/images")
{
    QDir().mkpath(dataDir);
    if (!m_db.open(dataDir + "/library.sqlite"))
        m_status = tr("Can't open the library database in %1").arg(dataDir);

    m_framesDir = cacheDir + "/frames";
    QDir().mkpath(m_framesDir);
    m_framePool.setMaxThreadCount(1);
    m_chapterPool.setMaxThreadCount(1);
    connect(&m_frameWatcher, &QFutureWatcher<bool>::finished, this, [this]() {
        const bool ok = m_frameWatcher.result();
        m_db.writeQuiet("UPDATE items SET frame=? WHERE id=?", {ok ? m_frameFile : QStringLiteral("-"), m_frameId});
        m_frameId = 0;
        // Refresh the UI in batches rather than once per still.
        if (++m_framesDone % 6 == 0)
            scheduleChanged();
        nextFrame();
    });
    // Give scanning and metadata (which may bring real stills) a head start.
    QTimer::singleShot(15000, this, &Library::nextFrame);

    m_metaStatusTimer.setSingleShot(true);
    m_metaStatusTimer.setInterval(500);
    connect(&m_metaStatusTimer, &QTimer::timeout, this, [this]() {
        if (m_metaPending > 0)
            setStatus(metadataStatus());
    });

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
        cleanCache(); // titles may have gone, with their artwork
        m_scanning = false;
        emit scanningChanged();
        if (m_rescanPending) {
            m_rescanPending = false;
            rescan();
        }
    });

    connect(m_settings, &AppSettings::rootsChanged, this, [this]() { m_otherRootsRead = false; });
    connect(m_settings, &AppSettings::rootsChanged, this, &Library::rescan);
    connect(m_settings, &AppSettings::tmdbKeyChanged, this, [this]() {
        m_tmdb.setApiKey(m_settings->effectiveTmdbKey()); // new key (or none) from now on
        verifyTmdbKey(true);
        emit statusChanged();
    });
    verifyTmdbKey();
    connect(m_settings, &AppSettings::metadataLanguageChanged, this,
            [this]() { m_tmdb.setLanguage(m_settings->metadataLanguage()); });

    m_tmdb.setApiKey(m_settings->effectiveTmdbKey());
    m_tmdb.setLanguage(m_settings->metadataLanguage());

    // Keeping downloaded data whole and fresh, quietly: repair missing files
    // soon after start, then refresh a few titles every 10 minutes while idle.
    QTimer::singleShot(5000, this, [this]() {
        repairImages();
        cleanCache();
    });
    m_upkeepTimer.setInterval(10 * 60 * 1000);
    connect(&m_upkeepTimer, &QTimer::timeout, this, &Library::refreshStale);
    m_upkeepTimer.start();
    QTimer::singleShot(2 * 60 * 1000, this, &Library::refreshStale);
}

Library::~Library()
{
    // Let background work finish before the watchers go: a scan still running
    // would otherwise hand its result to a deleted watcher (and keep reading the
    // disk after the library is gone). The thread pool members wait on their own.
    m_scanWatcher.waitForFinished();
    m_frameWatcher.waitForFinished();
    const auto watchers = findChildren<QFutureWatcherBase *>(Qt::FindDirectChildrenOnly);
    for (QFutureWatcherBase *w : watchers)
        w->waitForFinished();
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
    // A new file the same size as one already known may be that file, moved
    // or renamed: hash it so applyScan() can tell.
    QSet<QString> knownPaths;
    QSet<qint64> knownSizes;
    {
        QSqlQuery q = m_db.exec("SELECT path, size FROM items");
        while (q.next()) {
            knownPaths.insert(q.value(0).toString());
            knownSizes.insert(q.value(1).toLongLong());
        }
    }
    m_scanWatcher.setFuture(QtConcurrent::run([roots, knownPaths, knownSizes]() {
        QList<ScanEntry> entries = Scanner::scan(roots);
        for (ScanEntry &e : entries)
            if (e.size > 0 && !knownPaths.contains(e.path) && knownSizes.contains(e.size))
                e.hash = FileHash::of(e.path);
        return entries;
    }));
}

void Library::applyScan(const QList<ScanEntry> &entries)
{
    // Existing state, keyed by path.
    struct Known {
        int id;
        qint64 size;
        qint64 mtime;
        QString hash;
        int showId;
        bool missing;
        // What the scan sets, to skip rows that wouldn't change.
        QString kind;
        int season, episode, episodeEnd;
        QString guessTitle;
        int guessYear;
        bool locked;
        QString kindLock; // "movie" / "episode": what the user made it (convertToMovies / convertToShow)
        int part;
    };
    QHash<QString, Known> known;
    {
        QSqlQuery q = m_db.exec("SELECT id, path, size, mtime, fhash, show_id, missing, kind, season, episode, episode_end, "
                                "guess_title, guess_year, locked, kind_lock, part FROM items");
        while (q.next())
            known.insert(q.value(1).toString(),
                         {q.value(0).toInt(), q.value(2).toLongLong(), q.value(3).toLongLong(), q.value(4).toString(),
                          q.value(5).toInt(), q.value(6).toBool(), q.value(7).toString(), q.value(8).toInt(), q.value(9).toInt(),
                          q.value(10).toInt(), q.value(11).toString(), q.value(12).toInt(), q.value(13).toBool(),
                          q.value(14).toString(), q.value(15).toInt()});
    }
    QHash<QString, int> showIds;
    {
        QSqlQuery q = m_db.exec("SELECT id, key FROM shows");
        while (q.next())
            showIds.insert(q.value(1).toString(), q.value(0).toInt());
    }

    // Known files not found by this scan, by size: a new file may be one of
    // them moved or renamed, and then keeps its watch state and metadata.
    QSet<QString> scanned;
    for (const ScanEntry &e : entries)
        scanned.insert(e.path);
    QHash<qint64, QList<QString>> gone;
    for (auto it = known.cbegin(); it != known.cend(); ++it)
        if (!scanned.contains(it.key()) && it->size > 0)
            gone[it->size].append(it.key());
    auto movedFrom = [&](const ScanEntry &e) -> QString {
        const auto it = gone.find(e.size);
        if (it == gone.end())
            return {};
        const QString name = QFileInfo(e.path).fileName();
        QString match;
        for (const QString &old : *it) {
            const QString &h = known[old].hash;
            const bool bothHashed = !e.hash.isEmpty() && !h.isEmpty() && h != QLatin1String("-");
            if (bothHashed ? h == e.hash : QFileInfo(old).fileName() == name) {
                match = old;
                break;
            }
        }
        if (!match.isEmpty())
            it->removeOne(match);
        return match;
    };

    // Titles that arrive after the first scan are new until first focused;
    // on the first scan everything arrives at once, so nothing is.
    const qint64 newSince = known.isEmpty() ? 0 : QDateTime::currentSecsSinceEpoch();
    QSet<int> showsWithNew;

    m_db.transaction();
    QSet<QString> seen;
    QHash<int, qint64> showAdded;
    QSet<int> newShows;
    QSet<int> moved; // item ids that followed their file
    QHash<int, int> movedFromShow; // item id -> show it belonged to
    int added = 0;
    int returnedMovies = 0;
    QSet<int> returnedShows;
    QString returnedFrom;
    for (const ScanEntry &found : entries) {
        if (seen.contains(found.path))
            continue;
        seen.insert(found.path);
        // A file the user made a movie stays one, whatever its name says.
        ScanEntry e = found;
        if (const auto k = known.constFind(e.path);
            k != known.constEnd() && k->kindLock == QLatin1String("movie") && e.kind == ScanEntry::Episode) {
            e.kind = ScanEntry::Movie;
            e.season = e.episode = 0;
            e.episodeEnd = -1;
            e.title = k->guessTitle;
            e.year = k->guessYear;
        }
        // And one made an episode stays in the show it was put in, at its
        // place there (the show keeps its key, so the lookup below finds it).
        if (const auto k = known.constFind(e.path);
            k != known.constEnd() && k->kindLock == QLatin1String("episode") && e.kind == ScanEntry::Movie) {
            if (const QVariantMap s = m_db.row("SELECT key, dir, guess_title, guess_year FROM shows WHERE id=?", {k->showId});
                !s.isEmpty()) {
                e.kind = ScanEntry::Episode;
                e.showKey = s.value("key").toString();
                e.showDir = s.value("dir").toString();
                e.showTitle = s.value("guess_title").toString();
                e.showYear = s.value("guess_year").toInt();
                e.season = k->season;
                e.episode = k->episode;
                e.episodeEnd = k->episodeEnd;
                e.part = 0;
            }
        }

        int showId = 0;
        if (e.kind == ScanEntry::Episode) {
            showId = showIds.value(e.showKey);
            if (!showId) {
                showId
                    = m_db.write("INSERT INTO shows(key, dir, guess_title, guess_year, sort_title, added_at) VALUES(?,?,?,?,?,?)",
                                 {e.showKey, e.showDir, e.showTitle, e.showYear, sortKey(e.showTitle), e.mtime})
                          .toInt();
                showIds.insert(e.showKey, showId);
                newShows.insert(showId);
            }
            showAdded[showId] = qMax(showAdded.value(showId), e.mtime);
        }

        auto it = known.constFind(e.path);
        const QString kind = e.kind == ScanEntry::Movie ? "movie" : "episode";
        if (it == known.constEnd()) {
            if (const QString old = movedFrom(e); !old.isEmpty()) {
                it = known.constFind(old);
                moved.insert(it->id);
                movedFromShow.insert(it->id, it->showId);
                m_db.write("UPDATE items SET path=?, fhash=COALESCE(NULLIF(?,''), fhash) WHERE id=?", {e.path, e.hash, it->id});
            }
        }
        if (it == known.constEnd()) {
            m_db.write(
                "INSERT INTO items(path, kind, show_id, season, episode, episode_end, guess_title, guess_year, "
                "sort_title, size, mtime, added_at, fhash, new_since, part) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,NULLIF(?,''),?,?)",
                {e.path, kind, showId, e.season, e.episode, e.episodeEnd, e.title, e.year, sortKey(e.title), e.size, e.mtime,
                 e.mtime, e.hash, newSince, e.part});
            if (showId)
                showsWithNew.insert(showId);
            ++added;
        } else {
            // Back after its drive was away (unplugged SD card): count the
            // title once, a show for all its episodes, and note the drive.
            if (it->missing && !moved.contains(it->id)) {
                if (kind == QLatin1String("movie"))
                    ++returnedMovies;
                else
                    returnedShows.insert(showId);
                returnedFrom = driveName(e.path);
            }
            // Most files are just as they were: leave their row alone.
            const bool same = !it->missing && !moved.contains(it->id) && it->kind == kind && it->showId == showId
                && it->season == e.season && it->episode == e.episode && it->episodeEnd == e.episodeEnd && it->size == e.size
                && it->mtime == e.mtime && it->part == e.part
                && (it->locked || (it->guessTitle == e.title && it->guessYear == e.year));
            if (!same)
                m_db.write("UPDATE items SET missing=0, kind=?, show_id=?, season=?, episode=?, episode_end=?, size=?, mtime=?, "
                           "part=?, guess_title=CASE WHEN locked=1 THEN guess_title ELSE ? END, "
                           "guess_year=CASE WHEN locked=1 THEN guess_year ELSE ? END WHERE id=?",
                           {kind, showId, e.season, e.episode, e.episodeEnd, e.size, e.mtime, e.part, e.title, e.year, it->id});
        }
    }
    for (auto it = showAdded.cbegin(); it != showAdded.cend(); ++it)
        m_db.write("UPDATE shows SET added_at=? WHERE id=? AND added_at<?", {it.value(), it.key(), it.value()});
    // A new show, or new episodes of one already here: the show is new again.
    if (newSince > 0)
        for (const int id : std::as_const(showsWithNew))
            m_db.write("UPDATE shows SET new_since=? WHERE id=?", {newSince, id});

    // Anything not seen is missing (keeps watch state for unplugged SD cards).
    // Titles whose whole drive went away are counted, to say so.
    int goneMovies = 0;
    QSet<int> goneShows;
    QString goneFrom;
    QHash<QString, bool> rootThere; // one check per drive, not per file
    for (auto it = known.cbegin(); it != known.cend(); ++it) {
        if (!it->missing && !seen.contains(it.key()) && !moved.contains(it->id)) {
            m_db.write("UPDATE items SET missing=1 WHERE id=?", {it->id});
            const QString root = driveRoot(it.key());
            auto there = rootThere.find(root);
            if (there == rootThere.end())
                there = rootThere.insert(root, root.isEmpty() || QFileInfo::exists(root));
            if (!*there) {
                if (it->kind == QLatin1String("movie"))
                    ++goneMovies;
                else
                    goneShows.insert(it->showId);
                goneFrom = driveName(it.key());
            }
        }
    }

    // A show folder that moved or was renamed: the new show row holds only
    // episodes that came from one old show, which has nothing left on disk.
    // Keep the old show (favorite, hidden, category, artwork, match).
    for (int newId : std::as_const(newShows)) {
        int oldId = 0;
        bool allMoved = true;
        for (const QVariant &v : m_db.rows("SELECT id FROM items WHERE show_id=?", {newId})) {
            const int itemId = v.toMap().value("id").toInt();
            const int from = movedFromShow.value(itemId, 0);
            if (from == 0 || from == newId || (oldId && from != oldId)) {
                allMoved = false;
                break;
            }
            oldId = from;
        }
        if (!allMoved || oldId == 0
            || m_db.scalar("SELECT COUNT(*) FROM items WHERE show_id=? AND missing=0", {oldId}).toInt() > 0)
            continue;
        const QVariantMap n = showRow(newId);
        m_db.write("UPDATE items SET show_id=? WHERE show_id=?", {oldId, newId});
        m_db.write("DELETE FROM shows WHERE id=?", {newId});
        m_db.write("UPDATE shows SET key=?, dir=? WHERE id=?", {n.value("key"), n.value("dir"), oldId});
    }
    if (!m_db.commit()) {
        setStatus(tr("Couldn't save the library (is the disk full?)"));
        emit libraryError(tr("Kinazala couldn't save your library. Is the disk full? Free some space and rescan."));
        return;
    }

    setStatus(added == 0 ? QString() : added == 1 ? tr("Found 1 new file") : tr("Found %1 new files").arg(added));
    if (const int titles = returnedMovies + int(returnedShows.size()); titles > 0)
        emit titlesReturned(titles, returnedFrom);
    if (const int titles = goneMovies + int(goneShows.size()); titles > 0)
        emit titlesGone(titles, goneFrom);
    updateWatcher();
    scheduleChanged();
    startMetadata();
    QTimer::singleShot(15000, this, &Library::nextFrame);
    QTimer::singleShot(20000, this, &Library::hashNext);
    resizeBackdrops();
    fetchExtras();

    // Better matching rules: give titles that found nothing before one more try.
    constexpr int kMatcherVersion = 2;
    if (m_settings->matcherVersion() < kMatcherVersion && m_tmdb.isConfigured()) {
        m_settings->setMatcherVersion(kMatcherVersion);
        identifyUnmatched();
    }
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

// "Getting artwork and details · 12 left": titles (movies and shows) still
// waiting, not lookups, which include images and seasons.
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
        setStatus(QString());
        if (m_metaAgain) {
            m_metaAgain = false;
            QTimer::singleShot(0, this, &Library::startMetadata);
        }
    } else {
        scheduleMetaStatus();
    }
    scheduleChanged();
}

// metadataStatus() counts every pending title: once per network reply would
// run it thousands of times on a first pass. At most twice a second instead.
void Library::scheduleMetaStatus()
{
    if (m_metaPending <= 0) {
        m_metaStatusTimer.stop();
        setStatus(QString());
    } else if (!m_metaStatusTimer.isActive()) {
        m_metaStatusTimer.start();
    }
}

// A title's own files: its .nfo and sidecar artwork. Looking for them takes
// dozens of file checks per title (every poster and fanart name), which on an
// SD card or USB drive is slow, so a metadata pass does it in a worker thread.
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
    // Titles stay pending (meta_state 0) until their lookups answer: starting
    // another pass meanwhile would look them up twice. Run it afterwards.
    if (m_metaPending > 0 || m_localLookup) {
        m_metaAgain = true;
        return;
    }
    m_tmdb.setApiKey(m_settings->effectiveTmdbKey());

    auto job = std::make_shared<LocalLookup>();
    for (const QVariant &v : m_db.rows("SELECT id, path, locked FROM items WHERE kind='movie' AND missing=0 AND meta_state=0")) {
        const QVariantMap r = v.toMap();
        job->movies.append(r.value("id").toInt());
        if (!r.value("locked").toBool()) // a locked title keeps its own data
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
    // Parented to this and deleted in its finished handler (an analyzer false alarm).
    // NOLINTNEXTLINE(clang-analyzer-cplusplus.NewDeleteLeaks)
    auto *watcher = new QFutureWatcher<void>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, job]() {
        watcher->deleteLater();
        m_localLookup = false;
        // The title's own data goes in one transaction; online lookups follow.
        m_db.transaction();
        for (const int id : std::as_const(job->movies)) {
            const auto it = job->movieFiles.constFind(id);
            processMovie(id, it != job->movieFiles.constEnd() ? &*it : nullptr);
        }
        for (const int id : std::as_const(job->shows)) {
            const auto it = job->showFiles.constFind(id);
            processShow(id, it != job->showFiles.constEnd() ? &*it : nullptr, &job->episodeFiles);
        }
        if (!m_db.commit())
            emit libraryError(tr("Kinazala couldn't save your library. Is the disk full? Free some space and rescan."));
        scheduleChanged();
        if (m_metaPending == 0) {
            setStatus(QString()); // local data only: done already
            if (m_metaAgain) {
                m_metaAgain = false;
                QTimer::singleShot(0, this, &Library::startMetadata);
            }
        }
    });
    watcher->setFuture(QtConcurrent::run([job]() {
        for (auto it = job->moviePaths.cbegin(); it != job->moviePaths.cend(); ++it)
            job->movieFiles.insert(it.key(), movieFiles(it.value()));
        for (auto it = job->showDirs.cbegin(); it != job->showDirs.cend(); ++it)
            job->showFiles.insert(it.key(), showFiles(it.value()));
        for (auto it = job->episodePaths.cbegin(); it != job->episodePaths.cend(); ++it)
            job->episodeFiles.insert(it.key(), episodeFiles(it.value()));
    }));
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
    // TMDB has w300, w780, w1280 and original. w1280 fills a Steam Deck;
    // anything larger (a TV when docked) gets the original.
    int edge = 0;
    if (qobject_cast<QGuiApplication *>(QCoreApplication::instance())) {
        for (QScreen *screen : QGuiApplication::screens()) {
            const QSize sz = screen->size() * screen->devicePixelRatio();
            edge = qMax(edge, qMax(sz.width(), sz.height()));
        }
    }
    return edge > 1280 ? QStringLiteral("original") : QStringLiteral("w1280");
}

// Logo, trailer and backdrop from a TMDB details reply that has images and
// videos appended.
void Library::applyExtras(const QString &table, int id, const QJsonObject &json, bool refresh)
{
    const QVariantMap r = m_db.row(QStringLiteral("SELECT fanart, fanart_path, art_locked FROM %1 WHERE id=?").arg(table), {id});
    if (r.isEmpty())
        return;
    const QString lang = m_tmdb.language().section('-', 0, 0);
    auto langRank = [&lang](const QJsonObject &o) {
        const QString l = o.value("iso_639_1").toString();
        return l == lang ? 0 : l == QLatin1String("en") ? 1 : 2;
    };
    const QJsonObject images = json.value("images").toObject();

    // Logo: PNG only (no SVG support), metadata language, then English, then
    // without language. TMDB lists the best voted first.
    QString logo;
    int logoRank = 3;
    // Named const arrays: looping over a temporary would detach (copy) it.
    const QJsonArray logos = images.value("logos").toArray();
    for (const auto &v : logos) {
        const QJsonObject o = v.toObject();
        const QString path = o.value("file_path").toString();
        if (path.endsWith(QLatin1String(".png")) && langRank(o) < logoRank) {
            logo = path;
            logoRank = langRank(o);
        }
    }

    // Trailer on YouTube: language, then trailer over teaser, then official.
    QString trailer;
    int trailerScore = 1000;
    const QJsonArray videos = json.value("videos").toObject().value("results").toArray();
    for (const auto &v : videos) {
        const QJsonObject o = v.toObject();
        const QString type = o.value("type").toString();
        if (o.value("site").toString() != QLatin1String("YouTube") || (type != "Trailer" && type != "Teaser"))
            continue;
        const int score = langRank(o) * 4 + (type == "Trailer" ? 0 : 2) + (o.value("official").toBool() ? 0 : 1);
        if (score < trailerScore) {
            trailer = o.value("key").toString();
            trailerScore = score;
        }
    }

    // Backdrop at the size for this screen. Older rows don't know which TMDB
    // image their file is: find it among the ones in the reply.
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
    // A refresh follows TMDB's main backdrop when it changed, unless the
    // backdrop was picked by hand or is a local file (fanart.jpg).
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

// Logos, trailers and backdrop paths for titles matched before they existed.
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
        const QString table = entry.second; // captured below, so not a structured binding
        for (const QVariant &v : entry.first) {
            const int id = v.toMap().value("id").toInt();
            const QString key = table + ':' + QString::number(id);
            if (m_extrasPending.contains(key))
                continue;
            m_extrasPending.insert(key);
            auto done = [this, table, id, key](bool ok, const QJsonObject &json) {
                m_extrasPending.remove(key);
                if (ok)
                    applyExtras(table, id, json);
                scheduleChanged();
            };
            if (table == QLatin1String("items"))
                m_tmdb.movie(v.toMap().value("tmdb_id").toInt(), done);
            else
                m_tmdb.tv(v.toMap().value("tmdb_id").toInt(), done);
        }
    }
}

// The screen changed size class (e.g. docked to a TV): fetch every TMDB
// backdrop again at the size that suits it.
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

// Content hashes for files known before hashes existed, a batch at a time
// in the background, so they can be recognized after a move.
void Library::hashNext()
{
    if (m_hashing || m_playing)
        return;
    const QVariantList rows = m_db.rows("SELECT id, path FROM items WHERE missing=0 AND fhash IS NULL AND size>0 LIMIT 20");
    if (rows.isEmpty())
        return;
    m_hashing = true;
    QList<QPair<int, QString>> batch;
    for (const QVariant &v : rows)
        batch.append({v.toMap().value("id").toInt(), v.toMap().value("path").toString()});
    auto *watcher = new QFutureWatcher<QList<QPair<int, QString>>>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher]() {
        m_db.transaction();
        for (const auto &[id, hash] : watcher->result())
            m_db.writeQuiet("UPDATE items SET fhash=? WHERE id=?", {hash.isEmpty() ? QStringLiteral("-") : hash, id});
        const bool saved = m_db.commit();
        watcher->deleteLater();
        m_hashing = false;
        if (saved) // else stop: the same batch would fail again
            QTimer::singleShot(200, this, &Library::hashNext);
    });
    watcher->setFuture(QtConcurrent::run(&m_framePool, [batch]() {
        QList<QPair<int, QString>> out;
        for (const auto &[id, path] : batch)
            out.append({id, FileHash::of(path)});
        return out;
    }));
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

    if (!locked) {
        const LocalMeta files = local ? *local : movieFiles(path);
        const NfoData &nfo = files.nfo;
        if (nfo.valid) {
            m_db.write("UPDATE items SET title=?, year=?, overview=?, runtime=?, rating=?, genres=?, tmdb_id=? WHERE id=?",
                       {nfo.title, nfo.year, nfo.plot, nfo.runtime, nfo.rating, nfo.genres, nfo.tmdbId, id});
            if (!nfo.title.isEmpty())
                m_db.write("UPDATE items SET sort_title=? WHERE id=?", {sortKey(nfo.title), id});
            tmdbId = nfo.tmdbId;
        }
        if (!files.poster.isEmpty())
            m_db.write("UPDATE items SET poster=? WHERE id=? AND (art_locked&1)=0", {files.poster, id});
        if (!files.fanart.isEmpty())
            m_db.write("UPDATE items SET fanart=? WHERE id=? AND (art_locked&2)=0", {files.fanart, id});
        if (!m_tmdb.isConfigured()) {
            m_db.write("UPDATE items SET meta_state=? WHERE id=?", {nfo.valid ? MetaDone : MetaUnmatched, id});
            scheduleChanged();
            return;
        }
    } else if (!m_tmdb.isConfigured()) {
        m_db.write("UPDATE items SET meta_state=? WHERE id=?", {MetaDone, id});
        return;
    }

    if (tmdbId > 0) {
        fetchMovieDetails(id, tmdbId);
        return;
    }

    const QFileInfo fi(path);
    QStringList raw{isDir ? fi.fileName() : fi.completeBaseName()};
    if (!isDir) {
        const QString parent = QDir::cleanPath(fi.absolutePath());
        bool isRoot = false;
        for (const QVariant &v : m_settings->roots())
            isRoot |= QDir::cleanPath(v.toMap().value("path").toString()) == parent;
        if (!isRoot)
            raw << QFileInfo(parent).fileName();
    }
    searchChain(false, matchQueries(r.value("guess_title").toString(), r.value("guess_year").toInt(), raw),
                r.value("guess_year").toInt(), [this, id](int tmdbId) {
                    if (tmdbId > 0)
                        fetchMovieDetails(id, tmdbId);
                    else if (tmdbId == 0)
                        m_db.write("UPDATE items SET meta_state=? WHERE id=?", {MetaUnmatched, id});
                });
}

QList<QPair<QString, int>> Library::matchQueries(const QString &title, int year, const QStringList &rawNames) const
{
    QList<QPair<QString, int>> q;
    auto add = [&q](const QString &t, int y) {
        const QString text = t.simplified();
        if (text.size() < 2)
            return;
        for (const auto &e : q)
            if (e.second == y && e.first.compare(text, Qt::CaseInsensitive) == 0)
                return;
        q.append({text, y});
    };
    auto addBoth = [&](const QString &t, int y) {
        if (y > 0)
            add(t, y);
        add(t, 0); // release years are often off by one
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
            searchChain(tv, queries, knownYear, done); // nothing sure enough: try the next way of writing the title
        metaTaskDone();
    };
    if (tv)
        m_tmdb.searchTv(title, year, handle);
    else
        m_tmdb.searchMovie(title, year, handle);
}

void Library::fetchMovieDetails(int id, int tmdbId)
{
    ++m_metaPending;
    m_tmdb.movie(tmdbId, [this, id, tmdbId](bool ok, const QJsonObject &m) {
        if (ok) {
            const QString title = m.value("title").toString();
            // Fill only what local NFO data didn't provide.
            m_db.write(
                "UPDATE items SET tmdb_id=?, "
                "title=COALESCE(NULLIF(title,''), ?), sort_title=CASE WHEN title IS NULL OR title='' THEN ? ELSE sort_title END, "
                "year=CASE WHEN year>0 THEN year ELSE ? END, overview=COALESCE(NULLIF(overview,''), ?), "
                "runtime=CASE WHEN runtime>0 THEN runtime ELSE ? END, rating=CASE WHEN rating>0 THEN rating ELSE ? END, "
                "genres=COALESCE(NULLIF(genres,''), ?), meta_state=? WHERE id=?",
                {tmdbId, title, sortKey(title), yearOf(m.value("release_date").toString()).toInt(),
                 m.value("overview").toString(), m.value("runtime").toInt(), m.value("vote_average").toDouble(),
                 genreNames(m.value("genres").toArray()).join(", "), MetaDone, id});
            QStringList directors;
            const QJsonArray crew = m.value("credits").toObject().value("crew").toArray(); // const: no detach
            for (const auto &c : crew)
                if (c.toObject().value("job").toString() == QLatin1String("Director"))
                    directors.append(c.toObject().value("name").toString());
            directors.removeDuplicates();
            if (!directors.isEmpty())
                m_db.write("UPDATE items SET directors=? WHERE id=?", {directors.join(", "), id});
            // Only fill in what's missing, and never artwork chosen by hand
            // (including "none").
            const QVariantMap r = m_db.row("SELECT poster, art_locked FROM items WHERE id=?", {id});
            if (r.value("poster").toString().isEmpty() && !(r.value("art_locked").toInt() & 1)) {
                setImage("items", id, "poster", TmdbClient::imageUrl(m.value("poster_path").toString(), "w342"));
                m_db.write("UPDATE items SET poster_path=NULLIF(?,'') WHERE id=?", {m.value("poster_path").toString(), id});
            }
            applyExtras("items", id, m);
            m_db.writeQuiet("UPDATE items SET refreshed_at=? WHERE id=?", {QDateTime::currentSecsSinceEpoch(), id});
        }
        metaTaskDone();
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
        // Show known; only new episodes need data.
        if (tmdbId > 0 && m_tmdb.isConfigured())
            fetchSeasons(showId, tmdbId);
        scheduleChanged();
        return;
    }

    if (!locked) {
        const LocalMeta files = local ? *local : showFiles(dir);
        const NfoData &nfo = files.nfo;
        if (nfo.valid) {
            m_db.write("UPDATE shows SET title=?, year=?, overview=?, rating=?, genres=?, tmdb_id=? WHERE id=?",
                       {nfo.title, nfo.year, nfo.plot, nfo.rating, nfo.genres, nfo.tmdbId, showId});
            if (!nfo.title.isEmpty())
                m_db.write("UPDATE shows SET sort_title=? WHERE id=?", {sortKey(nfo.title), showId});
            tmdbId = nfo.tmdbId;
        }
        if (!files.poster.isEmpty())
            m_db.write("UPDATE shows SET poster=? WHERE id=? AND (art_locked&1)=0", {files.poster, showId});
        if (!files.fanart.isEmpty())
            m_db.write("UPDATE shows SET fanart=? WHERE id=? AND (art_locked&2)=0", {files.fanart, showId});
        if (!m_tmdb.isConfigured()) {
            m_db.write("UPDATE shows SET meta_state=? WHERE id=?", {nfo.valid ? MetaDone : MetaUnmatched, showId});
            scheduleChanged();
            return;
        }
    } else if (!m_tmdb.isConfigured()) {
        m_db.write("UPDATE shows SET meta_state=? WHERE id=?", {MetaDone, showId});
        return;
    }

    if (tmdbId > 0) {
        fetchShowDetails(showId, tmdbId);
        return;
    }

    QStringList raw;
    if (const QString dir = s.value("dir").toString(); !dir.isEmpty())
        raw << QFileInfo(dir).fileName();
    searchChain(true, matchQueries(s.value("guess_title").toString(), s.value("guess_year").toInt(), raw),
                s.value("guess_year").toInt(), [this, showId](int tmdbId) {
                    if (tmdbId > 0)
                        fetchShowDetails(showId, tmdbId);
                    else if (tmdbId == 0)
                        m_db.write("UPDATE shows SET meta_state=? WHERE id=?", {MetaUnmatched, showId});
                });
}

void Library::fetchShowDetails(int showId, int tmdbId)
{
    ++m_metaPending;
    m_tmdb.tv(tmdbId, [this, showId, tmdbId](bool ok, const QJsonObject &t) {
        if (ok) {
            const QString title = t.value("name").toString();
            m_db.write(
                "UPDATE shows SET tmdb_id=?, "
                "title=COALESCE(NULLIF(title,''), ?), sort_title=CASE WHEN title IS NULL OR title='' THEN ? ELSE sort_title END, "
                "year=CASE WHEN year>0 THEN year ELSE ? END, overview=COALESCE(NULLIF(overview,''), ?), "
                "rating=CASE WHEN rating>0 THEN rating ELSE ? END, genres=COALESCE(NULLIF(genres,''), ?), meta_state=? WHERE "
                "id=?",
                {tmdbId, title, sortKey(title), yearOf(t.value("first_air_date").toString()).toInt(),
                 t.value("overview").toString(), t.value("vote_average").toDouble(),
                 genreNames(t.value("genres").toArray()).join(", "), MetaDone, showId});
            QStringList creators;
            const QJsonArray createdBy = t.value("created_by").toArray();
            for (const auto &c : createdBy)
                creators.append(c.toObject().value("name").toString());
            if (!creators.isEmpty())
                m_db.write("UPDATE shows SET creators=? WHERE id=?", {creators.join(", "), showId});
            const QVariantMap r = m_db.row("SELECT poster, art_locked FROM shows WHERE id=?", {showId});
            if (r.value("poster").toString().isEmpty() && !(r.value("art_locked").toInt() & 1)) {
                setImage("shows", showId, "poster", TmdbClient::imageUrl(t.value("poster_path").toString(), "w342"));
                m_db.write("UPDATE shows SET poster_path=NULLIF(?,'') WHERE id=?", {t.value("poster_path").toString(), showId});
            }
            applyExtras("shows", showId, t);
            m_db.writeQuiet("UPDATE shows SET refreshed_at=?, ongoing=? WHERE id=?",
                            {QDateTime::currentSecsSinceEpoch(), isOngoing(t), showId});
            fetchSeasons(showId, tmdbId);
        }
        metaTaskDone();
    });
}

void Library::fetchSeasons(int showId, int tmdbId)
{
    const QVariantList seasons
        = m_db.rows("SELECT DISTINCT season FROM items WHERE show_id=? AND missing=0 AND meta_state=0", {showId});
    for (const QVariant &v : seasons) {
        const int season = v.toMap().value("season").toInt();
        ++m_metaPending;
        m_tmdb.season(tmdbId, season, [this, showId, season](bool ok, const QJsonObject &js) {
            if (ok) {
                m_db.write("INSERT OR REPLACE INTO seasons(show_id, season, title, overview, poster) VALUES(?,?,?,?, "
                           "(SELECT poster FROM seasons WHERE show_id=? AND season=?))",
                           {showId, season, js.value("name").toString(), js.value("overview").toString(), showId, season});
                QHash<int, QJsonObject> byNumber;
                const QJsonArray episodes = js.value("episodes").toArray();
                for (const auto &e : episodes)
                    byNumber.insert(e.toObject().value("episode_number").toInt(), e.toObject());

                const QVariantList eps = m_db.rows(
                    "SELECT id, episode, still FROM items WHERE show_id=? AND season=? AND meta_state=0", {showId, season});
                m_db.transaction();
                for (const QVariant &ev : eps) {
                    const QVariantMap e = ev.toMap();
                    const int id = e.value("id").toInt();
                    const auto it = byNumber.constFind(e.value("episode").toInt());
                    if (it == byNumber.constEnd()) {
                        m_db.write("UPDATE items SET meta_state=? WHERE id=?", {MetaUnmatched, id});
                        continue;
                    }
                    const QJsonObject &je = *it;
                    m_db.write("UPDATE items SET title=COALESCE(NULLIF(title,''), ?), overview=COALESCE(NULLIF(overview,''), ?), "
                               "air_date=?, year=?, runtime=CASE WHEN runtime>0 THEN runtime ELSE ? END, "
                               "rating=CASE WHEN rating>0 THEN rating ELSE ? END, tmdb_id=?, meta_state=? WHERE id=?",
                               {je.value("name").toString(), je.value("overview").toString(), je.value("air_date").toString(),
                                yearOf(je.value("air_date").toString()).toInt(), je.value("runtime").toInt(),
                                je.value("vote_average").toDouble(), je.value("id").toInt(), MetaDone, id});
                    if (e.value("still").toString().isEmpty()) {
                        setImage("items", id, "still", TmdbClient::imageUrl(je.value("still_path").toString(), "w780"));
                        m_db.write("UPDATE items SET still_path=NULLIF(?,'') WHERE id=?",
                                   {je.value("still_path").toString(), id});
                    }
                }
                m_db.commit();

                setSeasonPoster(showId, season, js.value("poster_path").toString());
            } else {
                // Season unknown to TMDB (e.g. specials numbering) - don't retry every launch.
                m_db.write("UPDATE items SET meta_state=? WHERE show_id=? AND season=? AND meta_state=0",
                           {MetaUnmatched, showId, season});
            }
            metaTaskDone();
        });
    }
}

namespace {
// Forgetting what was fetched for a title (artwork picked by hand and a
// locked match stay); each is completed with a WHERE clause.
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
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.write(QLatin1String(kResetShowSql) + "WHERE id=?", {showId});
        m_db.write(QLatin1String(kResetEpisodesSql) + "WHERE show_id=?", {showId});
        m_db.write("DELETE FROM seasons WHERE show_id=?", {showId});
        processShow(showId);
    }
    scheduleMetaStatus();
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
    // Not a structured binding: lambdas below capture these (clang < 16 can't).
    const auto target = artTarget(m_db, type, id);
    const QString table = target.first;
    const int row = target.second;
    const int tmdbId = m_db.scalar(QStringLiteral("SELECT tmdb_id FROM %1 WHERE id=?").arg(table), {row}).toInt();
    if (tmdbId <= 0 || !m_tmdb.isConfigured()) {
        emit artworkOptionsReady({{"error", tr("Identify this title first to choose its artwork.")}});
        return;
    }
    const QVariantMap cur
        = m_db.row(QStringLiteral("SELECT poster, fanart, fanart_path, art_locked FROM %1 WHERE id=?").arg(table), {row});
    m_tmdb.images(table == "shows", tmdbId, [this, cur](bool ok, const QJsonObject &json) {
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
        // Which option is in use: "none" when cleared by hand, the TMDB path
        // when the cached file matches one, else "" (e.g. a local poster.jpg).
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
    });
}

void Library::setArtwork(const QString &type, int id, const QString &kind, const QString &path)
{
    // Not a structured binding: lambdas below capture these (clang < 16 can't).
    const auto target = artTarget(m_db, type, id);
    const QString table = target.first;
    const int row = target.second;
    const bool poster = kind == "poster";
    if (path.isEmpty()) {
        // "None": no image, and keep it that way when metadata is refreshed.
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
    const auto target = artTarget(m_db, type, id);
    const QString table = target.first;
    const int row = target.second;
    m_db.write(QStringLiteral("UPDATE %1 SET art_locked=0, poster=NULL, fanart=NULL, fanart_path=NULL WHERE id=?").arg(table),
               {row});
    refreshMetadata(table == "items" ? "movie" : "show", row);
}

void Library::setPlaying(bool p)
{
    if (m_playing == p)
        return;
    m_playing = p;
    emit playingChanged();
    if (!p) {
        QTimer::singleShot(3000, this, &Library::nextFrame);
        QTimer::singleShot(4000, this, &Library::hashNext);
    }
}

// Takes a still from the next episode that has none (no TMDB still, no
// local thumb). Stops while a video plays so playback stays smooth.
void Library::nextFrame()
{
    if (m_frameId != 0 || m_playing)
        return;
    // Episodes without a still, and the parts of a film split over files
    // (their tiles on the film's page).
    const QVariantMap r = m_db.row("SELECT id, path FROM items WHERE (kind='episode' OR part>0) AND missing=0 "
                                   "AND COALESCE(still,'')='' AND COALESCE(frame,'')='' LIMIT 1");
    if (r.isEmpty()) {
        if (m_framesDone > 0)
            scheduleChanged();
        m_framesDone = 0;
        return;
    }
    m_frameId = r.value("id").toInt();
    const QString path = r.value("path").toString();
    m_frameFile = m_framesDir + QStringLiteral("/%1.jpg").arg(m_frameId);
    const QString out = m_frameFile;
    const quint32 seed = qHash(path);
    m_frameWatcher.setFuture(QtConcurrent::run(&m_framePool, [path, out, seed]() {
        return FrameGrabber::grab(path, out, seed, 960); // large enough for a backdrop
    }));
}

QVariantList Library::browseGrid(const QString &what, const QVariantMap &opts)
{
    QVariantList out;
    for (const QVariant &v : collect(what, false, false))
        if (passesOptions(v.toMap(), opts))
            out.append(v);
    // Favorites keep their place in the chosen order (Show → Favorites lists them alone).
    sortCards(out, opts.value("sort", "title").toString(), opts.value("reverse").toBool(), false);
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
    for (const QVariant &v : collect(what, false, false)) {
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
            return; // the key changed again meanwhile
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
    // One reset for everything, then one metadata pass, rather than a reset,
    // a status query and a pass per title.
    const QString shows = QStringLiteral("(SELECT DISTINCT show_id FROM items WHERE kind='episode' AND missing=0)");
    m_db.transaction();
    m_db.write(QLatin1String(kResetMovieSql) + "WHERE kind='movie' AND missing=0");
    m_db.write(QLatin1String(kResetShowSql) + "WHERE id IN " + shows);
    m_db.write(QLatin1String(kResetEpisodesSql) + "WHERE show_id IN " + shows);
    m_db.write("DELETE FROM seasons WHERE show_id IN " + shows);
    if (!m_db.commit()) {
        emit libraryError(tr("Kinazala couldn't save your library. Is the disk full? Free some space and rescan."));
        return;
    }
    startMetadata();
    scheduleChanged();
}

QString Library::chapterThumb(const QString &videoPath, double seconds)
{
    const QString dir = m_framesDir + "/chapters";
    const QString file = dir + QStringLiteral("/%1_%2.jpg").arg(qHash(videoPath), 0, 16).arg(qint64(seconds));
    if (QFileInfo::exists(file))
        return QUrl::fromLocalFile(file).toString();
    if (m_chapterPending.contains(file))
        return {};
    m_chapterPending.insert(file);
    QDir().mkpath(dir);
    auto *watcher = new QFutureWatcher<bool>(this);
    connect(watcher, &QFutureWatcher<bool>::finished, this, [this, watcher, file, videoPath, seconds]() {
        watcher->deleteLater();
        m_chapterPending.remove(file);
        if (watcher->result())
            emit chapterThumbReady(videoPath, seconds, QUrl::fromLocalFile(file).toString());
    });
    watcher->setFuture(QtConcurrent::run(
        &m_chapterPool, [videoPath, file, seconds]() { return FrameGrabber::grabAt(videoPath, file, seconds); }));
    return {};
}

QStringList Library::sourceNames(const QString &type, int id)
{
    QStringList raw;
    const QStringList rootPaths = [this] {
        QStringList out;
        for (const QVariant &v : m_settings->roots())
            out << QDir::cleanPath(v.toMap().value("path").toString());
        return out;
    }();
    auto addFolder = [&](const QString &dir) {
        if (!dir.isEmpty() && !rootPaths.contains(QDir::cleanPath(dir)))
            raw << QFileInfo(dir).fileName();
    };
    if (type == "movie") {
        const QFileInfo fi(m_db.scalar("SELECT path FROM items WHERE id=?", {id}).toString());
        raw << (fi.isDir() ? fi.fileName() : fi.completeBaseName());
        if (!fi.isDir())
            addFolder(fi.absolutePath());
    } else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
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
    // Searches to try until one finds something: as typed, without the year
    // (a wrong year hides the right title), then cleaned of release junk
    // ("…Collection 1964-1980 BDRip [teko]"), with and without its year.
    QList<QPair<QString, int>> queries;
    auto add = [&queries](const QString &t, int y) {
        const QString text = t.simplified();
        if (text.isEmpty())
            return;
        for (const auto &e : queries)
            if (e.second == y && e.first.compare(text, Qt::CaseInsensitive) == 0)
                return;
        queries.append({text, y});
    };
    if (year > 0)
        add(query, year);
    add(query, 0);
    const ParsedName cleaned = FilenameParser::parse(query);
    if (cleaned.year > 0)
        add(cleaned.title, cleaned.year);
    add(cleaned.title, 0);
    runIdentifySearch(type == "movie" ? "movie" : "tv", queries);
}

void Library::runIdentifySearch(const QString &kind, QList<QPair<QString, int>> queries)
{
    if (queries.isEmpty()) {
        emit identifyResults({});
        return;
    }
    const auto [query, year] = queries.takeFirst();
    const bool tv = kind == "tv";
    auto handle = [this, kind, tv, queries](bool ok, const QJsonObject &json) {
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
                });
                if (out.size() >= 12)
                    break;
            }
        }
        if (ok && out.isEmpty() && !queries.isEmpty())
            runIdentifySearch(kind, queries); // nothing yet: next attempt
        else
            emit identifyResults(out);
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
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.write("UPDATE shows SET tmdb_id=?, locked=1 WHERE id=?", {tmdbId, showId});
        id = showId;
    }
    refreshMetadata(type == "movie" ? "movie" : "show", id);
}

QVariantList Library::convertToMovies(int showId, int tmdbId)
{
    // Each file becomes a movie named as the scan would name it alone (the
    // folder's title when it has a year), keeps its watch state and
    // favourite, and stays a movie on rescans (kind_lock). Its show goes.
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
    m_db.commit();
    for (const QVariant &id : std::as_const(ids))
        processMovie(id.toInt());
    scheduleMetaStatus();
    scheduleChanged();
    return ids;
}

int Library::convertToShow(int movieId, int tmdbId)
{
    const QVariantMap movie = m_db.row("SELECT * FROM items WHERE id=? AND kind='movie'", {movieId});
    if (movie.isEmpty())
        return 0;
    const QFileInfo fi(movie.value("path").toString());
    const QString dir = QDir::cleanPath(fi.absolutePath());
    bool atRoot = false;
    for (const QVariant &v : m_settings->roots())
        atRoot |= QDir::cleanPath(v.toMap().value("path").toString()) == dir;

    // Its episodes: the movies in its folder, unless that's a library
    // folder's top level (full of unrelated films); then just it.
    QList<QVariantMap> files;
    if (atRoot) {
        files.append(movie);
    } else {
        for (const QVariant &v : m_db.rows("SELECT * FROM items WHERE kind='movie' AND missing=0"))
            if (QDir::cleanPath(QFileInfo(v.toMap().value("path").toString()).absolutePath()) == dir)
                files.append(v.toMap());
    }
    std::sort(files.begin(), files.end(), [](const QVariantMap &a, const QVariantMap &b) {
        return QString::compare(QFileInfo(a.value("path").toString()).fileName(),
                                QFileInfo(b.value("path").toString()).fileName(), Qt::CaseInsensitive)
            < 0;
    });

    // The show: named after its folder (or the movie, at the top level),
    // keyed like the scan keys a show folder.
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
    // Numbered as the names say (S01E02, "Episode 2"), else in name order.
    QSet<int> taken;
    QList<QPair<QVariantMap, ParsedName>> pending;
    for (const QVariantMap &f : std::as_const(files)) {
        const ParsedName p = FilenameParser::parse(QFileInfo(f.value("path").toString()).fileName());
        if (p.isEpisode() && p.episode > 0 && !taken.contains(qMax(1, p.season) * 10000 + p.episode))
            taken.insert(qMax(1, p.season) * 10000 + p.episode);
        pending.append({f, p});
    }
    int next = 1;
    for (const auto &[f, p] : std::as_const(pending)) {
        int season = 1, episode = 0;
        if (p.isEpisode() && p.episode > 0) {
            season = qMax(1, p.season);
            episode = p.episode;
        } else {
            while (taken.contains(10000 + next))
                ++next;
            episode = next;
            taken.insert(10000 + next);
        }
        m_db.write("UPDATE items SET kind='episode', kind_lock='episode', show_id=?, season=?, episode=?, episode_end=-1, "
                   "part=0, title=NULL, overview=NULL, still=NULL, poster=NULL, fanart=NULL, fanart_path=NULL, logo=NULL, "
                   "trailer=NULL, extras=0, genres=NULL, rating=0, runtime=0, year=0, tmdb_id=0, locked=0, meta_state=0, "
                   "category='', favorite=0, hidden=0 WHERE id=?",
                   {showId, season, episode, f.value("id")});
    }
    m_db.commit();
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
        for (const int pid : filmParts(id))
            m_db.write(
                "UPDATE items SET guess_title=?, guess_year=?, title=?, year=?, sort_title=?, locked=1, tmdb_id=0 WHERE id=?",
                {t, year, t, year, sortKey(t), pid});
    } else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.write("UPDATE shows SET guess_title=?, guess_year=?, title=?, year=?, sort_title=?, locked=1, tmdb_id=0 WHERE id=?",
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
    for (CardCache &cache : m_cards) {
        for (QVariant &v : cache.cards) {
            QVariantMap c = v.toMap();
            if (c.value("id").toInt() == id && c.value("type").toString() == type) {
                c.insert("isNew", false);
                v = c;
            }
        }
    }
}

QVariantMap Library::movieCard(const QVariantMap &r, bool brief)
{
    const double pos = r.value("position").toDouble();
    const double dur = r.value("duration").toDouble();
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
        // A saved position means a viewing in progress, also a rewatch of a
        // watched title (marking watched or finishing resets it to 0).
        {"progress", (dur > 0 && pos > 0) ? pos / dur : 0.0},
        {"watched", watched},
        {"favorite", r.value("favorite").toBool()},
        {"hidden", r.value("hidden").toBool()},
        {"category", r.value("category").toString()},
        {"runtimeText", runtimeText(r.value("runtime").toInt())},
        {"runtimeMin", r.value("runtime").toInt() > 0 ? r.value("runtime").toInt() : int(dur / 60)},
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
        // TMDB or local still, else one taken from the video ("-" = none possible).
        {"still",
         fileUrl(!r.value("still").toString().isEmpty()   ? r.value("still").toString()
                     : r.value("frame").toString() == "-" ? QString()
                                                          : r.value("frame").toString())},
        {"fanart", fileUrl(show.value("fanart").toString())},
        {"logo", fileUrl(show.value("logo").toString())},
        {"overview",
         r.value("overview").toString().isEmpty() ? show.value("overview").toString() : r.value("overview").toString()},
        // The episode's own, empty when it has none (the title page then says so, not the series').
        {"episodeOverview", r.value("overview").toString()},
        {"genres", show.value("genres").toString()},
        {"rating", r.value("rating").toDouble()},
        {"runtime", runtimeText(r.value("runtime").toInt())},
        // A saved position means a viewing in progress, also a rewatch of a
        // watched title (marking watched or finishing resets it to 0).
        {"progress", (dur > 0 && pos > 0) ? pos / dur : 0.0},
        {"watched", watched},
        {"favorite", show.value("favorite").toBool()},
        {"episodeFavorite", r.value("favorite").toBool()},
        {"airDate", r.value("air_date").toString()},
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

bool Library::isEmpty()
{
    return m_db.scalar("SELECT COUNT(*) FROM items WHERE missing=0").toInt() == 0;
}

QStringList Library::otherRoots() const
{
    // Read for every card list: from QSettings only after the folders change.
    if (m_otherRootsRead)
        return m_otherRoots;
    m_otherRoots.clear();
    for (const QVariant &v : m_settings->roots()) {
        const QVariantMap r = v.toMap();
        if (r.value("kind").toString() == "other")
            m_otherRoots << QDir::cleanPath(r.value("path").toString()) + '/';
    }
    m_otherRootsRead = true;
    return m_otherRoots;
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
    // by when they were last played.
    QList<QPair<qint64, QVariantMap>> resume;
    for (const QVariant &v : m_db.rows("SELECT * FROM items WHERE missing=0 AND position>30 AND hidden=0 "
                                       "AND show_id NOT IN (SELECT id FROM shows WHERE hidden=1) "
                                       "ORDER BY last_played DESC LIMIT ?",
                                       {max})) {
        const QVariantMap r = v.toMap();
        QVariantMap c;
        if (r.value("kind") == "movie") {
            // A film in parts: one tile for it, whichever part is under way.
            const int lead = filmParts(r.value("id").toInt()).constFirst();
            if (movies.contains(lead))
                continue;
            movies.insert(lead);
            c = cachedCard("movie", lead);
            if (c.isEmpty())
                c = filmCard(lead);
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
        shows.insert(v.toMap().value("id").toInt()); // nextUp skips them
    QList<QPair<qint64, QVariantMap>> next = nextUp(shows);
    for (auto &[lp, c] : next) {
        shows.insert(c.value("showId").toInt());
        c["resume"] = true;
        resume.append({lp, c});
    }
    // Then recently added titles that aren't already in the row and aren't
    // watched (a show: not every episode). When a title arrived is the later
    // of its file's date and the scan that found it.
    for (const QVariant &v : m_db.rows("SELECT * FROM items WHERE kind='movie' AND missing=0 AND hidden=0 AND watched=0 "
                                       "ORDER BY MAX(added_at, new_since) DESC LIMIT ?",
                                       {max})) {
        const QVariantMap r = v.toMap();
        const int lead = filmParts(r.value("id").toInt()).constFirst();
        if (!movies.contains(lead)) {
            movies.insert(lead);
            QVariantMap c = cachedCard("movie", lead);
            if (c.isEmpty())
                c = filmCard(lead);
            if (!c.value("watched").toBool())
                resume.append({qMax(r.value("added_at").toLongLong(), r.value("new_since").toLongLong()), c});
        }
    }
    for (const QVariant &v : m_db.rows("SELECT * FROM shows WHERE hidden=0 AND id IN "
                                       "(SELECT show_id FROM items WHERE missing=0 AND watched=0) "
                                       "ORDER BY MAX(added_at, new_since) DESC LIMIT ?",
                                       {max})) {
        const QVariantMap r = v.toMap();
        if (!shows.contains(r.value("id").toInt())) {
            QVariantMap c = cachedCard("show", r.value("id").toInt());
            resume.append(
                {qMax(r.value("added_at").toLongLong(), r.value("new_since").toLongLong()), c.isEmpty() ? showCard(r) : c});
        }
    }

    // One row, most recent first: what you were watching last, the next
    // episode of a show you're on, and what just arrived, by when.
    std::stable_sort(resume.begin(), resume.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    for (const auto &p : std::as_const(resume))
        out.append(p.second);
    return out.mid(0, max);
}

// Movies and shows of one category. A title's category is its own setting
// when set, otherwise "other" for titles in Other folders, else movie/show.
QVariantList Library::collect(const QString &what, bool hideWatched, bool hiddenOnly)
{
    QVariantList out;
    for (const QVariant &v : allCards(hiddenOnly)) {
        const QVariantMap c = v.toMap();
        if ((what == "all" || c.value("section").toString() == what) && (!hideWatched || !c.value("watched").toBool()))
            out.append(v);
    }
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
        const double dur = r.value("duration").toDouble(), pos = r.value("position").toDouble();
        all &= watched;
        any |= pos > 30;
        done += watched ? 1.0 : (dur > 0 ? pos / dur : 0.0);
        minutes += r.value("runtime").toInt() > 0 ? r.value("runtime").toInt() : int(dur / 60);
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

QVariantList Library::browse(const QString &what, const QString &sort, bool hideWatched)
{
    QVariantList out = collect(what, hideWatched, false);
    sortCards(out, sort, false, false);
    return out;
}

QVariantList Library::search(const QString &text, const QString &what)
{
    const QString needle = FilenameParser::normalized(text);
    if (needle.isEmpty())
        return browse(what, m_settings->sortOrder(), false);
    QVariantList out;
    // sortTitle is the normalized title, the form the needle is in. Only the
    // matches are sorted.
    for (const QVariant &v : collect(what, false, false))
        if (v.toMap().value("sortTitle").toString().contains(needle))
            out.append(v);
    sortCards(out, "title", false, false);
    return out;
}

int Library::hiddenCount()
{
    return int(allCards(true).size());
}

QVariantList Library::hiddenTitles()
{
    QVariantList out = collect("all", false, true);
    sortCards(out, "title", false, false);
    return out;
}

void Library::setHidden(const QString &type, int id, bool hidden)
{
    if (type == "movie")
        for (const int pid : filmParts(id))
            m_db.write("UPDATE items SET hidden=? WHERE id=?", {hidden ? 1 : 0, pid});
    else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.write("UPDATE shows SET hidden=? WHERE id=?", {hidden ? 1 : 0, showId});
    }
    scheduleChanged();
}

namespace {
// Files next to a video that belong to it: subtitles, .nfo, artwork named
// after it ("Movie.en.srt", "Movie-poster.jpg").
QStringList sidecars(const QString &video)
{
    const QFileInfo fi(video);
    QStringList out;
    const QString base = fi.completeBaseName();
    for (const QFileInfo &f : fi.absoluteDir().entryInfoList(QDir::Files)) {
        if (f.absoluteFilePath() == fi.absoluteFilePath())
            continue;
        const QString n = f.fileName();
        if (n.startsWith(base + '.') || n.startsWith(base + '-'))
            out << f.absoluteFilePath();
    }
    return out;
}

qint64 pathSize(const QString &path)
{
    const QFileInfo fi(path);
    if (!fi.isDir())
        return fi.size();
    qint64 total = 0;
    QDirIterator it(path, QDir::Files | QDir::Hidden | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
    while (it.hasNext())
        total += QFileInfo(it.next()).size();
    return total;
}
} // namespace

void Library::requestFileInfo(int itemId)
{
    const QString path = m_db.scalar("SELECT path FROM items WHERE id=?", {itemId}).toString();
    if (path.isEmpty())
        return;
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcher<QVariantMap>::finished, this, [this, watcher, itemId]() {
        emit fileInfoReady(itemId, watcher->result());
        watcher->deleteLater();
    });
    watcher->setFuture(QtConcurrent::run([path]() { return MediaProbe::probe(path); }));
}

QVariantMap Library::removalInfo(const QString &type, int id)
{
    QStringList paths;
    if (type == "movie") {
        // A film in parts: all of them.
        QStringList files;
        for (const int pid : filmParts(id))
            files << m_db.scalar("SELECT path FROM items WHERE id=?", {pid}).toString();
        const QString path = files.first();
        // A movie in its own folder ("Black.Bear.2020.720p/…mkv") is removed
        // with the folder, unless that folder holds other videos too.
        const QString parent = QDir::cleanPath(QFileInfo(path).absolutePath());
        bool isRoot = false;
        for (const QVariant &v : m_settings->roots())
            isRoot |= QDir::cleanPath(v.toMap().value("path").toString()) == parent;
        bool others = false;
        if (!isRoot && !QFileInfo(path).isDir()) {
            QDirIterator it(parent, QDir::Files, QDirIterator::Subdirectories);
            while (it.hasNext() && !others) {
                const QString f = it.next();
                others = !files.contains(f) && FilenameParser::isVideoFile(f);
            }
        }
        if (!isRoot && !others && !QFileInfo(path).isDir())
            paths << parent;
        else
            paths << files;
    } else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        const QString dir = QDir::cleanPath(m_db.scalar("SELECT dir FROM shows WHERE id=?", {showId}).toString());
        QSet<QString> own;
        for (const QVariant &v : m_db.rows("SELECT path FROM items WHERE show_id=?", {showId}))
            own.insert(QDir::cleanPath(v.toMap().value("path").toString()));
        // The whole show folder only when every video in it is this show's:
        // loose episodes in a shared folder ("Downloads/Show.S01E01.mkv")
        // must not take the folder's other videos with them.
        bool folderIsOwn = !dir.isEmpty() && dir != "." && QFileInfo(dir).isDir();
        for (const QVariant &v : m_settings->roots())
            folderIsOwn &= QDir::cleanPath(v.toMap().value("path").toString()) != dir;
        if (folderIsOwn) {
            QDirIterator it(dir, QDir::Files, QDirIterator::Subdirectories);
            while (it.hasNext() && folderIsOwn) {
                const QString f = QDir::cleanPath(it.next());
                folderIsOwn = !FilenameParser::isVideoFile(f) || own.contains(f);
            }
        }
        if (folderIsOwn) {
            paths << dir;
        } else {
            QStringList files(own.cbegin(), own.cend());
            files.sort();
            paths << files;
        }
    }
    paths.removeAll(QString());
    int files = 0;
    qint64 bytes = 0;
    for (const QString &p : paths) {
        if (QFileInfo(p).isDir()) {
            QDirIterator it(p, QDir::Files | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
            while (it.hasNext()) {
                it.next();
                ++files;
            }
        } else if (QFileInfo::exists(p)) {
            files += 1 + sidecars(p).size();
        }
        bytes += pathSize(p);
    }
    return {{"paths", paths}, {"files", files}, {"bytes", bytes}};
}

bool Library::removeTitle(const QString &type, int id, bool deleteFiles)
{
    const QStringList paths = removalInfo(type, id).value("paths").toStringList();
    QStringList excluded = m_settings->excludedPaths();
    bool ok = true;
    for (const QString &p : paths) {
        if (deleteFiles) {
            if (QFileInfo(p).isDir()) {
                ok &= QDir(p).removeRecursively();
            } else {
                for (const QString &f : sidecars(p))
                    ok &= QFile::remove(f);
                ok &= !QFileInfo::exists(p) || QFile::remove(p);
            }
        } else if (!excluded.contains(QDir::cleanPath(p))) {
            excluded << QDir::cleanPath(p); // keep it out of future scans
        }
    }
    if (!deleteFiles)
        m_settings->setExcludedPaths(excluded);
    if (!ok) {
        // Read-only card, permissions...: keep the title (and its watch state);
        // a rescan drops whatever was deleted.
        qWarning() << "Could not delete all files of" << type << id << paths;
        rescan();
        return false;
    }

    if (type == "movie") {
        for (const int pid : filmParts(id))
            m_db.write("DELETE FROM items WHERE id=?", {pid});
    } else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.write("DELETE FROM items WHERE show_id=?", {showId});
        m_db.write("DELETE FROM seasons WHERE show_id=?", {showId});
        m_db.write("DELETE FROM shows WHERE id=?", {showId});
    }
    scheduleChanged();
    return true;
}

void Library::restorePath(const QString &path)
{
    QStringList excluded = m_settings->excludedPaths();
    excluded.removeAll(path);
    m_settings->setExcludedPaths(excluded);
    rescan();
}

void Library::setCategory(const QString &type, int id, const QString &category)
{
    if (type == "movie")
        for (const int pid : filmParts(id))
            m_db.write("UPDATE items SET category=? WHERE id=?", {category, pid});
    else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.write("UPDATE shows SET category=? WHERE id=?", {category, showId});
    }
    scheduleChanged();
}

QVariantMap Library::details(const QString &type, int id)
{
    if (type == "movie") {
        // A film in parts: the page is the film's (its first part's row),
        // with the parts listed and Play going to the part under way.
        const QList<int> partIds = filmParts(id);
        id = partIds.first();
        // Every part's row in one query.
        QHash<int, QVariantMap> partRows;
        QStringList marks;
        QVariantList ids;
        for (const int pid : partIds) {
            marks << QStringLiteral("?");
            ids << pid;
        }
        for (const QVariant &v : m_db.rows("SELECT * FROM items WHERE id IN (" + marks.join(',') + ")", ids))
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
        if (partIds.size() > 1) {
            QVariantList parts;
            QVariantMap next; // the part in progress, else the first unwatched
            qint64 latest = -1;
            for (const int pid : partIds) {
                const QVariantMap p = partRows.value(pid);
                const double pos = p.value("position").toDouble(), dur = p.value("duration").toDouble();
                const bool watched = p.value("watched").toBool();
                const QString frame = p.value("frame").toString();
                parts.append(QVariantMap{
                    {"id", pid},
                    {"type", "part"},
                    {"part", p.value("part")},
                    {"code", tr("Part %1").arg(p.value("part").toInt())},
                    {"episodeTitle", QString()},
                    {"title", d.value("title")},
                    {"still", fileUrl(frame == QLatin1String("-") ? QString() : frame)},
                    {"fanart", d.value("fanart")},
                    {"runtime", runtimeText(p.value("runtime").toInt() > 0 ? p.value("runtime").toInt() : int(dur / 60))},
                    {"progress", dur > 0 && pos > 0 ? pos / dur : 0.0},
                    {"watched", watched},
                });
                if (pos > 30 && p.value("last_played").toLongLong() > latest) {
                    latest = p.value("last_played").toLongLong();
                    next = p;
                }
            }
            if (next.isEmpty())
                for (const int pid : partIds)
                    if (const QVariantMap p = partRows.value(pid); !p.isEmpty() && !p.value("watched").toBool()) {
                        next = p;
                        break;
                    }
            if (!next.isEmpty())
                play = next;
            d["parts"] = parts;
            d["playLabel"] = tr("Part %1").arg(play.value("part").toInt());
        }
        d["position"] = play.value("position").toDouble();
        d["duration"] = play.value("duration").toDouble();
        d["playId"] = play.value("id");
        d["resume"] = play.value("position").toDouble() > 30;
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
    QVariantList favorites; // their own tab before the seasons
    for (const QVariant &v :
         m_db.rows("SELECT * FROM items WHERE show_id=? AND missing=0 ORDER BY season, episode, path", {showId})) {
        const QVariantMap card = episodeCard(v.toMap(), s);
        bySeason[v.toMap().value("season").toInt()].append(card);
        if (v.toMap().value("favorite").toBool())
            favorites.append(card);
    }
    QHash<int, QVariantMap> seasonRows;
    for (const QVariant &v : m_db.rows("SELECT * FROM seasons WHERE show_id=?", {showId}))
        seasonRows.insert(v.toMap().value("season").toInt(), v.toMap());
    // Regular seasons first, specials last.
    QList<int> order = bySeason.keys();
    std::stable_partition(order.begin(), order.end(), [](int n) { return n > 0; });
    for (int n : order) {
        const QVariantMap sr = seasonRows.value(n);
        const QVariantList eps = bySeason.value(n);
        int seen = 0;
        for (const QVariant &e : eps)
            seen += e.toMap().value("watched").toBool();
        seasons.append(QVariantMap{
            {"season", n},
            {"title",
             n == 0 ? tr("Specials")
                    : (sr.value("title").toString().isEmpty() ? tr("Season %1").arg(n) : sr.value("title").toString())},
            {"poster", fileUrl(sr.value("poster").toString())},
            {"episodes", eps},
            {"watched", seen == eps.size()},
        });
    }
    if (!favorites.isEmpty()) {
        bool allSeen = true;
        for (const QVariant &e : favorites)
            allSeen &= e.toMap().value("watched").toBool();
        seasons.prepend(QVariantMap{
            {"season", -1}, {"title", tr("Favorites")}, {"favorites", true}, {"episodes", favorites}, {"watched", allSeen}});
    }
    d["seasons"] = seasons;

    // Episode to play from the big Play button: the one asked for, else the
    // one in progress, else the next after the last watched, else the first
    // unwatched, else the first.
    QVariantMap target;
    if (type == "episode")
        target = m_db.row("SELECT * FROM items WHERE id=?", {id});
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
        {"position", r.value("position").toDouble()},
        {"duration", r.value("duration").toDouble()},
        {"subDelay", r.value("sub_delay").toDouble()},
        {"sid", r.value("sid").toString()},
        {"aid", r.value("aid").toString()},
        {"subFile", r.value("sub_file").toString()},
        {"kind", r.value("kind")},
        {"nextId", nextEpisode(itemId)},
        {"season", r.value("kind") == "episode" ? r.value("season").toInt() : 0},
        {"episode", r.value("kind") == "episode" ? r.value("episode").toInt() : 0},
        {"showId", r.value("show_id").toInt()},
    };
    if (r.value("kind") == "episode") {
        const QVariantMap c = episodeCard(r, showRow(r.value("show_id").toInt()));
        out["title"] = c.value("title");
        out["subtitle"] = c.value("subtitle");
        out["searchTitle"] = c.value("title");
        out["still"] = c.value("still");
        out["code"] = c.value("code");
        out["episodeTitle"] = c.value("episodeTitle");
        out["logo"] = c.value("logo"); // the show's
    } else {
        out["title"] = displayTitle(r);
        out["subtitle"] = displayYear(r) > 0 ? QString::number(displayYear(r)) : QString();
        out["logo"] = fileUrl(r.value("logo").toString());
        if (const int part = r.value("part").toInt(); part > 0 && filmParts(itemId).size() > 1) {
            out["part"] = part;
            out["parts"] = int(filmParts(itemId).size());
            out["code"] = tr("Part %1").arg(part);
            const QString frame = r.value("frame").toString();
            out["still"] = fileUrl(frame == QLatin1String("-") ? QString() : frame);
        }
    }
    return out;
}

int Library::nextEpisode(int itemId)
{
    const QVariantMap r = m_db.row("SELECT show_id, season, episode, kind FROM items WHERE id=?", {itemId});
    if (r.value("kind") == "movie") {
        // A film in parts: the next part, as the next episode would be.
        const QList<int> parts = filmParts(itemId);
        const qsizetype i = parts.indexOf(itemId);
        return i >= 0 && i + 1 < parts.size() ? parts.at(i + 1) : -1;
    }
    if (r.value("kind") != "episode")
        return -1;
    const QVariant next
        = m_db.scalar("SELECT id FROM items WHERE show_id=? AND missing=0 AND season>0 AND (season*10000+episode) > ? "
                      "ORDER BY season, episode LIMIT 1",
                      {r.value("show_id"), r.value("season").toInt() * 10000 + r.value("episode").toInt()});
    return next.isValid() ? next.toInt() : -1;
}

bool Library::saveProgress(int itemId, double position, double duration)
{
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    if (duration > 0 && position / duration >= kWatchedThreshold) {
        const bool was = m_db.scalar("SELECT watched FROM items WHERE id=?", {itemId}).toBool();
        // Played to the end: watched by playing, whatever it was before.
        m_db.write("UPDATE items SET watched=1, watched_via='play', position=0, duration=?, last_played=?, "
                   "play_count=play_count+? WHERE id=?",
                   {duration, now, was ? 0 : 1, itemId});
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
    // Watched titles, by how: played (to the end, in Kinazala) or marked.
    const QVariantMap w
        = m_db.row("SELECT SUM(kind='movie' AND watched_via='play') AS mp, SUM(kind='movie' AND watched_via='mark') AS mm, "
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

    // Time actually spent watching, and what it was spent on.
    const QVariantList sessions
        = m_db.rows("SELECT p.seconds, p.item_id, i.kind, i.genres, i.year, i.directors, s.genres AS sgenres, s.year AS syear, "
                    "s.creators FROM plays p JOIN items i ON i.id=p.item_id LEFT JOIN shows s ON s.id=i.show_id "
                    "WHERE ?=0 OR p.at>=?",
                    {since, since});
    double total = 0;
    QHash<QString, double> genres, decades;
    QHash<QString, QSet<int>> directors; // director -> movies of theirs played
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
            for (const QString &d : r.value("directors").toString().split(QStringLiteral(", "), Qt::SkipEmptyParts))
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
    // A favourite director only when more than one of their films was played.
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

void Library::setWatched(const QString &type, int id, bool watched)
{
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    // Marked by hand: "mark" for what wasn't watched yet (a title already
    // watched by playing keeps that); unmarking clears it.
    const QString via = QStringLiteral("watched_via=CASE WHEN ? THEN (CASE WHEN watched=1 THEN watched_via ELSE 'mark' END) "
                                       "ELSE '' END");
    if (type == "show")
        m_db.write("UPDATE items SET " + via
                       + ", watched=?, position=0, last_played=CASE WHEN ? THEN ? ELSE last_played END "
                         "WHERE show_id=?",
                   {watched, watched, watched, now, id});
    else // a film in parts: all of them ("episode" is one part, from its tile)
        for (const int pid : type == "movie" ? filmParts(id) : QList<int>{id})
            m_db.write("UPDATE items SET " + via
                           + ", watched=?, position=0, last_played=CASE WHEN ? THEN ? ELSE last_played END "
                             "WHERE id=?",
                       {watched, watched, watched, now, pid});
    scheduleChanged();
}

void Library::setSeasonWatched(int showId, int season, bool watched)
{
    m_db.write("UPDATE items SET watched_via=CASE WHEN ? THEN (CASE WHEN watched=1 THEN watched_via ELSE 'mark' END) "
               "ELSE '' END, watched=?, position=0 WHERE show_id=? AND season=?",
               {watched, watched, showId, season});
    scheduleChanged();
}

void Library::toggleEpisodeFavorite(int itemId)
{
    m_db.write("UPDATE items SET favorite=1-favorite WHERE id=? AND kind='episode'", {itemId});
    scheduleChanged();
}

void Library::toggleFavorite(const QString &type, int id)
{
    if (type == "movie") {
        // A film in parts: every part follows the first.
        const bool on = !m_db.scalar("SELECT favorite FROM items WHERE id=?", {filmParts(id).constFirst()}).toBool();
        for (const int pid : filmParts(id))
            m_db.write("UPDATE items SET favorite=? WHERE id=?", {on, pid});
    } else {
        const int showId = type == "show" ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
        m_db.write("UPDATE shows SET favorite=1-favorite WHERE id=?", {showId});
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

// The mount folder of the drive a path is on: "/run/media/deck/SanDisk/x" →
// "/run/media/deck/SanDisk". Empty for paths on the internal disk.
QString Library::driveRoot(const QString &path)
{
    const QStringList parts = path.split(QLatin1Char('/'), Qt::SkipEmptyParts);
    if (parts.size() > 3 && parts.at(0) == QLatin1String("run") && parts.at(1) == QLatin1String("media"))
        return QLatin1Char('/') + parts.mid(0, 4).join(QLatin1Char('/'));
    if (parts.size() > 1 && (parts.at(0) == QLatin1String("media") || parts.at(0) == QLatin1String("mnt")))
        return QLatin1Char('/') + parts.mid(0, 2).join(QLatin1Char('/'));
    return {};
}

QStringList Library::absentDrives()
{
    QStringList names;
    QSet<QString> roots;
    for (const QVariant &v : m_db.rows("SELECT path FROM items WHERE missing=1")) {
        const QString path = v.toMap().value("path").toString();
        const QString root = driveRoot(path);
        if (root.isEmpty() || roots.contains(root))
            continue;
        roots.insert(root);
        if (!QFileInfo::exists(root))
            names.append(driveName(path));
    }
    return names;
}

QVariantMap Library::fileState(int itemId)
{
    const QString path = m_db.scalar("SELECT path FROM items WHERE id=?", {itemId}).toString();
    if (path.isEmpty() || QFileInfo::exists(path))
        return {{"state", "ok"}};
    const QString root = driveRoot(path);
    if (!root.isEmpty() && !QFileInfo::exists(root))
        return {{"state", "drive"}, {"drive", driveName(path)}, {"path", path}};
    return {{"state", "missing"}, {"path", path}};
}

// The drive a path is on, by its mount folder: "/run/media/deck/SanDisk/x" → "SanDisk".
// Empty for paths on the internal disk.
QString Library::driveName(const QString &path)
{
    const QStringList parts = path.split(QLatin1Char('/'), Qt::SkipEmptyParts);
    if (parts.size() > 3 && parts.at(0) == QLatin1String("run") && parts.at(1) == QLatin1String("media"))
        return parts.at(3);
    if (parts.size() > 1 && (parts.at(0) == QLatin1String("media") || parts.at(0) == QLatin1String("mnt")))
        return parts.at(1);
    return {};
}

QVariantList Library::quickLocations()
{
    QVariantList out;
    auto add = [&out](const QString &name, const QString &path) {
        if (QFileInfo(path).isDir())
            out.append(QVariantMap{{"name", name}, {"path", path}});
    };
    // SD cards and USB drives first (SteamOS mounts them under /run/media):
    // that is where a Deck's library usually lives.
    for (const QStorageInfo &s : QStorageInfo::mountedVolumes()) {
        const QString root = s.rootPath();
        if (root.startsWith("/run/media/") || root.startsWith("/media/") || root.startsWith("/mnt/"))
            add(s.displayName().isEmpty() ? root : s.displayName(), root);
    }
    const QString home = QDir::homePath();
    add(tr("Home"), home);
    add(tr("Videos"), QStandardPaths::writableLocation(QStandardPaths::MoviesLocation));
    add(tr("Downloads"), QStandardPaths::writableLocation(QStandardPaths::DownloadLocation));
    return out;
}
