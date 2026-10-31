#pragma once

#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QNetworkAccessManager>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QVariantList>

#include "Database.h"
#include "ImageCache.h"
#include "Scanner.h"
#include "TmdbClient.h"

class AppSettings;

// The media library: scanning, metadata, watch state. Exposed to QML as
// `library`. All read methods return plain maps/lists for QML models.
class Library : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(int revision READ revision NOTIFY revisionChanged)
    Q_PROPERTY(bool metadataOnline READ metadataOnline NOTIFY statusChanged)

public:
    Library(AppSettings *settings, const QString &dataDir, const QString &cacheDir, QObject *parent = nullptr);

    bool scanning() const { return m_scanning; }
    QString status() const { return m_status; }
    int revision() const { return m_revision; }
    bool metadataOnline() const { return m_tmdb.isConfigured(); }

    // --- Browsing ---------------------------------------------------------
    Q_INVOKABLE QVariantList homeRows();
    Q_INVOKABLE QVariantList browse(const QString &what, const QString &sort, bool hideWatched);
    Q_INVOKABLE QVariantList search(const QString &text);
    Q_INVOKABLE QVariantMap details(const QString &type, int id);
    Q_INVOKABLE bool isEmpty();

    // --- Playback ---------------------------------------------------------
    Q_INVOKABLE QVariantMap playInfo(int itemId);
    Q_INVOKABLE int nextEpisode(int itemId);
    // Returns true when this call marked the item as watched.
    Q_INVOKABLE bool saveProgress(int itemId, double position, double duration);
    Q_INVOKABLE void saveTrackPrefs(int itemId, const QString &sid, const QString &aid, double subDelay, const QString &subFile);

    // --- State ------------------------------------------------------------
    Q_INVOKABLE void setWatched(const QString &type, int id, bool watched);
    Q_INVOKABLE void setSeasonWatched(int showId, int season, bool watched);
    Q_INVOKABLE void toggleFavorite(const QString &type, int id);

    // --- Metadata ---------------------------------------------------------
    Q_INVOKABLE void identifySearch(const QString &type, const QString &query, int year);
    Q_INVOKABLE void applyMatch(const QString &type, int id, int tmdbId);
    Q_INVOKABLE void setManualTitle(const QString &type, int id, const QString &title, int year);
    Q_INVOKABLE void refreshMetadata(const QString &type, int id);

    // --- Library management -------------------------------------------------
    Q_INVOKABLE void rescan();
    Q_INVOKABLE QVariantList listDirs(const QString &path);
    Q_INVOKABLE QVariantList quickLocations();

signals:
    void scanningChanged();
    void statusChanged();
    void revisionChanged();
    void identifyResults(const QVariantList &results);

private:
    void applyScan(const QList<ScanEntry> &entries);
    void setStatus(const QString &s);
    void scheduleChanged();
    void updateWatcher();

    void startMetadata();
    void processMovie(int id);
    void processShow(int id);
    void fetchMovieDetails(int id, int tmdbId);
    void fetchShowDetails(int showId, int tmdbId);
    void fetchSeasons(int showId, int tmdbId);
    void localEpisodeMetadata(int showId);
    void setImage(const QString &table, int id, const QString &column, const QString &url);
    void metaTaskDone();

    QVariantMap movieCard(const QVariantMap &r);
    QVariantMap showCard(const QVariantMap &r);
    QVariantMap episodeCard(const QVariantMap &r, const QVariantMap &show);
    QVariantMap showRow(int id);
    QVariantList nextUp(const QSet<int> &excludeShows);

    AppSettings *m_settings;
    Database m_db;
    QNetworkAccessManager m_nam;
    TmdbClient m_tmdb;
    ImageCache m_images;
    QFutureWatcher<QList<ScanEntry>> m_scanWatcher;
    QFileSystemWatcher m_fsWatcher;
    QTimer m_rescanTimer;
    QTimer m_changeTimer;
    bool m_scanning = false;
    bool m_rescanPending = false;
    QString m_status;
    int m_revision = 0;
    int m_metaPending = 0;
};
