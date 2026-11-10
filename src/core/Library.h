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
struct LocalMeta; // a title's .nfo and artwork files, read off the UI thread (LibraryMetadata.cpp)
struct ScanState; // what a scan found and changed (LibraryScan.cpp)
struct FeaturedRow; // the home row being built (LibraryCards.cpp)

// The media library: scanning, metadata, watch state. Exposed to QML as
// `library`. All read methods return plain maps/lists for QML models.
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
    // Bytes of artwork and video stills in the cache; -1 until measured
    // (measureCache()).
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
    // Home screen row, most recent first: in-progress movies/episodes and
    // next-up episodes (flagged "resume"), and recently added titles.
    Q_INVOKABLE QVariantList featured(int max);
    // what: "all", "movies", "shows" or "other" (titles from library folders
    // whose type is set to Other).
    Q_INVOKABLE QVariantList browse(const QString &what, const QString &sort);
    Q_INVOKABLE QVariantList search(const QString &text, const QString &what = QStringLiteral("all"));
    // Titles hidden from home, the grids and search.
    Q_INVOKABLE QVariantList hiddenTitles();
    // Grid of one category with options {sort: title|year|added|unwatched|runtime,
    // reverse, genre, decade, show: ""|unwatched|watched|favorites}.
    Q_INVOKABLE QVariantList browseGrid(const QString &what, const QVariantMap &options);
    // Number of titles per category, each with its own grid options:
    // {category: options} in, {category: count} out.
    Q_INVOKABLE QVariantMap gridCounts(const QVariantMap &optionsByCategory);
    // Filter choices for a category: {genres: [{name, count}], decades: [{decade, count}]}.
    Q_INVOKABLE QVariantMap gridFacets(const QString &what);
    Q_INVOKABLE QVariantMap details(const QString &type, int id);

    // --- Playback ---------------------------------------------------------
    Q_INVOKABLE QVariantMap playInfo(int itemId);
    Q_INVOKABLE int nextEpisode(int itemId);
    Q_INVOKABLE int prevEpisode(int itemId);
    // Returns true when this call marked the item as watched.
    Q_INVOKABLE bool saveProgress(int itemId, double position, double duration);
    // One viewing ended: `seconds` actually played (not position), and
    // whether it reached the end. Feeds stats(); under 30 s is ignored.
    Q_INVOKABLE void recordSession(int itemId, double seconds, bool completed);
    // Watching stats (since a time, 0 = ever): moviesPlayed / moviesMarked,
    // episodesPlayed / episodesMarked, showsPlayed, showsFinished, hours,
    // sessions, topGenre, topDecade, topDirector (+ topDirectorMovies, only
    // with 2+ of their films played), firstPlayed. "Played" means watched to
    // the end in Kinazala; "marked" means marked as watched by hand.
    Q_INVOKABLE QVariantMap stats(qint64 since = 0);
    Q_INVOKABLE void saveTrackPrefs(int itemId, const QString &sid, const QString &aid, double subDelay, const QString &subFile);

    // --- State ------------------------------------------------------------
    Q_INVOKABLE void setWatched(const QString &type, int id, bool watched);
    Q_INVOKABLE void setSeasonWatched(int showId, int season, bool watched);
    Q_INVOKABLE void toggleFavorite(const QString &type, int id);
    // An episode as a favorite of its own (shown in a Favorites tab on the
    // show's page); toggleFavorite("episode", …) favorites the whole show.
    Q_INVOKABLE void toggleEpisodeFavorite(int itemId);
    // type "movie", "show" or "episode" (acts on its show).
    Q_INVOKABLE void setHidden(const QString &type, int id, bool hidden);
    // A new title (isNew on its card) was focused: it isn't new any more.
    Q_INVOKABLE void markSeen(const QString &type, int id);
    // Before playing: {state: "ok"}, or "drive" (its drive isn't connected;
    // drive = the drive's name) or "missing" (moved, renamed or deleted).
    Q_INVOKABLE QVariantMap fileState(int itemId);
    // Drives that hold titles of this library but aren't connected now.
    Q_INVOKABLE QStringList absentDrives();
    // The mount folder of the drive a path is on ("/run/media/deck/SanDisk"),
    // empty on the internal disk.
    static QString driveRoot(const QString &path);
    // What removing a title involves: {paths: [files/folders], files, bytes}.
    Q_INVOKABLE QVariantMap removalInfo(const QString &type, int id);
    // Reads one video file's format and streams in the background (see
    // MediaProbe) and answers with fileInfoReady.
    Q_INVOKABLE void requestFileInfo(int itemId);
    // Takes a title out of the library for good: its files/folders are
    // excluded from future scans (Settings → Removed titles undoes it).
    // With deleteFiles the files are also deleted from disk.
    // Returns false when files could not be deleted; the title is then kept.
    Q_INVOKABLE bool removeTitle(const QString &type, int id, bool deleteFiles);
    // Puts a removed path back; the next scan picks it up again.
    Q_INVOKABLE void restorePath(const QString &path);
    // category "" (automatic), "movies", "shows" or "other".
    Q_INVOKABLE void setCategory(const QString &type, int id, const QString &category);
    // A show that is really a movie (or a movie in parts): each of its files
    // becomes a movie, matched to tmdbId if given (else looked up), and stays
    // one on rescans. Returns the movies' ids.
    Q_INVOKABLE QVariantList convertToMovies(int showId, int tmdbId = 0);
    // The other way: a "movie" that is really a series (episodes the scan
    // took for films). The movies in its folder (just it, when it sits in a
    // library folder's top level) become episodes of one show, matched to
    // tmdbId if given (else looked up), and stay episodes on rescans.
    // Returns the show's id.
    Q_INVOKABLE int convertToShow(int movieId, int tmdbId = 0);

    // --- Metadata ---------------------------------------------------------
    // The names a title came from (file name, its folder, the show folder),
    // with dots/underscores as spaces, for typing a search by hand.
    Q_INVOKABLE QStringList sourceNames(const QString &type, int id);
    // Thumbnail of a video at a time (chapter starts). Returns a file URL
    // when cached; otherwise "" and chapterThumbReady() follows.
    Q_INVOKABLE QString chapterThumb(const QString &videoPath, double seconds);
    // Only the newest search is answered (identifyResults): an older one still in flight is dropped, as
    // is one the page that asked has left (cancelIdentifySearch()).
    Q_INVOKABLE void identifySearch(const QString &type, const QString &query, int year);
    Q_INVOKABLE void cancelIdentifySearch();
    Q_INVOKABLE void applyMatch(const QString &type, int id, int tmdbId);
    Q_INVOKABLE void setManualTitle(const QString &type, int id, const QString &title, int year);
    Q_INVOKABLE void refreshMetadata(const QString &type, int id);
    // retryUnmatched: when the key works, look up unmatched titles again
    // (used when the key was just changed).
    Q_INVOKABLE void verifyTmdbKey(bool retryUnmatched = false);

    // Artwork choice for an identified title. artworkOptions() answers with
    // artworkOptionsReady({posters: [{thumb, path}], backdrops: [...]}).
    // Likewise only the newest request is answered; cancelArtworkOptions() drops the one in flight.
    Q_INVOKABLE void artworkOptions(const QString &type, int id);
    Q_INVOKABLE void cancelArtworkOptions();
    // The picker's thumbnails are kept on disk for a couple of days, so
    // opening it again is instant. previewFor() is the file's URL when it is
    // already kept, else empty (artworkPreviewReady follows when it is).
    Q_INVOKABLE QString previewFor(const QString &thumbUrl) const;
    // kind "poster" or "fanart"; path is TMDB's image path.
    Q_INVOKABLE void setArtwork(const QString &type, int id, const QString &kind, const QString &path);
    // Back to TMDB's default artwork.
    Q_INVOKABLE void resetArtwork(const QString &type, int id);
    // Tries titles that found no match again (e.g. after adding a key).
    Q_INVOKABLE void identifyUnmatched();
    // Fetches metadata for every title again; manual matches are kept.
    Q_INVOKABLE void reidentifyAll();

    // --- Downloaded data (LibraryUpkeep.cpp) -------------------------------
    qint64 cacheBytes() const { return m_cacheBytes; }
    // Measures it in a worker thread (a walk over every cached file).
    Q_INVOKABLE void measureCache();
    // Deletes them; they're fetched (and taken) again in the background.
    Q_INVOKABLE void clearCache();
    // Artwork whose file went missing from the cache is fetched again (from
    // its saved TMDB path); a missing video still is taken again.
    void repairImages();
    // Deletes cached files no title uses any more.
    void cleanCache();
    // Fetches TMDB details again for a few titles not refreshed for a while.
    void refreshStale();

    // --- Library management -------------------------------------------------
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
    // Titles found again after their drive was away; `drive` is its name, or empty.
    void titlesReturned(int titles, const QString &drive);
    // A scan found a drive gone: its titles are hidden until it's back.
    void titlesGone(int titles, const QString &drive);
    // Something the user must know about (the library couldn't be saved).
    void libraryError(const QString &message);
    void fileInfoReady(int itemId, const QVariantMap &info);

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
    // local: the title's files, already looked up; null looks them up now.
    void processMovie(int id, const LocalMeta *local = nullptr);
    void processShow(int id, const LocalMeta *local = nullptr, const QHash<int, LocalMeta> *episodes = nullptr);
    // A title's own .nfo and artwork (nothing when its match is locked); the
    // .nfo's TMDB id goes into tmdbId. False when TMDB isn't set up: the
    // title is then settled with what it has.
    bool applyLocal(const QString &table, int id, bool locked, const LocalMeta &files, int &tmdbId);
    // TMDB's details for a title. The first lookup fills only what local
    // data left empty; a refresh (refresh=true) takes TMDB's current data.
    void fetchMovie(int id, int tmdbId, bool refresh = false);
    // Searches to try in turn: title with/without year, bracketed alternate
    // titles, names parsed from the file/folder, and a Cyrillic version of
    // transliterated titles.
    QList<QPair<QString, int>> matchQueries(const QString &title, int year, const QStringList &rawNames) const;
    // Tries each (title, year) search until a result scores MatchScore::kAccept;
    // knownYear is the year the file names (a retry without it, for a year
    // off by one, is still scored against it). done(id), 0 = none, -1 = error.
    void searchChain(bool tv, QList<QPair<QString, int>> queries, int knownYear, const std::function<void(int)> &done);
    // Identify: tries the queries in turn until one has results.
    void runIdentifySearch(const QString &kind, QList<QPair<QString, int>> queries, int generation);
    void fetchShow(int showId, int tmdbId, bool refresh = false);
    void fetchSeasons(int showId, int tmdbId, bool refresh = false);
    void applySeason(int showId, int season, const QJsonObject &json, bool refresh);
    bool wantsTmdbImage(const QString &file, const QString &storedPath, const QString &tmdbPath) const;
    // Fetches the image into column and keeps its TMDB path in column_path.
    void setTmdbImage(const QString &table, int id, const QString &column, const QString &tmdbPath, const char *size);
    void localEpisodeMetadata(int showId, const QHash<int, LocalMeta> *episodes);
    void setImage(const QString &table, int id, const QString &column, const QString &url);
    // TMDB backdrop size for the largest connected screen.
    QString backdropSize() const;
    void applyExtras(const QString &table, int id, const QJsonObject &json, bool refresh = false);
    void setSeasonPoster(int showId, int season, const QString &tmdbPath);
    // A file in the artwork cache (not a local poster.jpg next to the video).
    bool isCached(const QString &file) const;
    static bool isOngoing(const QJsonObject &tv);
    void fetchExtras();
    void resizeBackdrops();
    void hashNext();
    void metaTaskDone();
    void scheduleMetaStatus();
    // Commits; on failure (rolled back) tells the user and returns false.
    bool commitOrReport();

    static bool isNewSince(qint64 since);
    // brief: for lists, without the long text only the title page shows.
    // counts: the show's episode totals when the caller already has them.
    QVariantMap movieCard(const QVariantMap &r, bool brief = false);
    QVariantMap showCard(const QVariantMap &r, bool brief = false, const QVariantMap *counts = nullptr);
    QVariantMap episodeCard(const QVariantMap &r, const QVariantMap &show);
    QVariantMap showRow(int id);
    int showIdOf(const QString &type, int id); // the show, or an episode's show
    bool isLibraryRoot(const QString &dir) const;
    QPair<QString, int> artTarget(const QString &type, int id); // table and row
    // The next episode of shows being watched, most recent first, each with
    // when the show was last played.
    QList<QPair<qint64, QVariantMap>> nextUp(const QSet<int> &excludeShows);
    // The next episode after the last one watched (empty when none).
    QVariantMap nextEpisodeRow(int showId);
    // A title's card from the cached list ("movie"/"show"), or empty.
    QVariantMap cachedCard(const QString &type, int id);
    QVariantList collect(const QString &what, bool hiddenOnly = false);
    // Every title's card with its category in "section", built once and kept
    // until the database or the library folders change.
    const QVariantList &allCards(bool hiddenOnly);
    QStringList otherRoots() const; // cached until the library folders change
    mutable QStringList m_otherRoots;
    mutable bool m_otherRootsRead = false;
    bool inOtherRoot(const QString &path, const QStringList &roots) const;

    AppSettings *m_settings;
    Database m_db;
    QNetworkAccessManager m_nam;
    TmdbClient m_tmdb;
    // Identify and artwork answers are for the newest request only (see identifySearch).
    int m_identifyGeneration = 0;
    int m_artworkGeneration = 0;
    ImageCache m_images;
    ImageCache m_previews; // artwork picker thumbnails, swept after kPreviewDays
    QFutureWatcher<QList<ScanEntry>> m_scanWatcher;
    QFileSystemWatcher m_fsWatcher;
    QTimer m_rescanTimer;
    QTimer m_changeTimer;
    QTimer m_metaStatusTimer; // see scheduleMetaStatus()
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
    CardCache m_cards[2]; // shown titles, hidden ones
    // looksLikeHomeVideo() by path and guessed year: it parses two names, and
    // every card list rebuild asks again for each unidentified file.
    QHash<QString, bool> m_homeVideo;
    // A movie split over files (CD1/CD2, "- 1"/"- 2"): parts in one folder
    // with the same TMDB film (or, unidentified, the same title and year).
    // Each part's id -> its film's part ids, by part number. Parts of
    // different films (Kill Bill Vol. 1/2) stay separate titles.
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
    // The parts' ids for an SQL "id IN (...)": "12,13".
    QString partList(int id);
    // Sets a column of a title: every part of a film, or the show.
    void setTitleColumn(const QString &type, int id, const QString &column,
                        const QVariant &value); // the film's parts, or just {id}
    // One card for a film in parts: the first part's, with the parts' watch
    // state and progress combined.
    QVariantMap filmCard(int id, bool brief = false);
    QVariantMap filmCardFromRows(const QList<QVariantMap> &rows, bool brief);
    struct PartCache {
        QHash<int, QList<int>> groups;
        quint64 writes = ~quint64(0);
    } m_parts;
    int m_metaPending = 0;
    QString m_tmdbKeyStatus = "none";
    int m_verifySerial = 0;
    // Episode stills taken from the video, one file at a time.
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
    bool m_metaAgain = false; // startMetadata() asked for while a pass runs
    bool m_localLookup = false; // startMetadata() is reading local files
    qint64 m_cacheBytes = -1;
    bool m_measuring = false;
};
