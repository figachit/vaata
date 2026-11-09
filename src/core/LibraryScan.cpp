// Scanning the library folders into the database, and the background work on files: content hashes and video stills.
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

// What a scan works with: the rows already known, and what it found and
// changed so far (reported when it's done).
struct ScanState {
    // An existing row, keyed by path.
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
    QHash<QString, int> showIds; // show key -> id
    // Known files not found by this scan, by size: a new file may be one of
    // them moved or renamed, and then keeps its watch state and metadata.
    QHash<qint64, QList<QString>> gone;
    // Titles that arrive after the first scan are new until first focused;
    // on the first scan everything arrives at once, so nothing is.
    qint64 newSince = 0;

    QSet<QString> seen;
    QSet<int> showsWithNew;
    QHash<int, qint64> showAdded;
    QSet<int> newShows;
    QSet<int> moved; // item ids that followed their file
    QHash<int, int> movedFromShow; // item id -> show it belonged to
    int added = 0;
    int returnedMovies = 0;
    QSet<int> returnedShows;
    QString returnedFrom;
    int goneMovies = 0;
    QSet<int> goneShows;
    QString goneFrom;

    // The known path a new file was moved from (same size, and the same
    // content hash, or the same name when either has no hash yet), if any.
    QString movedFrom(const ScanEntry &e)
    {
        const auto it = gone.find(e.size);
        if (it == gone.end())
            return {};
        const QString name = QFileInfo(e.path).fileName();
        for (const QString &old : std::as_const(*it)) {
            const QString &h = known[old].hash;
            const bool bothHashed = !e.hash.isEmpty() && !h.isEmpty() && h != QLatin1String("-");
            if (bothHashed ? h == e.hash : QFileInfo(old).fileName() == name) {
                const QString match = old; // a copy: removing it frees old
                it->removeOne(match);
                return match;
            }
        }
        return {};
    }
};

void Library::applyScan(const QList<ScanEntry> &entries)
{
    ScanState st;
    loadScanState(st, entries);
    m_db.transaction();
    for (const ScanEntry &found : entries)
        if (!st.seen.contains(found.path))
            applyScanEntry(st, found);
    for (auto it = st.showAdded.cbegin(); it != st.showAdded.cend(); ++it)
        m_db.write("UPDATE shows SET added_at=? WHERE id=? AND added_at<?", {it.value(), it.key(), it.value()});
    // A new show, or new episodes of one already here: the show is new again.
    if (st.newSince > 0)
        for (const int id : std::as_const(st.showsWithNew))
            m_db.write("UPDATE shows SET new_since=? WHERE id=?", {st.newSince, id});
    markMissing(st);
    keepMovedShows(st);
    if (!commitOrReport()) {
        setStatus(tr("Couldn't save the library (is the disk full?)"));
        return;
    }
    finishScan(st);
}

void Library::loadScanState(ScanState &st, const QList<ScanEntry> &entries)
{
    QSqlQuery q = m_db.exec("SELECT id, path, size, mtime, fhash, show_id, missing, kind, season, episode, episode_end, "
                            "guess_title, guess_year, locked, kind_lock, part FROM items");
    while (q.next())
        st.known.insert(q.value(1).toString(),
                        {q.value(0).toInt(), q.value(2).toLongLong(), q.value(3).toLongLong(), q.value(4).toString(),
                         q.value(5).toInt(), q.value(6).toBool(), q.value(7).toString(), q.value(8).toInt(), q.value(9).toInt(),
                         q.value(10).toInt(), q.value(11).toString(), q.value(12).toInt(), q.value(13).toBool(),
                         q.value(14).toString(), q.value(15).toInt()});
    QSqlQuery shows = m_db.exec("SELECT id, key FROM shows");
    while (shows.next())
        st.showIds.insert(shows.value(1).toString(), shows.value(0).toInt());

    QSet<QString> scanned;
    for (const ScanEntry &e : entries)
        scanned.insert(e.path);
    for (auto it = st.known.cbegin(); it != st.known.cend(); ++it)
        if (!scanned.contains(it.key()) && it->size > 0)
            st.gone[it->size].append(it.key());
    st.newSince = st.known.isEmpty() ? 0 : QDateTime::currentSecsSinceEpoch();
}

// What the user made a file stays, whatever its name says: a movie (from a
// show's file), or an episode in the show it was put in, at its place there
// (the show keeps its key, so the lookup in applyScanEntry finds it).
void Library::keepUserKind(ScanEntry &e, const ScanState &st)
{
    const auto k = st.known.constFind(e.path);
    if (k == st.known.constEnd())
        return;
    if (k->kindLock == QLatin1String("movie") && e.kind == ScanEntry::Episode) {
        e.kind = ScanEntry::Movie;
        e.season = e.episode = 0;
        e.episodeEnd = -1;
        e.title = k->guessTitle;
        e.year = k->guessYear;
    } else if (k->kindLock == QLatin1String("episode") && e.kind == ScanEntry::Movie) {
        const QVariantMap s = m_db.row("SELECT key, dir, guess_title, guess_year FROM shows WHERE id=?", {k->showId});
        if (s.isEmpty())
            return;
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

void Library::applyScanEntry(ScanState &st, const ScanEntry &found)
{
    st.seen.insert(found.path);
    ScanEntry e = found;
    keepUserKind(e, st);

    int showId = 0;
    if (e.kind == ScanEntry::Episode) {
        showId = st.showIds.value(e.showKey);
        if (!showId) {
            showId = m_db.write("INSERT INTO shows(key, dir, guess_title, guess_year, sort_title, added_at) VALUES(?,?,?,?,?,?)",
                                {e.showKey, e.showDir, e.showTitle, e.showYear, sortKey(e.showTitle), e.mtime})
                         .toInt();
            st.showIds.insert(e.showKey, showId);
            st.newShows.insert(showId);
        }
        st.showAdded[showId] = qMax(st.showAdded.value(showId), e.mtime);
    }

    auto it = st.known.constFind(e.path);
    const QString kind = e.kind == ScanEntry::Movie ? "movie" : "episode";
    if (it == st.known.constEnd()) {
        if (const QString old = st.movedFrom(e); !old.isEmpty()) {
            it = st.known.constFind(old);
            st.moved.insert(it->id);
            st.movedFromShow.insert(it->id, it->showId);
            m_db.write("UPDATE items SET path=?, fhash=COALESCE(NULLIF(?,''), fhash) WHERE id=?", {e.path, e.hash, it->id});
        }
    }
    if (it == st.known.constEnd()) {
        m_db.write("INSERT INTO items(path, kind, show_id, season, episode, episode_end, guess_title, guess_year, "
                   "sort_title, size, mtime, added_at, fhash, new_since, part) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,NULLIF(?,''),?,?)",
                   {e.path, kind, showId, e.season, e.episode, e.episodeEnd, e.title, e.year, sortKey(e.title), e.size, e.mtime,
                    e.mtime, e.hash, st.newSince, e.part});
        if (showId)
            st.showsWithNew.insert(showId);
        ++st.added;
        return;
    }
    // Back after its drive was away (unplugged SD card): count the title
    // once, a show for all its episodes, and note the drive.
    if (it->missing && !st.moved.contains(it->id)) {
        if (kind == QLatin1String("movie"))
            ++st.returnedMovies;
        else
            st.returnedShows.insert(showId);
        st.returnedFrom = driveName(e.path);
    }
    // Most files are just as they were: leave their row alone.
    const bool same = !it->missing && !st.moved.contains(it->id) && it->kind == kind && it->showId == showId
        && it->season == e.season && it->episode == e.episode && it->episodeEnd == e.episodeEnd && it->size == e.size
        && it->mtime == e.mtime && it->part == e.part && (it->locked || (it->guessTitle == e.title && it->guessYear == e.year));
    if (!same)
        m_db.write("UPDATE items SET missing=0, kind=?, show_id=?, season=?, episode=?, episode_end=?, size=?, mtime=?, "
                   "part=?, guess_title=CASE WHEN locked=1 THEN guess_title ELSE ? END, "
                   "guess_year=CASE WHEN locked=1 THEN guess_year ELSE ? END WHERE id=?",
                   {kind, showId, e.season, e.episode, e.episodeEnd, e.size, e.mtime, e.part, e.title, e.year, it->id});
}

// Anything not seen is missing (keeps watch state for unplugged SD cards).
// Titles whose whole drive went away are counted, to say so.
void Library::markMissing(ScanState &st)
{
    QHash<QString, bool> rootThere; // one check per drive, not per file
    for (auto it = st.known.cbegin(); it != st.known.cend(); ++it) {
        if (it->missing || st.seen.contains(it.key()) || st.moved.contains(it->id))
            continue;
        m_db.write("UPDATE items SET missing=1 WHERE id=?", {it->id});
        const QString root = driveRoot(it.key());
        auto there = rootThere.find(root);
        if (there == rootThere.end())
            there = rootThere.insert(root, root.isEmpty() || QFileInfo::exists(root));
        if (!*there) {
            if (it->kind == QLatin1String("movie"))
                ++st.goneMovies;
            else
                st.goneShows.insert(it->showId);
            st.goneFrom = driveName(it.key());
        }
    }
}

// A show folder that moved or was renamed: the new show row holds only
// episodes that came from one old show, which has nothing left on disk.
// Keep the old show (favorite, hidden, category, artwork, match).
void Library::keepMovedShows(const ScanState &st)
{
    for (int newId : std::as_const(st.newShows)) {
        int oldId = 0;
        bool allMoved = true;
        for (const QVariant &v : m_db.rows("SELECT id FROM items WHERE show_id=?", {newId})) {
            const int from = st.movedFromShow.value(v.toMap().value("id").toInt(), 0);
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
}

// Saved: say what changed, and start the work that follows a scan.
void Library::finishScan(const ScanState &st)
{
    setStatus(st.added == 0 ? QString() : st.added == 1 ? tr("Found 1 new file") : tr("Found %1 new files").arg(st.added));
    if (const int titles = st.returnedMovies + int(st.returnedShows.size()); titles > 0)
        emit titlesReturned(titles, st.returnedFrom);
    if (const int titles = st.goneMovies + int(st.goneShows.size()); titles > 0)
        emit titlesGone(titles, st.goneFrom);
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
