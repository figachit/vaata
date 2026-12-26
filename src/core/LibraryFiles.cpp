// Files and drives: what removing a title deletes, restoring, folder browsing, unplugged drives.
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

namespace {
// Files next to a video that belong to it: subtitles, .nfo, artwork named after it.
QStringList sidecars(const QString &video)
{
    const QFileInfo fi(video);
    auto belongs
        = [](const QString &name, const QString &base) { return name.startsWith(base + '.') || name.startsWith(base + '-'); };
    const QString base = fi.completeBaseName();
    QFileInfoList files;
    QStringList longer; // other videos whose name starts with this one's: "Heat-4K.mkv" beside "Heat.mkv"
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

// Whether a file that is not a video may go with the videos named `bases`: named after one of them, or of a kind that only
// media managers, players and systems put there. Anything else may be the user's (a document, a photo).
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

// Whether a folder holds a file that is not these videos' own, hidden ones too. Other videos are the caller's to look for.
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

// What to delete for a disc: its folder, or when that holds anything else only the disc's own folders or files. (Of loose
// files one for each name: the others are its sidecars.)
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

// What goes with these copies: a copy in a folder of its own takes the folder, unless that holds another video than the ones
// that go. To delete, it must hold nothing else at all: a video in "Documents" does not take the documents along.
QStringList Library::moviePaths(const QList<Copy> &copies, bool deleting)
{
    QStringList all; // the files of every copy that goes
    QList<QStringList> perCopy;
    for (const Copy &c : copies) {
        QStringList files; // a film in parts: all of them
        for (const int part : c.ids)
            files << m_db.scalar("SELECT path FROM items WHERE id=?", {part}).toString();
        perCopy << files;
        all << files;
    }
    QStringList paths;
    for (const QStringList &files : std::as_const(perCopy)) {
        const QString &path = files.first();
        QString parent = QDir::cleanPath(QFileInfo(path).absolutePath());
        // Parts in CD1/, CD2/: the folder that holds them all.
        const QString last = QDir::cleanPath(QFileInfo(files.last()).absolutePath());
        if (last != parent && !isLibraryRoot(parent) && !isLibraryRoot(last))
            parent = QDir::cleanPath(DiscInfo::filmFolder(path));
        const bool isRoot = isLibraryRoot(parent)
            || !FilenameParser::kindOfFolder(QFileInfo(parent).fileName()).isEmpty(); // "Movies" stays, also when empty
        // A folder that isn't there (its drive is away) can't be looked into.
        bool others = !QFileInfo(parent).isDir();
        if (!isRoot && !others && !QFileInfo(path).isDir()) {
            QStringList names; // the film's own, to tell its trailer from another video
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
    // Links after what they lead to: deleting through a link first would leave it behind.
    std::stable_partition(paths.begin(), paths.end(), [](const QString &p) { return QFileInfo(p).canonicalFilePath() == p; });
    // A folder inside another one that goes.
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
        // The same file by another path (a link in a second library folder): it would go with this one.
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
            // (A film in parts is counted by its first.)
            away += r.value("part").toInt() < 2 && !root.isEmpty() && driveAway(root) ? 1 : 0;
        }
    } else {
        const int showId = showIdOf(type, id);
        const QString dir = QDir::cleanPath(m_db.scalar("SELECT dir FROM shows WHERE id=?", {showId}).toString());
        QSet<QString> own;
        for (const QVariant &v : m_db.rows("SELECT path FROM items WHERE show_id=?", {showId}))
            own.insert(QDir::cleanPath(v.toMap().value("path").toString()));
        // The whole show folder only when every video in it is this show's. Loose episodes in a shared folder must not take the other videos along.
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
    QStringList list;
    for (const int item : items)
        list << QString::number(item);
    m_db.write("DELETE FROM items WHERE id IN (" + list.join(',') + ")");
    dropOwnCopies(QStringLiteral("items"), items);
}

// Before copies of a movie go: what was marked on them holds for the ones that stay.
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
    // One of them takes over how it was watched ('play' or 'mark'), or the movie would leave the watch stats.
    const QString via = m_db.scalar("SELECT MAX(watched_via) FROM items WHERE watched_via IN ('play','mark') AND id IN ("
                                    + leave.join(',') + ")")
                            .toString();
    m_db.write("UPDATE items SET watched_via=CASE WHEN id=? AND ?<>'' AND watched_via NOT IN ('play','mark') THEN ? "
               "WHEN watched=1 THEN watched_via ELSE 'copy' END, watched=1 WHERE id IN ("
                   + rest + ")",
               {stay.first().toInt(), via, via});
}

bool Library::removeTitle(const QString &type, int id, bool deleteFiles, const QStringList &confirmed)
{
    const QVariantMap info = removalInfo(type, id, deleteFiles);
    QStringList paths = info.value("paths").toStringList();
    // A copy found, a drive back or a video put in the folder while the question was open: nobody said yes to that.
    if (deleteFiles && (confirmed != paths || info.value("linked").toBool())) {
        qWarning() << "Not deleted, as these are not the files that were confirmed:" << type << id;
        return false;
    }
    const bool film = type == "movie" || type == "version";
    // Files on drives that are away can't be deleted, so those copies stay. Taken out of the library, they must not come back.
    QList<int> items;
    if (film) {
        items = type == "movie" ? movieIds(id) : filmParts(id);
        if (const Movie *movie = type == "movie" ? movieOf(id) : nullptr) {
            const QList<int> away = movie->away;
            for (const int item : away)
                if (deleteFiles)
                    items.removeOne(item);
                else
                    paths << m_db.scalar("SELECT path FROM items WHERE id=?", {item}).toString();
        }
    }
    QStringList excluded = m_settings->excludedPaths();
    bool ok = true;
    for (const QString &p : paths) {
        if (deleteFiles) {
            if (QFileInfo(p).isDir()) {
                ok &= QDir(p).removeRecursively();
            } else if (!QFileInfo::exists(p)) {
                // Gone already. A link to what was just deleted goes too.
                ok &= !QFileInfo(p).isSymLink() || QFile::remove(p);
            } else {
                for (const QString &f : sidecars(p))
                    ok &= QFile::remove(f);
                ok &= QFile::remove(p);
            }
        } else if (!excluded.contains(QDir::cleanPath(p))) {
            // Future scans skip it.
            excluded << QDir::cleanPath(p);
        }
    }
    if (!deleteFiles)
        m_settings->setExcludedPaths(excluded);
    if (!ok) {
        // Read-only cards or permission errors keep the title and its watch state. A rescan drops what was deleted.
        qWarning() << "Could not delete all files of" << type << id << paths;
        // Of a movie's copies, the ones that did go are gone.
        if (film && movieOf(id)) {
            items.removeIf([this](int item) {
                return QFileInfo::exists(m_db.scalar("SELECT path FROM items WHERE id=?", {item}).toString());
            });
            forgetItems(items);
        }
        rescan();
        return false;
    }

    if (film) {
        forgetItems(items);
    } else {
        const int showId = showIdOf(type, id);
        const QVariantList episodes = m_db.rows("SELECT id FROM items WHERE show_id=?", {showId});
        m_db.write("DELETE FROM items WHERE show_id=?", {showId});
        m_db.write("DELETE FROM seasons WHERE show_id=?", {showId});
        m_db.write("DELETE FROM shows WHERE id=?", {showId});
        QList<int> gone;
        for (const QVariant &e : episodes)
            gone << e.toMap().value("id").toInt();
        dropOwnCopies(QStringLiteral("items"), gone);
        dropOwnCopies(QStringLiteral("shows"), {showId});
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

// --- Folder browsing ---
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

// The mount folder of a path's drive, e.g. "/run/media/deck/SanDisk". Empty on the internal disk.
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

// Drive name, e.g. "SanDisk". Empty on the internal disk.
QString Library::driveName(const QString &path)
{
    return driveRoot(path).section(QLatin1Char('/'), -1);
}

QVariantList Library::quickLocations()
{
    QVariantList out;
    // `icon` names an Icon: a drive, the home folder, or a plain folder.
    auto add = [&out](const QString &name, const QString &path, const QString &icon) {
        if (QFileInfo(path).isDir())
            out.append(QVariantMap{{"name", name}, {"path", path}, {"icon", icon}});
    };
    // SD cards, USB drives and network shares first: a Deck's library usually lives there.
    static const QSet<QByteArray> networkTypes{"cifs", "smb3", "smbfs", "nfs", "nfs4", "fuse.sshfs"};
    for (const QStorageInfo &s : QStorageInfo::mountedVolumes()) {
        const QString root = s.rootPath();
        if (!root.startsWith("/run/media/") && !root.startsWith("/media/") && !root.startsWith("/mnt/"))
            continue;
        const bool network = networkTypes.contains(s.fileSystemType());
        // A share's own name is "//server/share": its folder name reads better.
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
