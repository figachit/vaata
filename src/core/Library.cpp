// The library's core: set-up, change notices, and the lookups every part uses.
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

void Library::updateWatcher()
{
    if (!m_fsWatcher.directories().isEmpty())
        m_fsWatcher.removePaths(m_fsWatcher.directories());
    QStringList dirs;
    // A folder on a removable drive that is unplugged: watch where the drive mounts, so
    // plugging it back in is noticed (the watches inside it went with it).
    static const QStringList mountBases{QStringLiteral("/run/media"), QStringLiteral("/media"), QStringLiteral("/mnt")};
    for (const LibraryRoot &r : m_settings->libraryRoots()) {
        if (!QFileInfo(r.path).isDir()) {
            if (const QString up = LibraryInternal::mountParent(r.path, mountBases); !up.isEmpty())
                dirs << up;
            continue;
        }
        dirs << r.path;
        const auto subs = QDir(r.path).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
        for (const QString &s : subs)
            dirs << QDir(r.path).filePath(s);
    }
    if (!dirs.isEmpty())
        m_fsWatcher.addPaths(dirs.mid(0, 2000));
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

bool Library::commitOrReport()
{
    if (m_db.commit())
        return true;
    emit libraryError(tr("Kinazala couldn't save your library. Is the disk full? Free some space and rescan."));
    return false;
}

// ---------------------------------------------------------------------------
// Cards & browsing
// ---------------------------------------------------------------------------

// One of the library folders themselves (not a folder inside one).
bool Library::isLibraryRoot(const QString &dir) const
{
    const QString clean = QDir::cleanPath(dir);
    for (const QVariant &v : m_settings->roots())
        if (QDir::cleanPath(v.toMap().value("path").toString()) == clean)
            return true;
    return false;
}

// The show a title belongs to: the show itself, or an episode's show.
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
