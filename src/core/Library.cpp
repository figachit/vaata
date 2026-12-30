#include "Library.h"
#include "LibraryInternal.h"
#include "core/AppInfo.h"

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
#include <utility>

using namespace LibraryInternal;

Library::Library(AppSettings *settings, const QString &dataDir, const QString &cacheDir, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
    , m_tmdb(&m_nam)
    , m_images(&m_nam, cacheDir + "/images")
    , m_previews(&m_nam, cacheDir + "/previews")
    , m_imagesDir(cacheDir + "/images")
    , m_previewsDir(cacheDir + "/previews")
{
    QDir().mkpath(dataDir);
    if (!m_db.open(dataDir + "/library.sqlite"))
        m_status = tr("Couldn't open your library. Check that its folder is available, then restart.");

    m_artworkDir = dataDir + "/artwork";
    m_framesDir = cacheDir + "/frames";
    QDir().mkpath(m_framesDir);
    m_framePool.setMaxThreadCount(1);
    m_introPool.setMaxThreadCount(1);
    m_chapterPool.setMaxThreadCount(1);
    connect(&m_frameWatcher, &QFutureWatcher<bool>::finished, this, [this]() {
        const bool ok = m_frameWatcher.result();
        m_localUrls.clear();
        // Not quiet: cards show the frame.
        const QString frame = ok ? m_frameFile : QStringLiteral("-");
        const int taken = m_frameId;
        m_db.write("UPDATE items SET frame=? WHERE id=?", {frame, taken});
        m_frameId = 0;
        emit frameTaken(taken, frameUrl({{"frame", frame}}));
        // One refresh for all the stills: each rebuilds every card.
        nextFrame();
        if (m_frameId == 0)
            scheduleChanged();
    });

    m_metaStatusTimer.setSingleShot(true);
    m_metaStatusTimer.setInterval(500);
    connect(&m_metaStatusTimer, &QTimer::timeout, this, [this]() {
        if (m_metaPending > 0)
            setStatus(metadataStatus());
    });

    m_changeTimer.setSingleShot(true);
    connect(&m_changeTimer, &QTimer::timeout, this, [this]() {
        ++m_revision;
        emit revisionChanged();
    });

    m_rescanTimer.setSingleShot(true);
    m_rescanTimer.setInterval(5000);
    connect(&m_rescanTimer, &QTimer::timeout, this, &Library::rescan);
    connect(&m_fsWatcher, &QFileSystemWatcher::directoryChanged, this, [this]() { m_rescanTimer.start(); });

    connect(&m_scanWatcher, &QFutureWatcher<ScanResult>::finished, this, [this]() {
        if (m_scanStale) {
            m_scanStale = false;
            m_rescanPending = true;
        } else {
            const ScanResult result = m_scanWatcher.result();
            m_scannedFolders = result.folders;
            applyScan(result.entries);
            cleanCache();
        }
        m_scanning = false;
        emit scanningChanged();
        if (m_rescanPending) {
            m_rescanPending = false;
            rescan();
        }
    });

    connect(m_settings, &AppSettings::rootsChanged, this, [this]() { m_otherRootsRead = false; });
    connect(m_settings, &AppSettings::rootsChanged, this, &Library::rescan);
    connect(m_settings, &AppSettings::joinPartsChanged, this, [this]() {
        forgetCards();
        scheduleChanged();
    });
    connect(m_settings, &AppSettings::groupVersionsChanged, this, [this]() {
        forgetCards();
        nextQuality();
    });
    connect(m_settings, &AppSettings::tmdbKeyChanged, this, [this]() {
        m_tmdb.setApiKey(m_settings->effectiveTmdbKey());
        verifyTmdbKey(true);
        emit statusChanged();
    });
    verifyTmdbKey();
    connect(m_settings, &AppSettings::metadataLanguageChanged, this, [this]() {
        m_tmdb.setLanguage(m_settings->metadataLanguage());
        m_genreNames.clear();
    });

    m_tmdb.setApiKey(m_settings->effectiveTmdbKey());
    m_tmdb.setLanguage(m_settings->metadataLanguage());

    QTimer::singleShot(5000, this, [this]() {
        repairImages();
        cleanCache();
    });
}

Library::~Library()
{
    m_stopping = true;
    for (const auto &cancel : std::as_const(m_segmentJobs))
        *cancel = true;
    // Before the watchers go: a running scan would hand its result to a deleted one.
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
    if (!m_changeTimer.isActive() || m_changeTimer.remainingTime() > kChangeDelayMs)
        m_changeTimer.start(kChangeDelayMs);
}

// Each refresh rebuilds every card, so batch them.
void Library::scheduleBackgroundChanged()
{
    if (!m_changeTimer.isActive())
        m_changeTimer.start(kBackgroundChangeDelayMs);
}

void Library::updateWatcher()
{
    if (!m_fsWatcher.directories().isEmpty())
        m_fsWatcher.removePaths(m_fsWatcher.directories());
    QStringList dirs;
    static const QStringList mountBases{QStringLiteral("/run/media"), QStringLiteral("/media"), QStringLiteral("/mnt")};
    for (const LibraryRoot &r : m_settings->libraryRoots()) {
        if (!QFileInfo(r.path).isDir()) {
            if (const QString up = LibraryInternal::mountParent(r.path, mountBases); !up.isEmpty())
                dirs << up;
        }
    }
    // Nearest the top first: there may be too many to watch.
    QStringList scanned = m_scannedFolders;
    std::stable_sort(scanned.begin(), scanned.end(),
                     [](const QString &a, const QString &b) { return a.count(u'/') < b.count(u'/'); });
    dirs += scanned;
    if (!dirs.isEmpty())
        m_fsWatcher.addPaths(dirs.mid(0, kMaxWatchedFolders));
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
        nextLength();
        nextQuality();
        checkOldMatches();
    }
}

bool Library::commitOrReport()
{
    if (m_db.commit())
        return true;
    emit libraryError(tr("Couldn't save your library. The drive may be full. Free some space and try again."));
    return false;
}

bool Library::isLibraryRoot(const QString &dir) const
{
    const QString clean = QDir::cleanPath(dir);
    for (const QVariant &v : m_settings->roots())
        if (QDir::cleanPath(v.toMap().value("path").toString()) == clean)
            return true;
    return false;
}

int Library::showIdOf(const QString &type, int id)
{
    return type == QLatin1String("show") ? id : m_db.scalar("SELECT show_id FROM items WHERE id=?", {id}).toInt();
}

QVariantMap Library::showRow(int id)
{
    return m_db.row("SELECT * FROM shows WHERE id=?", {id});
}

QStringList Library::otherRoots() const
{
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

bool Library::inMoviesFolder(const QString &path) const
{
    for (QString d = QFileInfo(path).absolutePath();; d = QFileInfo(d).absolutePath()) {
        const QString kind = FilenameParser::kindOfFolder(QFileInfo(d).fileName());
        if (!kind.isEmpty() || isLibraryRoot(d) || d == QFileInfo(d).absolutePath())
            return kind == QLatin1String("movies");
    }
}

bool Library::inOtherRoot(const QString &path, const QStringList &roots) const
{
    for (const QString &r : roots)
        if (path.startsWith(r))
            return true;
    return false;
}
