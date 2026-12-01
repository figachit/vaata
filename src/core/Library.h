#pragma once

#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QNetworkAccessManager>
#include <QObject>
#include <QSet>
#include <QThreadPool>
#include <QTimer>
#include <QVariantList>

#include "Database.h"
#include "ImageCache.h"
#include "Scanner.h"
#include "TmdbClient.h"

class AppSettings;
struct LocalMeta;
struct ScanState;
struct FeaturedRow;

// Scanning, metadata and watch state. QML reads it as `library`.
class Library : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(int revision READ revision NOTIFY revisionChanged)
    Q_PROPERTY(bool metadataOnline READ metadataOnline NOTIFY statusChanged)
    // "none", "checking", "valid", "invalid" or "offline"
    Q_PROPERTY(QString tmdbKeyStatus READ tmdbKeyStatus NOTIFY tmdbKeyStatusChanged)
    Q_PROPERTY(int unmatchedCount READ unmatchedCount NOTIFY revisionChanged)
    Q_PROPERTY(int hiddenCount READ hiddenCount NOTIFY revisionChanged)
    // -1 until measureCache() has run.
    Q_PROPERTY(qint64 cacheBytes READ cacheBytes NOTIFY cacheBytesChanged)
    // Set by the player: background work (episode stills) waits meanwhile.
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

    // --- Browsing ---------------------------------------------------------
    // Home row, most recent first.
    Q_INVOKABLE QVariantList featured(int max);
    // what: all, movies, shows or other (folders set to Other).
    Q_INVOKABLE QVariantList browse(const QString &what, const QString &sort);
    Q_INVOKABLE QVariantList search(const QString &text, const QString &what = QStringLiteral("all"));
    Q_INVOKABLE QVariantList hiddenTitles();
    // Options: {sort: title|year|added|unwatched|runtime, reverse, genre, decade, show: ""|unwatched|watched|favorites}.
    Q_INVOKABLE QVariantList browseGrid(const QString &what, const QVariantMap &options);
    // {category: options} to {category: count}.
    Q_INVOKABLE QVariantMap gridCounts(const QVariantMap &optionsByCategory);
    // Filter choices for a category: {genres: [{name, count}], decades: [{decade, count}]}.
    Q_INVOKABLE QVariantMap gridFacets(const QString &what);
    Q_INVOKABLE QVariantMap details(const QString &type, int id);

    // --- Playback ---------------------------------------------------------
    Q_INVOKABLE QVariantMap playInfo(int itemId);
    // Fit or Fill (playInfo "fill"): a movie's own, all its parts together; an episode's is its show's.
    Q_INVOKABLE void setFill(int itemId, bool fill);
    Q_INVOKABLE int nextEpisode(int itemId);
    Q_INVOKABLE int prevEpisode(int itemId);
    Q_INVOKABLE bool saveProgress(int itemId, double position, double duration);
    // Seconds played (not position). Under 30 s is ignored.
    Q_INVOKABLE void recordSession(int itemId, double seconds, bool completed);
    // Since a time (0 = ever). Keys: moviesPlayed, moviesMarked, episodesPlayed, episodesMarked, showsPlayed,
    // showsFinished, hours, sessions, topGenre, topDecade, topDirector (+ topDirectorMovies), firstPlayed.
    // "Played" means watched to the end in the app; "marked" means marked by hand.
    Q_INVOKABLE QVariantMap stats(qint64 since = 0);
    Q_INVOKABLE void saveTrackPrefs(int itemId, const QString &sid, const QString &aid, double subDelay, const QString &subFile);

    // --- State ------------------------------------------------------------
    Q_INVOKABLE void setWatched(const QString &type, int id, bool watched);
    Q_INVOKABLE void setSeasonWatched(int showId, int season, bool watched);
    Q_INVOKABLE void toggleFavorite(const QString &type, int id);
    // Episode favorites are separate from their show's.
    Q_INVOKABLE void toggleEpisodeFavorite(int itemId);
    // An episode acts on its show.
    Q_INVOKABLE void setHidden(const QString &type, int id, bool hidden);
    Q_INVOKABLE void markSeen(const QString &type, int id);
    // {state: ok|drive|missing}; drive is the drive's name.
    Q_INVOKABLE QVariantMap fileState(int itemId);
    // Unplugged drives that hold titles.
    Q_INVOKABLE QStringList absentDrives();
    // Mount folder of the path's drive; empty on the internal disk.
    static QString driveRoot(const QString &path);
    // The drive's mount folder is gone, or there but empty: an unplugged drive, or a network share that is not mounted (its mount point stays behind as an empty folder).
    static bool driveAway(const QString &root);
    // {paths, files, bytes}.
    Q_INVOKABLE QVariantMap removalInfo(const QString &type, int id);
    // Black borders inside the video, measured in the background; answers with cropFound.
    Q_INVOKABLE void requestCrop(int itemId);
    // Probed in the background; answers with fileInfoReady.
    Q_INVOKABLE void requestFileInfo(int itemId);
    // Removes for good. Scans skip its paths until Settings → Removed titles restores them.
    // deleteFiles also deletes from disk. False if a file could not be deleted; the title is kept.
    Q_INVOKABLE bool removeTitle(const QString &type, int id, bool deleteFiles);
    // The next scan picks it up again.
    Q_INVOKABLE void restorePath(const QString &path);
    // Empty category means automatic.
    Q_INVOKABLE void setCategory(const QString &type, int id, const QString &category);
    // Splits a show (or films in parts) into movies, one per file. Stays after rescans. Returns the movie ids.
    Q_INVOKABLE QVariantList convertToMovies(int showId, int tmdbId = 0);
    // Turns a movie that is really a series into one show's episodes. Stays after rescans. Returns the show id.
    Q_INVOKABLE int convertToShow(int movieId, int tmdbId = 0);

    // --- Metadata ---------------------------------------------------------
    // Names the title came from, for a typed search.
    Q_INVOKABLE QStringList sourceNames(const QString &type, int id);
    // Chapter thumbnail; "" until chapterThumbReady() follows.
    Q_INVOKABLE QString chapterThumb(const QString &videoPath, double seconds);
    // Only the newest search is answered; an older one is dropped.
    Q_INVOKABLE void identifySearch(const QString &type, const QString &query, int year);
    Q_INVOKABLE void cancelIdentifySearch();
    // The director (a series: its creators) of a result, answered by identifyDirector(). Asked for the first results by the search itself, for the others when the page needs them; each only once per search.
    Q_INVOKABLE void loadIdentifyDirector(int tmdbId);
    Q_INVOKABLE void applyMatch(const QString &type, int id, int tmdbId);
    Q_INVOKABLE void setManualTitle(const QString &type, int id, const QString &title, int year);
    Q_INVOKABLE void refreshMetadata(const QString &type, int id);
    // Retries unmatched titles, e.g. after the key changed.
    Q_INVOKABLE void verifyTmdbKey(bool retryUnmatched = false);

    // Answers artworkOptionsReady with {posters, backdrops}, each {thumb, path}. Newest request only.
    Q_INVOKABLE void artworkOptions(const QString &type, int id);
    Q_INVOKABLE void cancelArtworkOptions();
    // The widest a cover shows, in device pixels. When that needs a bigger (or allows a smaller) TMDB poster, the posters are fetched again.
    Q_INVOKABLE void setCoverWidth(int pixels);
    // The smallest TMDB poster size at least `pixels` wide, never under w342 (the card's headroom for sharp scaling).
    static QString posterSizeFor(int pixels);
    // Thumbnails stay on disk a couple of days. previewFor() gives the file URL once kept, else "".
    Q_INVOKABLE QString previewFor(const QString &thumbUrl) const;
    // kind "poster" or "fanart"; path is TMDB's image path.
    Q_INVOKABLE void setArtwork(const QString &type, int id, const QString &kind, const QString &path);
    Q_INVOKABLE void resetArtwork(const QString &type, int id);
    // Whether the cover or backdrop was picked by hand ("None" too), so there is a default to go back to.
    Q_INVOKABLE bool hasCustomArtwork(const QString &type, int id);
    Q_INVOKABLE void identifyUnmatched();
    // Manual matches are kept.
    Q_INVOKABLE void reidentifyAll();
    // Fetches what TMDB says about every matched title again (ratings, descriptions, credits, logos, trailers, artwork),
    // keeping every match. Lighter than reidentifyAll(): nothing is matched again. Waits for lookups already running.
    Q_INVOKABLE void updateDetails();

    // --- Downloaded data ---
    qint64 cacheBytes() const { return m_cacheBytes; }
    // Walks the cache off the UI thread.
    Q_INVOKABLE void measureCache();
    // They are fetched again in the background.
    Q_INVOKABLE void clearCache();
    // Missing artwork is fetched again from its saved TMDB path. A missing video is taken again too.
    void repairImages();
    void cleanCache();
    void refreshStale();

    // --- Library management ---
    Q_INVOKABLE void rescan();
    Q_INVOKABLE QVariantList listDirs(const QString &path);
    Q_INVOKABLE QVariantList quickLocations();

signals:
    void scanningChanged();
    void statusChanged();
    void revisionChanged();
    void cacheBytesChanged();
    void tmdbKeyStatusChanged();
    void playingChanged();
    void chapterThumbReady(const QString &videoPath, double seconds, const QString &url);
    void artworkOptionsReady(const QVariantMap &options);
    // `source` is the kept file's URL, or the original one when saving failed.
    void artworkPreviewReady(const QString &thumbUrl, const QString &source);
    void identifyResults(const QVariantList &results);
    void identifyDirector(int tmdbId, const QString &director);
    // drive: name of the drive that came back, or empty.
    void titlesReturned(int titles, const QString &drive);
    // Its titles stay hidden until it is back.
    void titlesGone(int titles, const QString &drive);
    // The library could not be saved.
    void libraryError(const QString &message);
    void fileInfoReady(int itemId, const QVariantMap &info);
    // mpv's video-crop for the title, "" when there is nothing to crop.
    void cropFound(int itemId, const QString &crop);

private:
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
    void updateWatcher();

    void startMetadata();
    void nextFrame();
    // local: already looked up. null looks them up now.
    void processMovie(int id, const LocalMeta *local = nullptr);
    void processShow(int id, const LocalMeta *local = nullptr, const QHash<int, LocalMeta> *episodes = nullptr);
    // Local .nfo and artwork. Locked matches are skipped. False when TMDB is not set up.
    bool applyLocal(const QString &table, int id, bool locked, const LocalMeta &files, int &tmdbId);
    // refresh=true overwrites with TMDB's current data. Otherwise only empty fields are filled.
    void fetchMovie(int id, int tmdbId, bool refresh = false);
    // Queries tried in turn: with and without the year, alternate titles, parsed names, transliterations.
    QList<QPair<QString, int>> matchQueries(const QString &title, int year, const QStringList &rawNames) const;
    // The first query to score MatchScore::kAccept wins. knownYear still counts for a year off by one.
    // done(id): 0 for none, -1 for an error.
    void searchChain(bool tv, QList<QPair<QString, int>> queries, int knownYear, const std::function<void(int)> &done);
    void runIdentifySearch(const QString &kind, QList<QPair<QString, int>> queries, int generation);
    void fetchShow(int showId, int tmdbId, bool refresh = false);
    void fetchSeasons(int showId, int tmdbId, bool refresh = false);
    void applySeason(int showId, int season, const QJsonObject &json, bool refresh);
    bool wantsTmdbImage(const QString &file, const QString &storedPath, const QString &tmdbPath) const;
    void setTmdbImage(const QString &table, int id, const QString &column, const QString &tmdbPath, const QString &size);
    void localEpisodeMetadata(int showId, const QHash<int, LocalMeta> *episodes);
    void setImage(const QString &table, int id, const QString &column, const QString &url);
    QString backdropSize() const;
    QString posterSize() const;
    void applyExtras(const QString &table, int id, const QJsonObject &json, bool refresh = false);
    void setSeasonPoster(int showId, int season, const QString &tmdbPath);
    // Cache file, not a poster.jpg beside the video.
    bool isCached(const QString &file) const;
    static bool isOngoing(const QJsonObject &tv);
    void fetchExtras();
    void resizeBackdrops();
    void hashNext();
    void metaTaskDone();
    void scheduleMetaStatus();
    // Rolls back and tells the user on failure.
    bool commitOrReport();

    static bool isNewSince(qint64 since);
    // brief: no long text (for lists). counts: the show's episode totals, if known.
    QVariantMap movieCard(const QVariantMap &r, bool brief = false);
    QVariantMap showCard(const QVariantMap &r, bool brief = false, const QVariantMap *counts = nullptr);
    QVariantMap episodeCard(const QVariantMap &r, const QVariantMap &show);
    QVariantMap showRow(int id);
    int showIdOf(const QString &type, int id);
    bool isLibraryRoot(const QString &dir) const;
    QPair<QString, int> artTarget(const QString &type, int id);
    // Next episodes of shows in progress, most recent first.
    QList<QPair<qint64, QVariantMap>> nextUp(const QSet<int> &excludeShows);
    // Empty when there is none.
    QVariantMap nextEpisodeRow(int showId);
    QVariantMap cachedCard(const QString &type, int id);
    QVariantList collect(const QString &what, bool hiddenOnly = false);
    // Cached until the database or the library folders change.
    const QVariantList &allCards(bool hiddenOnly);
    QStringList otherRoots() const;
    mutable QStringList m_otherRoots;
    mutable bool m_otherRootsRead = false;
    bool inOtherRoot(const QString &path, const QStringList &roots) const;

    AppSettings *m_settings;
    Database m_db;
    QNetworkAccessManager m_nam;
    TmdbClient m_tmdb;
    int m_identifyGeneration = 0;
    // Genre names by id for "movie" and "tv", fetched when an Identify search first needs them and kept until the language changes.
    QHash<QString, QHash<int, QString>> m_genreNames;
    QString m_identifyKind; // "movie" or "tv": what the latest search found
    QSet<int> m_directorAsked; // results whose director was already asked for in this search
    void loadGenreNames(const QString &kind, const std::function<void()> &then);
    int m_artworkGeneration = 0;
    ImageCache m_images;
    ImageCache m_previews;
    QFutureWatcher<QList<ScanEntry>> m_scanWatcher;
    QFileSystemWatcher m_fsWatcher;
    QTimer m_rescanTimer;
    QTimer m_changeTimer;
    QTimer m_metaStatusTimer;
    bool m_scanning = false;
    bool m_rescanPending = false;
    QString m_status;
    int m_revision = 0;
    struct CardCache {
        QVariantList cards;
        QHash<QString, int> index; // "type:id" -> position in cards
        quint64 writes = ~quint64(0);
        QStringList otherRoots;
    };
    CardCache m_cards[2]; // [0] shown, [1] hidden.
    // Cached by path and guessed year: each card rebuild asks again for every unidentified file.
    QHash<QString, bool> m_homeVideo;
    // Parts of one film share a TMDB id, or the title and year when unidentified. Different films stay separate.
    const QHash<int, QList<int>> &partGroups();
    QList<QVariantMap> moviesIn(const QString &dir);
    static QList<QPair<int, int>> episodeNumbers(const QList<QVariantMap> &files);
    void takeRows(const QString &sql, int max, const std::function<bool(const QVariantMap &)> &add);
    QVariantMap filmTile(FeaturedRow &row, int itemId);
    void addResumeTiles(FeaturedRow &row, int max);
    void addRecentTiles(FeaturedRow &row, int max);
    QVariantMap filmDetails(int id);
    QVariantList partTiles(const QList<QVariantMap> &rows, const QVariantMap &film);
    static QVariantMap partToPlay(const QList<QVariantMap> &rows);
    QVariantMap showDetails(const QString &type, int id);
    QVariantList seasonTabs(int showId, const QVariantMap &show);
    QVariantMap episodeToPlay(int episodeId, int showId);
    QList<int> filmParts(int id);
    // Ids for an SQL IN, e.g. "12,13".
    QString partList(int id);
    void setTitleColumn(const QString &type, int id, const QString &column, const QVariant &value);
    // One card per film in parts, with watch state and progress combined.
    QVariantMap filmCard(int id, bool brief = false);
    QVariantMap filmCardFromRows(const QList<QVariantMap> &rows, bool brief);
    struct PartCache {
        QHash<int, QList<int>> groups;
        quint64 writes = ~quint64(0);
    } m_parts;
    int m_metaPending = 0;
    QString m_tmdbKeyStatus = "none";
    int m_verifySerial = 0;
    // One file at a time.
    QString m_framesDir;
    QString m_imagesDir;
    QString m_previewsDir;
    QTimer m_upkeepTimer;
    QThreadPool m_framePool;
    QFutureWatcher<bool> m_frameWatcher;
    int m_frameId = 0;
    QString m_frameFile;
    int m_framesDone = 0;
    bool m_playing = false;
    QThreadPool m_chapterPool;
    QSet<QString> m_chapterPending;
    QSet<QString> m_extrasPending; // "table:id" with a TMDB request in flight
    bool m_hashing = false;
    bool m_metaAgain = false; // startMetadata() came in while a pass ran
    bool m_localLookup = false;
    bool m_detailsRunning = false; // updateDetails() started and its lookups have not all answered
    bool m_detailsAgain = false; // updateDetails() came in while other lookups ran
    qint64 m_cacheBytes = -1;
    bool m_measuring = false;
};
