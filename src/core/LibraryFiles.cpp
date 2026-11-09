// Files and drives: what removing a title deletes, removing and restoring, folder browsing and unplugged drives.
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
        const bool isRoot = isLibraryRoot(parent);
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
        const int showId = showIdOf(type, id);
        const QString dir = QDir::cleanPath(m_db.scalar("SELECT dir FROM shows WHERE id=?", {showId}).toString());
        QSet<QString> own;
        for (const QVariant &v : m_db.rows("SELECT path FROM items WHERE show_id=?", {showId}))
            own.insert(QDir::cleanPath(v.toMap().value("path").toString()));
        // The whole show folder only when every video in it is this show's:
        // loose episodes in a shared folder ("Downloads/Show.S01E01.mkv")
        // must not take the folder's other videos with them.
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
        m_db.write("DELETE FROM items WHERE id IN (" + partList(id) + ")");
    } else {
        const int showId = showIdOf(type, id);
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
    return driveRoot(path).section(QLatin1Char('/'), -1);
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
