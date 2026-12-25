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
        // A movie in its own folder is removed with the folder, unless that folder holds other videos.
        QString parent = QDir::cleanPath(QFileInfo(path).absolutePath());
        // Parts in CD1/, CD2/: the folder that holds them all.
        const QString last = QDir::cleanPath(QFileInfo(files.last()).absolutePath());
        if (last != parent && !isLibraryRoot(parent) && !isLibraryRoot(last))
            parent = QDir::cleanPath(DiscInfo::filmFolder(path));
        const bool isRoot = isLibraryRoot(parent)
            || !FilenameParser::kindOfFolder(QFileInfo(parent).fileName()).isEmpty(); // "Movies" stays, also when empty
        bool others = false;
        if (!isRoot && !QFileInfo(path).isDir()) {
            QStringList names; // the film's own, to tell its trailer from another video
            for (const QString &f : std::as_const(files))
                names << QFileInfo(f).fileName();
            QDirIterator it(parent, QDir::Files, QDirIterator::Subdirectories);
            while (it.hasNext() && !others) {
                const QString f = it.next();
                others = !files.contains(f) && FilenameParser::isVideoFile(f)
                    && !FilenameParser::isBonusClip(it.fileName(), names + QStringList{it.fileName()}, true);
            }
        }
        if (!isRoot && !others && !QFileInfo(path).isDir())
            paths << parent;
        else
            paths << files;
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
            // Future scans skip it.
            excluded << QDir::cleanPath(p);
        }
    }
    if (!deleteFiles)
        m_settings->setExcludedPaths(excluded);
    if (!ok) {
        // Read-only cards or permission errors keep the title and its watch state. A rescan drops what was deleted.
        qWarning() << "Could not delete all files of" << type << id << paths;
        rescan();
        return false;
    }

    if (type == "movie") {
        const QStringList parts = partList(id).split(u',');
        m_db.write("DELETE FROM items WHERE id IN (" + parts.join(u',') + ")");
        QList<int> gone;
        for (const QString &part : parts)
            gone << part.toInt();
        dropOwnCopies(QStringLiteral("items"), gone);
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
