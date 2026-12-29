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
#include <QPromise>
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
QStringList sidecars(const QString &video)
{
    const QFileInfo fi(video);
    auto belongs
        = [](const QString &name, const QString &base) { return name.startsWith(base + '.') || name.startsWith(base + '-'); };
    const QString base = fi.completeBaseName();
    QFileInfoList files;
    QStringList longer; // "Heat-4K.mkv" beside "Heat.mkv"
    for (const QFileInfo &f : fi.absoluteDir().entryInfoList(QDir::Files)) {
        const QString n = f.fileName();
        if (f.absoluteFilePath() == fi.absoluteFilePath() || !belongs(n, base))
            continue;
        if (FilenameParser::isVideoFile(n) && !FilenameParser::isBonusClip(n, {n, fi.fileName()}, false))
            longer << f.completeBaseName();
        else
            files << f;
    }
    QStringList out;
    for (const QFileInfo &f : std::as_const(files))
        if (std::none_of(longer.cbegin(), longer.cend(), [&](const QString &other) { return belongs(f.fileName(), other); }))
            out << f.absoluteFilePath();
    return out;
}

// Anything else may be the user's own.
bool goesWithVideos(const QFileInfo &file, const QStringList &bases)
{
    const QString name = file.fileName(), lower = name.toLower();
    if (std::any_of(bases.cbegin(), bases.cend(),
                    [&](const QString &b) { return name.startsWith(b + '.') || name.startsWith(b + '-'); }))
        return true;
    static const QSet<QString> system{".ds_store", ".directory", "thumbs.db", "desktop.ini"};
    static const QSet<QString> kinds{"nfo", "srt", "ass", "ssa", "vtt", "sub", "idx", "sup", "smi", "tbn", "sfv", "srr", "srs"};
    static const QSet<QString> pictures{"jpg", "jpeg", "png", "webp"}, pictureFolders{".actors", "extrafanart", "extrathumbs"};
    static const QRegularExpression artwork(QStringLiteral(
        "^(?:season[\\w-]*-|movie-)?(?:poster|folder|cover|fanart|backdrop|background|banner|logo|clearlogo|clearart|"
        "landscape|thumb|disc|discart|keyart)\\d*$"));
    if (system.contains(lower) || lower.startsWith(QLatin1String("._")) || lower == QLatin1String("theme.mp3")
        || kinds.contains(file.suffix().toLower()))
        return true;
    return pictures.contains(file.suffix().toLower())
        && (artwork.match(file.completeBaseName().toLower()).hasMatch()
            || pictureFolders.contains(file.dir().dirName().toLower()));
}

bool holdsOtherFiles(const QString &folder, const QStringList &videos)
{
    QStringList bases;
    for (const QString &v : videos)
        bases << QFileInfo(v).completeBaseName();
    QDirIterator it(folder, QDir::Files | QDir::Hidden | QDir::System, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        it.next();
        const QFileInfo f = it.fileInfo();
        if ((f.isHidden() || !FilenameParser::isVideoFile(f.fileName())) && !goesWithVideos(f, bases))
            return true;
    }
    return false;
}

QStringList discPaths(const QString &folder)
{
    const QDir dir(folder);
    QStringList parts, bases{dir.dirName()};
    for (const char *name : {"AUDIO_TS", "BDMV", "CERTIFICATE", "VIDEO_TS"})
        if (dir.exists(name))
            parts << dir.filePath(name);
    QMap<QString, QString> loose;
    if (!dir.exists("VIDEO_TS") && !dir.exists("BDMV"))
        for (const QFileInfo &f : dir.entryInfoList({"VIDEO_TS.*", "VTS_*.*"}, QDir::Files, QDir::Name)) {
            const QString kind = f.suffix().toLower();
            if (kind == QLatin1String("vob") || (!loose.contains(f.completeBaseName()) && (kind == "ifo" || kind == "bup")))
                loose[f.completeBaseName()] = f.absoluteFilePath();
        }
    bases << loose.keys();
    QDirIterator it(folder, QDir::Files | QDir::Hidden | QDir::System, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        const QString path = it.next();
        const QFileInfo f = it.fileInfo();
        if (std::any_of(parts.cbegin(), parts.cend(), [&](const QString &p) { return path.startsWith(p + '/'); })
            || goesWithVideos(f, bases)
            || (FilenameParser::isVideoFile(f.fileName())
                && FilenameParser::isBonusClip(f.fileName(), {dir.dirName(), f.fileName()}, true)))
            continue;
        return parts + loose.values();
    }
    return {folder};
}

QString idList(const QList<int> &items)
{
    QStringList out;
    for (const int item : items)
        out << QString::number(item);
    return out.join(',');
}

void eraseFiles(QPromise<bool> &promise, const QStringList &paths, const std::atomic_bool *stopping)
{
    QStringList files;
    for (const QString &p : paths) {
        const QFileInfo fi(p);
        if (fi.isDir() && !fi.isSymLink()) {
            QDirIterator it(p, QDir::Files, QDirIterator::Subdirectories);
            while (it.hasNext())
                files << it.next();
        } else if (!fi.isDir() && fi.exists()) {
            files << sidecars(p) << p;
        }
    }
    promise.setProgressRange(0, int(files.size()));
    bool ok = true;
    for (int i = 0; i < files.size() && !*stopping; ++i) {
        ok &= QFile::remove(files.at(i)) || !QFileInfo::exists(files.at(i));
        promise.setProgressValue(i + 1);
    }
    // The folders, hidden files, and links to what is gone now.
    for (const QString &p : paths) {
        if (*stopping)
            break;
        if (QFileInfo(p).isDir())
            ok &= QDir(p).removeRecursively();
        else if (QFileInfo(p).isSymLink())
            ok &= QFile::remove(p);
    }
    promise.addResult(ok);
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

// To delete, the folder must hold nothing else: a video in "Documents" must not take the documents along.
QStringList Library::moviePaths(const QList<Copy> &copies, bool deleting)
{
    QStringList all;
    QList<QStringList> perCopy;
    for (const Copy &c : copies) {
        QStringList files;
        for (const int part : c.ids)
            files << m_db.scalar("SELECT path FROM items WHERE id=?", {part}).toString();
        perCopy << files;
        all << files;
    }
    QStringList paths;
    for (const QStringList &files : std::as_const(perCopy)) {
        const QString &path = files.first();
        QString parent = QDir::cleanPath(QFileInfo(path).absolutePath());
        const QString last = QDir::cleanPath(QFileInfo(files.last()).absolutePath());
        if (last != parent && !isLibraryRoot(parent) && !isLibraryRoot(last))
            parent = QDir::cleanPath(DiscInfo::filmFolder(path));
        const bool isRoot = isLibraryRoot(parent)
            || !FilenameParser::kindOfFolder(QFileInfo(parent).fileName()).isEmpty(); // "Movies" stays, also when empty
        bool others = !QFileInfo(parent).isDir();
        if (!isRoot && !others && !QFileInfo(path).isDir()) {
            QStringList names;
            for (const QString &f : files)
                names << QFileInfo(f).fileName();
            QDirIterator it(parent, QDir::Files, QDirIterator::Subdirectories);
            while (it.hasNext() && !others) {
                const QString f = it.next();
                others = !all.contains(f) && FilenameParser::isVideoFile(f)
                    && !FilenameParser::isBonusClip(it.fileName(), names + QStringList{it.fileName()}, true);
            }
        }
        if (deleting && !isRoot && !others)
            others = holdsOtherFiles(parent, files);
        if (!isRoot && !others && !QFileInfo(path).isDir())
            paths << parent;
        else
            for (const QString &f : files)
                paths << (deleting && QFileInfo(f).isDir() ? discPaths(f) : QStringList{f});
    }
    paths.removeDuplicates();
    // Links after what they lead to, or one is left behind.
    std::stable_partition(paths.begin(), paths.end(), [](const QString &p) { return QFileInfo(p).canonicalFilePath() == p; });
    const QStringList found = paths;
    paths.removeIf([&found](const QString &p) {
        return std::any_of(found.cbegin(), found.cend(), [&p](const QString &f) { return p.startsWith(f + QLatin1Char('/')); });
    });
    return paths;
}

QVariantMap Library::removalInfo(const QString &type, int id, bool deleting)
{
    QStringList paths;
    int versions = 1, away = 0;
    bool linked = false;
    QVariantList choices;
    if (type == "movie" || type == "version") {
        const Movie *movie = type == "movie" ? movieOf(id) : nullptr;
        QList<Copy> copies;
        if (movie)
            copies = movie->shown + movie->hidden;
        else
            copies.append({filmParts(id), {}});
        versions = int(copies.size());
        if (versions > 1)
            choices = versionTiles(copies, {});
        paths = moviePaths(copies, deleting);
        // The same file by another path (a link) would go too.
        if (type == "version") {
            QSet<QString> going;
            for (const QString &p : std::as_const(paths))
                going.insert(QFileInfo(p).canonicalFilePath());
            going.remove(QString());
            const QList<int> own = filmParts(id);
            for (const int item : movieIds(id)) {
                if (own.contains(item))
                    continue;
                const QString real
                    = QFileInfo(m_db.scalar("SELECT path FROM items WHERE id=?", {item}).toString()).canonicalFilePath();
                linked |= !real.isEmpty() && std::any_of(going.cbegin(), going.cend(), [&real](const QString &p) {
                    return real == p || real.startsWith(p + QLatin1Char('/'));
                });
            }
        }
        const QList<int> gone = movie ? movie->away : QList<int>();
        for (const int item : gone) {
            const QVariantMap r = m_db.row("SELECT path, part FROM items WHERE id=?", {item});
            const QString root = driveRoot(r.value("path").toString());
            away += r.value("part").toInt() < 2 && !root.isEmpty() && driveAway(root) ? 1 : 0;
        }
    } else {
        const int showId = showIdOf(type, id);
        const QString dir = QDir::cleanPath(m_db.scalar("SELECT dir FROM shows WHERE id=?", {showId}).toString());
        QSet<QString> own;
        for (const QVariant &v : m_db.rows("SELECT path FROM items WHERE show_id=?", {showId}))
            own.insert(QDir::cleanPath(v.toMap().value("path").toString()));
        // Loose episodes in a shared folder must not take the other videos along.
        bool folderIsOwn = !dir.isEmpty() && dir != "." && QFileInfo(dir).isDir() && !isLibraryRoot(dir);
        if (folderIsOwn) {
            QDirIterator it(dir, QDir::Files, QDirIterator::Subdirectories);
            while (it.hasNext() && folderIsOwn) {
                const QString f = QDir::cleanPath(it.next());
                folderIsOwn = !FilenameParser::isVideoFile(f) || own.contains(f);
            }
        }
        QStringList files(own.cbegin(), own.cend());
        files.sort();
        if (folderIsOwn && !(deleting && holdsOtherFiles(dir, files)))
            paths << dir;
        else
            for (const QString &f : std::as_const(files))
                paths << (deleting && QFileInfo(f).isDir() ? discPaths(f) : QStringList{f});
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
    return {{"paths", paths}, {"files", files},   {"bytes", bytes},    {"versions", versions},
            {"away", away},   {"linked", linked}, {"choices", choices}};
}

void Library::forgetItems(const QList<int> &items)
{
    if (items.isEmpty())
        return;
    keepMarks(items);
    m_db.write("DELETE FROM items WHERE id IN (" + idList(items) + ")");
    dropOwnCopies(QStringLiteral("items"), items);
}

void Library::keepMarks(const QList<int> &going)
{
    const Movie *m = movieOf(going.first());
    if (!m)
        return;
    QStringList stay, leave;
    for (const int item : movieIds(going.first()))
        (going.contains(item) ? leave : stay) << QString::number(item);
    if (stay.isEmpty())
        return;
    const bool watched = m->watched, favorite = m->favorite;
    const QString rest = stay.join(',');
    if (favorite)
        m_db.write("UPDATE items SET favorite=1 WHERE id IN (" + rest + ")");
    if (!watched)
        return;
    // One of them takes over how it was watched, or the movie leaves the stats.
    const QString via = m_db.scalar("SELECT MAX(watched_via) FROM items WHERE watched_via IN ('play','mark') AND id IN ("
                                    + leave.join(',') + ")")
                            .toString();
    m_db.write("UPDATE items SET watched_via=CASE WHEN id=? AND ?<>'' AND watched_via NOT IN ('play','mark') THEN ? "
               "WHEN watched=1 THEN watched_via ELSE 'copy' END, watched=1 WHERE id IN ("
                   + rest + ")",
               {stay.first().toInt(), via, via});
}

void Library::removeTitle(const QString &type, int id)
{
    QStringList paths = removalInfo(type, id, false).value("paths").toStringList();
    // Copies on drives that are away must not come back.
    if (const Movie *movie = type == "movie" ? movieOf(id) : nullptr) {
        const QList<int> away = movie->away;
        for (const int item : away)
            paths << m_db.scalar("SELECT path FROM items WHERE id=?", {item}).toString();
    }
    QStringList excluded = m_settings->excludedPaths();
    for (const QString &p : std::as_const(paths))
        if (!excluded.contains(QDir::cleanPath(p)))
            excluded << QDir::cleanPath(p);
    m_settings->setExcludedPaths(excluded);
    forgetTitle(type, id, titleItems(type, id));
}

QList<int> Library::titleItems(const QString &type, int id)
{
    if (type == "version")
        return filmParts(id);
    if (type == "movie")
        return movieIds(id);
    QList<int> items;
    for (const QVariant &e : m_db.rows("SELECT id FROM items WHERE show_id=?", {showIdOf(type, id)}))
        items << e.toMap().value("id").toInt();
    return items;
}

void Library::forgetTitle(const QString &type, int id, const QList<int> &items)
{
    if (type == "movie" || type == "version") {
        forgetItems(items);
    } else {
        const int showId = showIdOf(type, id);
        m_db.write("DELETE FROM items WHERE show_id=?", {showId});
        m_db.write("DELETE FROM seasons WHERE show_id=?", {showId});
        m_db.write("DELETE FROM shows WHERE id=?", {showId});
        dropOwnCopies(QStringLiteral("items"), items);
        dropOwnCopies(QStringLiteral("shows"), {showId});
    }
    scheduleChanged();
}

void Library::deleteTitle(const QString &type, int id, const QStringList &confirmed)
{
    const QVariantMap info = removalInfo(type, id);
    const QStringList paths = info.value("paths").toStringList();
    // Something changed while the question was open: nobody said yes to that.
    if (confirmed != paths || info.value("linked").toBool()) {
        qWarning() << "Not deleted, as these are not the files that were confirmed:" << type << id;
        emit titleDeleted(type, id, false);
        return;
    }
    Deletion job{type, id, titleItems(type, id), {}};
    // Copies on drives that are away stay.
    if (const Movie *movie = type == "movie" ? movieOf(id) : nullptr)
        job.items.removeIf([movie](int item) { return movie->away.contains(item); });
    m_deletions.append(job);
    // It may have seen the files that go now.
    m_scanStale = m_scanning;
    auto *watcher = new QFutureWatcher<bool>(this);
    connect(watcher, &QFutureWatcherBase::progressValueChanged, this,
            [this, watcher, type, id](int done) { emit deleteProgress(type, id, done, watcher->progressMaximum()); });
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, type, id]() {
        finishDeletion(type, id, watcher->result());
        watcher->deleteLater();
    });
    watcher->setFuture(QtConcurrent::run(eraseFiles, paths, &m_stopping));
}

void Library::hideWhileDeleting(const QString &type, int id)
{
    for (Deletion &job : m_deletions) {
        if (job.type != type || job.id != id)
            continue;
        for (const QVariant &r : m_db.rows("SELECT id FROM items WHERE missing=0 AND id IN (" + idList(job.items) + ")"))
            job.hidden << r.toMap().value("id").toInt();
        m_db.write("UPDATE items SET missing=1 WHERE id IN (" + idList(job.hidden) + ")");
        scheduleChanged();
    }
}

void Library::finishDeletion(const QString &type, int id, bool ok)
{
    const auto it
        = std::find_if(m_deletions.cbegin(), m_deletions.cend(), [&](const Deletion &d) { return d.type == type && d.id == id; });
    if (it == m_deletions.cend())
        return;
    Deletion job = *it;
    m_deletions.erase(it);
    if (!job.hidden.isEmpty())
        m_db.write("UPDATE items SET missing=0 WHERE id IN (" + idList(job.hidden) + ")");
    if (ok) {
        forgetTitle(type, id, job.items);
    } else {
        // A file that can't be deleted keeps the title and its watch state.
        qWarning() << "Could not delete all files of" << type << id;
        if ((type == "movie" || type == "version") && movieOf(id)) {
            job.items.removeIf([this](int item) {
                return QFileInfo::exists(m_db.scalar("SELECT path FROM items WHERE id=?", {item}).toString());
            });
            forgetItems(job.items);
        }
        m_rescanPending = true;
        scheduleChanged();
    }
    if (m_rescanPending && !m_scanning) {
        m_rescanPending = false;
        rescan();
    }
    emit titleDeleted(type, id, ok);
}

void Library::restorePath(const QString &path)
{
    QStringList excluded = m_settings->excludedPaths();
    excluded.removeAll(path);
    m_settings->setExcludedPaths(excluded);
    rescan();
}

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

QVariantList Library::listImages(const QString &folder)
{
    QVariantList out;
    const auto files = QDir(folder).entryInfoList({"*.jpg", "*.jpeg", "*.png", "*.webp"}, QDir::Files | QDir::Readable,
                                                  QDir::Name | QDir::IgnoreCase);
    for (const QFileInfo &fi : files)
        if (!fi.fileName().startsWith('.'))
            out.append(QVariantMap{{"name", fi.fileName()}, {"path", fi.absoluteFilePath()}});
    return out;
}

QString Library::driveRoot(const QString &path)
{
    const QStringList parts = path.split(QLatin1Char('/'), Qt::SkipEmptyParts);
    if (parts.size() > 3 && parts.at(0) == QLatin1String("run") && parts.at(1) == QLatin1String("media"))
        return QLatin1Char('/') + parts.mid(0, 4).join(QLatin1Char('/'));
    if (parts.size() > 1 && (parts.at(0) == QLatin1String("media") || parts.at(0) == QLatin1String("mnt")))
        return QLatin1Char('/') + parts.mid(0, 2).join(QLatin1Char('/'));
    return {};
}

bool Library::driveAway(const QString &root)
{
    return !QFileInfo::exists(root) || QDir(root).isEmpty();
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
        if (driveAway(root))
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
    if (!root.isEmpty() && driveAway(root))
        return {{"state", "drive"}, {"drive", driveName(path)}, {"path", path}};
    return {{"state", "missing"}, {"path", path}};
}

QString Library::driveName(const QString &path)
{
    return driveRoot(path).section(QLatin1Char('/'), -1);
}

QVariantList Library::quickLocations()
{
    QVariantList out;
    auto add = [&out](const QString &name, const QString &path, const QString &icon) {
        if (QFileInfo(path).isDir())
            out.append(QVariantMap{{"name", name}, {"path", path}, {"icon", icon}});
    };
    // A Deck's library usually lives on one of these.
    static const QSet<QByteArray> networkTypes{"cifs", "smb3", "smbfs", "nfs", "nfs4", "fuse.sshfs"};
    for (const QStorageInfo &s : QStorageInfo::mountedVolumes()) {
        const QString root = s.rootPath();
        if (!root.startsWith("/run/media/") && !root.startsWith("/media/") && !root.startsWith("/mnt/"))
            continue;
        const bool network = networkTypes.contains(s.fileSystemType());
        // A share's own name is "//server/share".
        const QString name = s.displayName().isEmpty() || (network && s.displayName().startsWith(QLatin1Char('/')))
            ? QFileInfo(root).fileName()
            : s.displayName();
        add(name, root, network ? QStringLiteral("network") : QStringLiteral("drive"));
    }
    const QString home = QDir::homePath();
    add(tr("Home"), home, QStringLiteral("home"));
    add(tr("Videos"), QStandardPaths::writableLocation(QStandardPaths::MoviesLocation), QStringLiteral("folder"));
    add(tr("Downloads"), QStandardPaths::writableLocation(QStandardPaths::DownloadLocation), QStringLiteral("folder"));
    return out;
}
