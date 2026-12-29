#pragma once

#include "CardList.h"
#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QSet>
#include <QThreadPool>
#include <QTimer>
#include <QVariantList>
#include <atomic>
#include <functional>
#include <memory>

#include "Database.h"
#include "ImageCache.h"
#include "IntroFinder.h"
#include "Scanner.h"
#include "TmdbClient.h"

class AppSettings;
struct LocalMeta;
struct ScanState;
struct FeaturedRow;

class Library : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(int revision READ revision NOTIFY revisionChanged)
    Q_PROPERTY(bool metadataOnline READ metadataOnline NOTIFY statusChanged)
    Q_PROPERTY(QString tmdbKeyStatus READ tmdbKeyStatus NOTIFY tmdbKeyStatusChanged)
    Q_PROPERTY(int unmatchedCount READ unmatchedCount NOTIFY revisionChanged)
    Q_PROPERTY(int hiddenCount READ hiddenCount NOTIFY revisionChanged)
    Q_PROPERTY(qint64 cacheBytes READ cacheBytes NOTIFY cacheBytesChanged)
    Q_PROPERTY(bool playing READ playing WRITE setPlaying NOTIFY playingChanged)

public:
    Library(AppSettings *settings, const QString &dataDir, const QString &cacheDir, QObject *parent = nullptr);
    ~Library() override;

    bool scanning() const { return m_scanning; }
    QString status() const { return m_status; }
    int revision() const { return m_revision; }
    bool metadataOnline() const { return m_tmdb.isConfigured(); }
    QString tmdbKeyStatus() const { return m_tmdbKeyStatus; }
    bool playing() const { return m_playing; }
    void setPlaying(bool p);
    int unmatchedCount();
    int hiddenCount();

    Q_INVOKABLE QVariantList featured(int max, const QString &section = QStringLiteral("all"));
    Q_INVOKABLE QStringList screenSaverBackdrops(int max);
    Q_INVOKABLE QVariantList browse(const QString &what, const QString &sort);
    Q_INVOKABLE QVariantList search(const QString &text, const QString &what = QStringLiteral("all"));
    // No parent: QML owns it and frees it.
    Q_INVOKABLE CardList *searchList(const QString &text, const QString &what) { return new CardList(search(text, what)); }
    Q_INVOKABLE QVariantList hiddenTitles();
    Q_INVOKABLE QVariantList browseGrid(const QString &what, const QVariantMap &options);
    Q_INVOKABLE CardList *gridList(const QString &what, const QVariantMap &options);
    Q_INVOKABLE QVariantMap gridCounts(const QVariantMap &optionsByCategory);
    // {id: how many titles} for tabs as in AppSettings.
    Q_INVOKABLE QVariantMap tabCounts(const QString &section, const QVariantList &tabs);
    // Tabs worth adding to these, each {opts, count}.
    Q_INVOKABLE QVariantList tabIdeas(const QString &section, const QVariantList &tabs);
    Q_INVOKABLE QVariantMap gridFacets(const QString &what);
    Q_INVOKABLE QVariantMap details(const QString &type, int id);

    Q_INVOKABLE QVariantMap playInfo(int itemId);
    Q_INVOKABLE void setFill(int itemId, bool fill);
    Q_INVOKABLE int nextEpisode(int itemId);
    Q_INVOKABLE int prevEpisode(int itemId);
    Q_INVOKABLE bool saveProgress(int itemId, double position, double duration);
    Q_INVOKABLE void requestJoined(int itemId);
    Q_INVOKABLE static QString sameTrack(const QVariantList &files, const QString &type, int from, int to, const QString &id);
    // Seconds played, not the position.
    Q_INVOKABLE void recordSession(int itemId, double seconds, bool completed);
    // "Played": to the end in the app. "Marked": by hand.
    Q_INVOKABLE QVariantMap stats(qint64 since = 0);
    Q_INVOKABLE void saveTrackPrefs(int itemId, const QString &sid, const QString &aid, double subDelay, const QString &subFile);

    Q_INVOKABLE void setWatched(const QString &type, int id, bool watched);
    Q_INVOKABLE void setSeasonWatched(int showId, int season, bool watched);
    Q_INVOKABLE void toggleFavorite(const QString &type, int id);
    Q_INVOKABLE void toggleEpisodeFavorite(int itemId);
    Q_INVOKABLE void setHidden(const QString &type, int id, bool hidden);
    Q_INVOKABLE void removeFromFeatured(const QString &type, int id);
    Q_INVOKABLE void markSeen(const QString &type, int id);
    Q_INVOKABLE QVariantMap fileState(int itemId);
    Q_INVOKABLE QStringList absentDrives();
    static QString driveRoot(const QString &path);
    // A share that isn't mounted leaves an empty folder behind.
    static bool driveAway(const QString &root);
    Q_INVOKABLE QVariantMap removalInfo(const QString &type, int id, bool deleting = true);
    Q_INVOKABLE void requestCrop(int itemId);
    Q_INVOKABLE void requestSegments(int itemId);
    Q_INVOKABLE void requestFileInfo(int itemId);
    Q_INVOKABLE void removeTitle(const QString &type, int id);
    // confirmed: the paths the user said yes to. If they changed since, nothing is deleted. Ends with titleDeleted.
    Q_INVOKABLE void deleteTitle(const QString &type, int id, const QStringList &confirmed);
    Q_INVOKABLE void hideWhileDeleting(const QString &type, int id);
    Q_INVOKABLE void restorePath(const QString &path);
    Q_INVOKABLE void setCategory(const QString &type, int id, const QString &category);
    Q_INVOKABLE QVariantList convertToMovies(int showId, int tmdbId = 0);
    Q_INVOKABLE int convertToShow(int movieId, int tmdbId = 0);

    Q_INVOKABLE QStringList sourceNames(const QString &type, int id);
    Q_INVOKABLE QString chapterThumb(const QString &videoPath, double seconds);
    Q_INVOKABLE void requestFrame(int itemId);
    Q_INVOKABLE void identifySearch(const QString &type, const QString &query, int year);
    Q_INVOKABLE void cancelIdentifySearch();
    Q_INVOKABLE void loadIdentifyDirector(int tmdbId);
    Q_INVOKABLE void applyMatch(const QString &type, int id, int tmdbId);
    Q_INVOKABLE void unmatchMovie(int id);
    Q_INVOKABLE void setManualTitle(const QString &type, int id, const QString &title, int year);
    Q_INVOKABLE void refreshMetadata(const QString &type, int id);
    Q_INVOKABLE void verifyTmdbKey(bool retryUnmatched = false);

    Q_INVOKABLE void artworkOptions(const QString &type, int id);
    Q_INVOKABLE void cancelArtworkOptions();
    Q_INVOKABLE void setCoverWidth(int pixels);
    static QString posterSizeFor(int pixels);
    Q_INVOKABLE QString previewFor(const QString &thumbUrl) const;
    static QString artUrl(const QString &table, const QString &id, const QString &column, const QString &tmdbPath,
                          const QString &size);
    static QString artUrl(const QString &table, int id, const QString &column, const QString &tmdbPath, const QString &size)
    {
        return artUrl(table, QString::number(id), column, tmdbPath, size);
    }
    void fetchArt(const QString &spec, bool urgent, const std::function<void(const QString &)> &done);
    Q_INVOKABLE void prefetchArt(const QStringList &urls, bool urgent = false);
    Q_INVOKABLE void importArtwork(const QString &type, int id, const QString &kind, const QString &file);
    Q_INVOKABLE void useArtworkFile(const QString &type, int id, const QString &kind, const QString &file);
    Q_INVOKABLE void setArtwork(const QString &type, int id, const QString &kind, const QString &path);
    Q_INVOKABLE void resetArtwork(const QString &type, int id);
    Q_INVOKABLE bool hasCustomArtwork(const QString &type, int id);
    Q_INVOKABLE void identifyUnmatched();
    Q_INVOKABLE void reidentifyAll();
    Q_INVOKABLE void updateDetails();

    qint64 cacheBytes() const { return m_cacheBytes; }
    Q_INVOKABLE void measureCache();
    Q_INVOKABLE void clearCache();
    void repairImages();
    void cleanCache();
    Q_INVOKABLE void refreshIfOld(const QString &type, int id) { refreshDetails(type, id, false); }
    Q_INVOKABLE void refreshTitle(const QString &type, int id) { refreshDetails(type, id, true); }

    Q_INVOKABLE void rescan();
    Q_INVOKABLE QVariantList listDirs(const QString &path);
    Q_INVOKABLE QVariantList listImages(const QString &folder);
    Q_INVOKABLE QVariantList quickLocations();

signals:
    void scanningChanged();
    void statusChanged();
    void revisionChanged();
    void cacheBytesChanged();
    void tmdbKeyStatusChanged();
    void playingChanged();
    void frameTaken(int itemId, const QString &url);
    void deleteProgress(const QString &type, int id, int done, int total);
    void titleDeleted(const QString &type, int id, bool ok);
    void chapterThumbReady(const QString &videoPath, double seconds, const QString &url);
    void artworkOptionsReady(const QVariantMap &options);
    void artworkImported(const QString &kind, const QString &error);
    void artworkReset();
    void artworkPreviewReady(const QString &thumbUrl, const QString &source);
    // failed: no answer from TMDB, so the empty list is not "no matches".
    void identifyResults(const QVariantList &results, bool failed);
    void identifyDirector(int tmdbId, const QString &director);
    void identifyGenres(const QVariantMap &genres);
    void titlesReturned(int titles, const QString &drive);
    void titlesGone(int titles, const QString &drive);
    void libraryError(const QString &message);
    void fileInfoReady(int itemId, const QVariantMap &info);
    void cropFound(int itemId, const QString &crop);
    void segmentsFound(int itemId, const QVariantMap &found);
    void joinedReady(int itemId, const QVariantMap &film);

private:
    // local: null looks them up now.
    void artworkOptionsFromTmdb(const QString &table, int row, bool still, int generation, const QVariantMap &local);
    void applyScan(const QList<ScanEntry> &entries);
    void loadScanState(ScanState &st, const QList<ScanEntry> &entries);
    void keepUserKind(ScanEntry &e, const ScanState &st);
    void applyScanEntry(ScanState &st, const ScanEntry &found);
    void markMissing(ScanState &st);
    void keepMovedShows(const ScanState &st);
    void finishScan(const ScanState &st);
    void setStatus(const QString &s);
    QString metadataStatus();
    static QString driveName(const QString &path);
    void scheduleChanged();
    void refreshDetails(const QString &type, int id, bool always);
    void scheduleBackgroundChanged();
    static constexpr int kChangeDelayMs = 400;
    static constexpr int kMaxWatchedFolders = 2000;
    static constexpr int kBackgroundChangeDelayMs = 3000;
    void updateWatcher();

    void startMetadata();
    void nextFrame();
    void processMovie(int id, const LocalMeta *local = nullptr);
    void processShow(int id, const LocalMeta *local = nullptr, const QHash<int, LocalMeta> *episodes = nullptr);
    bool applyLocal(const QString &table, int id, bool locked, const LocalMeta &files, int &tmdbId);
    void fetchMovie(int id, int tmdbId, bool refresh = false);
    void applyMovie(int id, int tmdbId, bool ok, const QJsonObject &details, bool refresh);
    struct FilmSearch {
        int id = 0;
        bool locked = false;
        QString file;
        QList<QPair<QString, int>> queries;
        int year = 0;
        QSet<int> rejected;
        double minutes = 0;
    };
    void searchFilm(const FilmSearch &search);
    void filmFound(const FilmSearch &search, int tmdbId, const QJsonObject &details);
    // False once the user named or matched it: a late answer changes nothing.
    bool stillSearching(const FilmSearch &search);
    void nextLength();
    void nextQuality(int firstId = 0);
    QList<QPair<QString, int>> matchQueries(const QString &title, int year, const QStringList &rawNames) const;
    void searchChain(bool tv, QList<QPair<QString, int>> queries, int knownYear, const std::function<void(int)> &done,
                     const QSet<int> &skip = {});
    void runIdentifySearch(const QString &kind, QList<QPair<QString, int>> queries, int generation);
    void fetchShow(int showId, int tmdbId, bool refresh = false);
    void fetchSeasons(int showId, int tmdbId, bool refresh = false);
    void applySeason(int showId, int season, const QJsonObject &json, bool refresh);
    bool wantsTmdbImage(const QString &file, const QString &storedPath, const QString &tmdbPath) const;
    void setTmdbImage(const QString &table, int id, const QString &column, const QString &tmdbPath);
    void localEpisodeMetadata(int showId, const QHash<int, LocalMeta> *episodes);
    void setImage(const QString &table, int id, const QString &column, const QString &url);
    QString backdropSize() const;
    QString posterSize() const;
    void applyExtras(const QString &table, int id, const QJsonObject &json, bool refresh = false);
    void setSeasonPoster(int showId, int season, const QString &tmdbPath);
    bool isCached(const QString &file) const;
    QString artOf(const QString &table, const QVariantMap &r, const QString &column) const;
    // Cached: a card rebuild must not stat every picture.
    QString localUrl(const QString &path) const;
    static bool isOngoing(const QJsonObject &tv);
    void fetchExtras();
    void resizeBackdrops();
    void hashNext();
    void checkOldMatches(int afterId = 0);
    void metaTaskDone();
    void scheduleMetaStatus();
    bool commitOrReport();

    static bool isNewSince(qint64 since);
    QVariantMap movieCard(const QVariantMap &r, bool brief = false);
    QVariantMap showCard(const QVariantMap &r, bool brief = false, const QVariantMap *counts = nullptr,
                         const QVariantMap *first = nullptr);
    QVariantMap episodeCard(const QVariantMap &r, const QVariantMap &show);
    QVariantMap showRow(int id);
    int showIdOf(const QString &type, int id);
    bool isLibraryRoot(const QString &dir) const;
    QPair<QString, int> artTarget(const QString &type, int id);
    void dropOwnCopies(const QString &table, const QList<int> &rows, const QString &kind = {});
    QList<QPair<qint64, QVariantMap>> nextUp(const QSet<int> &excludeShows);
    QVariantMap nextEpisodeRow(int showId);
    QVariantMap cachedCard(const QString &type, int id);
    QVariantList collect(const QString &what, bool hiddenOnly = false);
    const QVariantList &allCards(bool hiddenOnly);
    QStringList otherRoots() const;
    mutable QStringList m_otherRoots;
    mutable bool m_otherRootsRead = false;
    bool inMoviesFolder(const QString &path) const;
    bool inOtherRoot(const QString &path, const QStringList &roots) const;

    AppSettings *m_settings;
    Database m_db;
    QNetworkAccessManager m_nam;
    TmdbClient m_tmdb;
    int m_identifyGeneration = 0;
    QHash<QString, QHash<int, QString>> m_genreNames;
    QString m_identifyKind;
    QSet<int> m_directorAsked;
    void loadGenreNames(const QString &kind, const std::function<void()> &then);
    int m_artworkGeneration = 0;
    ImageCache m_images;
    ImageCache m_previews;
    struct ScanResult {
        QList<ScanEntry> entries;
        QStringList folders;
    };
    QFutureWatcher<ScanResult> m_scanWatcher;
    QStringList m_scannedFolders;
    QFileSystemWatcher m_fsWatcher;
    QTimer m_rescanTimer;
    QTimer m_changeTimer;
    QPointer<CardList> m_gridList;
    QTimer m_metaStatusTimer;
    bool m_scanning = false;
    bool m_rescanPending = false;
    bool m_scanStale = false;
    QString m_status;
    int m_revision = 0;
    struct CardCache {
        QVariantList cards;
        QHash<QString, int> index;
        quint64 writes = ~quint64(0);
        QStringList otherRoots;
    };
    CardCache m_cards[2];
    void forgetCards()
    {
        for (CardCache &c : m_cards)
            c.writes = ~quint64(0);
        scheduleChanged();
    }
    // Each card rebuild asks again for every unidentified file.
    QHash<QString, bool> m_homeVideo;
    const QHash<int, QList<int>> &partGroups();
    QList<QVariantMap> moviesIn(const QString &dir);
    static QList<QPair<int, int>> episodeNumbers(const QList<QVariantMap> &files);
    void takeRows(const QString &sql, int max, const std::function<bool(const QVariantMap &)> &add,
                  const std::function<bool(int)> &wanted = {});
    QVariantMap filmTile(FeaturedRow &row, int itemId);
    void addResumeTiles(FeaturedRow &row, int max);
    void addRecentTiles(FeaturedRow &row, int max);
    QVariantMap filmDetails(int id);
    QVariantList partTiles(const QList<QVariantMap> &rows, const QVariantMap &film);
    static QVariantMap partToPlay(const QList<QVariantMap> &rows);
    QList<QVariantMap> joinedRows(int itemId);
    bool playsJoined(const QList<QVariantMap> &rows) const;
    static double joinedPosition(const QList<QVariantMap> &rows);
    bool saveJoinedProgress(const QList<QVariantMap> &rows, double position, double duration);
    QVariantMap showDetails(const QString &type, int id);
    QVariantList seasonTabs(int showId, const QVariantMap &show);
    QVariantMap episodeToPlay(int episodeId, int showId);
    QList<int> filmParts(int id);
    QString partList(int id);
    void setTitleColumn(const QString &type, int id, const QString &column, const QVariant &value);
    QVariantMap filmCard(int id, bool brief = false);
    QVariantMap filmCardFromRows(const QList<QVariantMap> &rows, bool brief);
    struct PartCache {
        QHash<int, QList<int>> groups;
        quint64 writes = ~quint64(0);
    } m_parts;
    struct Copy {
        QList<int> ids;
        QList<QVariantMap> rows;
    };
    struct Movie {
        QList<Copy> shown, hidden;
        QList<int> away;
        bool watched = false, favorite = false;
    };
    const Movie *movieOf(int id);
    QList<Copy> movieCopies(int id);
    QList<int> movieIds(int id);
    int leadOf(int id);
    QList<int> copyPlayedLast(int id);
    QList<int> copyToPlay(int id);
    QList<Copy> bestFirst(QList<Copy> copies);
    QString titleIds(const QString &type, int id);
    void addMovieState(QVariantMap &card, int id);
    static QVariantMap versionName(const QList<QVariantMap> &rows);
    QVariantList versionTiles(const QList<Copy> &copies, const QVariantMap &film);
    void shareWatched(int id);
    void joinMovie(int id, bool first);
    void leaveMovie(int id);
    QString artRows(const QString &type, int row);
    QStringList moviePaths(const QList<Copy> &copies, bool deleting);
    void keepMarks(const QList<int> &going);
    void forgetItems(const QList<int> &items);
    QList<int> titleItems(const QString &type, int id);
    void forgetTitle(const QString &type, int id, const QList<int> &items);
    void finishDeletion(const QString &type, int id, bool ok);
    struct Deletion {
        QString type;
        int id;
        QList<int> items;
        QList<int> hidden;
    };
    QList<Deletion> m_deletions;
    int moviesWithout(const QList<int> &items);
    struct FilmProgress {
        bool watched = false, resumable = false;
        double progress = 0;
    };
    static FilmProgress filmProgress(const QList<QVariantMap> &rows);
    struct MovieCache {
        QList<Movie> list;
        QHash<int, qsizetype> index;
        quint64 writes = ~quint64(0);
    } m_movies;
    int m_metaPending = 0;
    QString m_tmdbKeyStatus = "none";
    int m_verifySerial = 0;
    QString m_framesDir;
    QString m_imagesDir;
    QVariantList m_joined;
    QString m_artworkDir; // the user's own choice, not a cache
    QString m_previewsDir;
    QThreadPool m_framePool;
    struct SegmentJob {
        int itemId = 0;
        QString path;
        QStringList neighbours;
        QHash<QString, int> ids;
        int episodes = 0;
        int parts = 0;
        bool checkChapters = true;
        QVariantMap mine;
        std::shared_ptr<std::atomic_bool> cancel;
    };
    void findSegments(SegmentJob job);
    void forgetSegmentJob(const SegmentJob &job);
    void keepSegments(const SegmentJob &job, int part, const QHash<QString, IntroFinder::Found> &found, bool allThere);
    QThreadPool m_introPool;
    QHash<int, std::shared_ptr<std::atomic_bool>> m_segmentJobs;
    std::atomic_bool m_stopping{false};
    QFutureWatcher<bool> m_frameWatcher;
    int m_frameId = 0;
    QList<int> m_frameWanted;
    QString m_frameFile;
    mutable QHash<QString, QString> m_localUrls;
    bool m_playing = false;
    QThreadPool m_chapterPool;
    QSet<QString> m_chapterPending;
    QSet<QString> m_extrasPending;
    bool m_hashing = false;
    bool m_checkingLengths = false;
    struct LengthCheckJob {
        FilmSearch search;
        int tmdbId;
        QJsonObject details;
    };
    QList<LengthCheckJob> m_lengthJobs;
    bool m_readingLength = false;
    bool m_readingQuality = false;
    int m_qualityFirst = 0;
    QSet<int> m_qualityTried; // tried again after a scan: the drive just went, or the disk was full
    bool m_metaAgain = false;
    bool m_localLookup = false;
    bool m_detailsRunning = false;
    bool m_detailsAgain = false;
    qint64 m_cacheBytes = -1;
    bool m_measuring = false;
};
