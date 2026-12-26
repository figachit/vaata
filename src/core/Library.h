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
    // Backdrops of the titles in the library, in random order.
    Q_INVOKABLE QStringList screenSaverBackdrops(int max);
    // what: all, movies, shows or other (folders set to Other).
    Q_INVOKABLE QVariantList browse(const QString &what, const QString &sort);
    Q_INVOKABLE QVariantList search(const QString &text, const QString &what = QStringLiteral("all"));
    // The same, as a CardList for Search's grid. It has no parent: QML owns it and frees it once no page holds it.
    Q_INVOKABLE CardList *searchList(const QString &text, const QString &what) { return new CardList(search(text, what)); }
    Q_INVOKABLE QVariantList hiddenTitles();
    // Options: {sort: title|year|added|unwatched|runtime, reverse, genre, decade, show: ""|unwatched|watched|favorites}.
    Q_INVOKABLE QVariantList browseGrid(const QString &what, const QVariantMap &options);
    // The same, kept in C++ for the Home grid (see CardList).
    Q_INVOKABLE CardList *gridList(const QString &what, const QVariantMap &options);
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
    // `itemId`: the film's own id for one in parts that plays as one (playInfo "joined"); `position` is then in the whole film.
    Q_INVOKABLE bool saveProgress(int itemId, double position, double duration);
    // What to open for such a film; joinedReady follows. Its files are looked at in the background.
    Q_INVOKABLE void requestJoined(int itemId);
    // The track chosen in one of its files, in another (JoinedFilm::sameTrack); `files`: joinedReady's "tracks".
    Q_INVOKABLE static QString sameTrack(const QVariantList &files, const QString &type, int from, int to, const QString &id);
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
    // Out of Home's featured row until the title is played again (a show: any of its episodes).
    Q_INVOKABLE void removeFromFeatured(const QString &type, int id);
    Q_INVOKABLE void markSeen(const QString &type, int id);
    // {state: ok|drive|missing}; drive is the drive's name.
    Q_INVOKABLE QVariantMap fileState(int itemId);
    // Unplugged drives that hold titles.
    Q_INVOKABLE QStringList absentDrives();
    // Mount folder of the path's drive; empty on the internal disk.
    static QString driveRoot(const QString &path);
    // The drive's mount folder is gone, or there but empty: an unplugged drive, or a network share that is not mounted (its mount point stays behind as an empty folder).
    static bool driveAway(const QString &root);
    // {paths, files, bytes, versions: the copies these are, away: copies on drives that are not connected, which stay,
    // linked: another version is the same file by another path, so this one can't be deleted alone, choices: the versions, as
    // on the movie's page, with the hidden ones}.
    // type: "movie" is every copy of it, "version" the one with this file.
    // deleting: the paths to delete; else the ones scans skip, a folder also when it holds files that are not the title's.
    Q_INVOKABLE QVariantMap removalInfo(const QString &type, int id, bool deleting = true);
    // Black borders inside the video, measured in the background; answers with cropFound.
    Q_INVOKABLE void requestCrop(int itemId);
    // An episode's intro and credits, found by comparing its sound with its neighbours' (IntroFinder) and kept; answers
    // with segmentsFound. Nothing for movies.
    Q_INVOKABLE void requestSegments(int itemId);
    // Probed in the background; answers with fileInfoReady.
    Q_INVOKABLE void requestFileInfo(int itemId);
    // Removes for good. Scans skip its paths until Settings → Removed titles restores them.
    // deleteFiles also deletes from disk. False if a file could not be deleted; the title is kept.
    // confirmed: the paths the user said yes to (removalInfo's). Without them, or when they are others by now, nothing is
    // deleted.
    Q_INVOKABLE bool removeTitle(const QString &type, int id, bool deleteFiles, const QStringList &confirmed = {});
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
    // A title on screen has no picture that works: take a frame from this item's video now, ahead of the queue.
    Q_INVOKABLE void requestFrame(int itemId);
    // Only the newest search is answered; an older one is dropped.
    Q_INVOKABLE void identifySearch(const QString &type, const QString &query, int year);
    Q_INVOKABLE void cancelIdentifySearch();
    // The director (a series: its creators) of a result, answered by identifyDirector(). Asked for the first results by the search itself, for the others when the page needs them; each only once per search.
    Q_INVOKABLE void loadIdentifyDirector(int tmdbId);
    Q_INVOKABLE void applyMatch(const QString &type, int id, int tmdbId);
    // Back to a plain video: the file's own name, in Other, nothing from TMDB, and not looked up again.
    Q_INVOKABLE void unmatchMovie(int id);
    Q_INVOKABLE void setManualTitle(const QString &type, int id, const QString &title, int year);
    Q_INVOKABLE void refreshMetadata(const QString &type, int id);
    // Retries unmatched titles, e.g. after the key changed.
    Q_INVOKABLE void verifyTmdbKey(bool retryUnmatched = false);

    // Answers artworkOptionsReady with {posters, backdrops}, each {thumb, path}, the pictures next to the video
    // (folderPoster, folderBackdrop) and the user's own copies (ownPoster, ownBackdrop), each {path, width, height}, and
    // `folder`, where to start looking for a file. Newest request only.
    Q_INVOKABLE void artworkOptions(const QString &type, int id);
    Q_INVOKABLE void cancelArtworkOptions();
    // The widest a cover shows, in device pixels. When that needs a bigger (or allows a smaller) TMDB poster, the posters are fetched again.
    Q_INVOKABLE void setCoverWidth(int pixels);
    // The smallest TMDB poster size at least `pixels` wide, never under w342 (the card's headroom for sharp scaling).
    static QString posterSizeFor(int pixels);
    // Thumbnails stay on disk a couple of days. previewFor() gives the file URL once kept, else "".
    Q_INVOKABLE QString previewFor(const QString &thumbUrl) const;
    // TMDB artwork is fetched when shown. A card names a picture as image://art/<table>/<id>/<column>/<size><tmdbPath>
    // (seasons: id is "<showId>-<season>"); the "art" image provider calls fetchArt with the part after image://art/.
    static QString artUrl(const QString &table, const QString &id, const QString &column, const QString &tmdbPath,
                          const QString &size);
    static QString artUrl(const QString &table, int id, const QString &column, const QString &tmdbPath, const QString &size)
    {
        return artUrl(table, QString::number(id), column, tmdbPath, size);
    }
    // Downloads the picture (urgent: ahead of the queue), writes its file into the row without rebuilding the lists, and
    // calls back with the file (empty when it can't be had, or the spec is not one).
    void fetchArt(const QString &spec, bool urgent, const std::function<void(const QString &)> &done);
    // Downloads image://art pictures ahead of being shown: the featured row's behind what the screen waits for, a focused
    // title's (urgent) ahead of it, so its page opens with them.
    Q_INVOKABLE void prefetchArt(const QStringList &urls, bool urgent = false);
    // kind "poster" or "fanart"; path is TMDB's image path.
    // Copies a picture file into the app's own folder, scaled down to what the app shows, and uses it. Answers
    // artworkImported.
    Q_INVOKABLE void importArtwork(const QString &type, int id, const QString &kind, const QString &file);
    // Uses a picture file as it is: one next to the video, or the user's own copy.
    Q_INVOKABLE void useArtworkFile(const QString &type, int id, const QString &kind, const QString &file);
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
    // A title page opened: its details are fetched again when older than 30 days (7 for a show still airing).
    Q_INVOKABLE void refreshIfOld(const QString &type, int id) { refreshDetails(type, id, false); }
    // Refresh info, from the title menu: its details are fetched again now.
    Q_INVOKABLE void refreshTitle(const QString &type, int id) { refreshDetails(type, id, true); }

    // --- Library management ---
    Q_INVOKABLE void rescan();
    Q_INVOKABLE QVariantList listDirs(const QString &path);
    // The pictures in a folder (JPG, PNG, WebP), as [{name, path}].
    Q_INVOKABLE QVariantList listImages(const QString &folder);
    Q_INVOKABLE QVariantList quickLocations();

signals:
    void scanningChanged();
    void statusChanged();
    void revisionChanged();
    void cacheBytesChanged();
    void tmdbKeyStatusChanged();
    void playingChanged();
    // A frame asked for with requestFrame is there, "" when none could be taken. revisionChanged follows after the last one.
    void frameTaken(int itemId, const QString &url);
    void chapterThumbReady(const QString &videoPath, double seconds, const QString &url);
    void artworkOptionsReady(const QVariantMap &options);
    // error is "" when the picture was copied and is in use.
    void artworkImported(const QString &kind, const QString &error);
    // resetArtwork is done: the pictures on disk are known again.
    void artworkReset();
    // `source` is the kept file's URL, or the original one when saving failed.
    void artworkPreviewReady(const QString &thumbUrl, const QString &source);
    // failed: TMDB gave no answer (offline, a server error), so the empty list is not "no matches".
    void identifyResults(const QVariantList &results, bool failed);
    void identifyDirector(int tmdbId, const QString &director);
    void identifyGenres(const QVariantMap &genres); // tmdb id (as text) -> genre names, for results shown before the names came
    // drive: name of the drive that came back, or empty.
    void titlesReturned(int titles, const QString &drive);
    // Its titles stay hidden until it is back.
    void titlesGone(int titles, const QString &drive);
    // The library could not be saved.
    void libraryError(const QString &message);
    void fileInfoReady(int itemId, const QVariantMap &info);
    // mpv's video-crop for the title, "" when there is nothing to crop.
    void cropFound(int itemId, const QString &crop);
    // {introStart, introEnd, creditsStart, creditsEnd} in seconds, -1 where none was found.
    void segmentsFound(int itemId, const QVariantMap &found);
    // {url, plainUrl (without the subtitle files), position (where it was left), files: [{id, path, start}], tracks (each file's
    // own, only when they differ)}. No url: none of its files can be read.
    void joinedReady(int itemId, const QVariantMap &film);

private:
    // artworkOptions, once the pictures on disk are known.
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
    // local: already looked up. null looks them up now.
    void processMovie(int id, const LocalMeta *local = nullptr);
    void processShow(int id, const LocalMeta *local = nullptr, const QHash<int, LocalMeta> *episodes = nullptr);
    // Local .nfo and artwork. Locked matches are skipped. False when TMDB is not set up.
    bool applyLocal(const QString &table, int id, bool locked, const LocalMeta &files, int &tmdbId);
    // refresh=true overwrites with TMDB's current data. Otherwise only empty fields are filled.
    void fetchMovie(int id, int tmdbId, bool refresh = false);
    // TMDB's answer for a movie, written to its row.
    void applyMovie(int id, int tmdbId, bool ok, const QJsonObject &details, bool refresh);
    // A movie's search for its film by name.
    struct FilmSearch {
        int id = 0;
        bool locked = false; // when it started
        QString file; // its length is held against the film's; empty: not checked
        QList<QPair<QString, int>> queries;
        int year = 0;
        QSet<int> rejected; // films the file is too short for
        double minutes = 0; // the file's length, once read
    };
    // A file too short for the film goes on to the next film of that name.
    void searchFilm(const FilmSearch &search);
    void filmFound(const FilmSearch &search, int tmdbId, const QJsonObject &details);
    // False once the user has named the title, matched it or made it an episode: a late answer changes nothing.
    bool stillSearching(const FilmSearch &search);
    // Reads the lengths of the files whose film is known, one at a time and not while a film plays.
    void nextLength();
    // Reads the quality of the files that are versions of a movie, one at a time and not while a film plays; those of
    // `firstId`'s movie first.
    void nextQuality(int firstId = 0);
    // Queries tried in turn: with and without the year, alternate titles, parsed names, transliterations.
    QList<QPair<QString, int>> matchQueries(const QString &title, int year, const QStringList &rawNames) const;
    // The first query to score MatchScore::kAccept wins. knownYear still counts for a year off by one.
    // done(id): 0 for none, -1 for an error. skip: films already turned down.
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
    // Cache file, not a poster.jpg beside the video.
    bool isCached(const QString &file) const;
    // What a card shows for a picture column of a row: the user's own file as is, else TMDB's as an image://art URL
    // (fetched when shown), else an older cached file. Empty when there is none.
    QString artOf(const QString &table, const QVariantMap &r, const QString &column) const;
    // fileUrl() with the file's time, read once per file: a card rebuild must not stat every title's picture again.
    QString localUrl(const QString &path) const;
    static bool isOngoing(const QJsonObject &tv);
    void fetchExtras();
    void resizeBackdrops();
    void hashNext();
    // Films matched before their files' lengths were looked at, a batch at a time. A wrong one is looked up again.
    void checkOldMatches(int afterId = 0);
    void metaTaskDone();
    void scheduleMetaStatus();
    // Rolls back and tells the user on failure.
    bool commitOrReport();

    static bool isNewSince(qint64 since);
    // brief: no long text (for lists). counts: the show's episode totals, if known.
    QVariantMap movieCard(const QVariantMap &r, bool brief = false);
    // counts and first (its first episode) when the caller has them for every show already.
    QVariantMap showCard(const QVariantMap &r, bool brief = false, const QVariantMap *counts = nullptr,
                         const QVariantMap *first = nullptr);
    QVariantMap episodeCard(const QVariantMap &r, const QVariantMap &show);
    QVariantMap showRow(int id);
    int showIdOf(const QString &type, int id);
    bool isLibraryRoot(const QString &dir) const;
    QPair<QString, int> artTarget(const QString &type, int id);
    void dropOwnCopies(const QString &table, const QList<int> &rows, const QString &kind = {});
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
    bool inMoviesFolder(const QString &path) const;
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
    struct ScanResult {
        QList<ScanEntry> entries;
        QStringList folders;
    };
    QFutureWatcher<ScanResult> m_scanWatcher;
    QStringList m_scannedFolders; // what the last scan looked in: watched for changes
    QFileSystemWatcher m_fsWatcher;
    QTimer m_rescanTimer;
    QTimer m_changeTimer;
    QPointer<CardList> m_gridList; // the Home grid's current list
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
    // The cards name pictures at a size (image://art): after a size change they are built again.
    void forgetCards()
    {
        for (CardCache &c : m_cards)
            c.writes = ~quint64(0);
        scheduleChanged();
    }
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
    // The parts of a film that plays as one, in order; empty for anything else (the setting is off, or a part is a disc).
    QList<QVariantMap> joinedRows(int itemId);
    bool playsJoined(const QList<QVariantMap> &rows) const;
    static double joinedPosition(const QList<QVariantMap> &rows);
    bool saveJoinedProgress(const QList<QVariantMap> &rows, double position, double duration);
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
    // One of a movie's versions: its file, or files when it is split; and what is saved for them (see movieOf).
    struct Copy {
        QList<int> ids;
        QList<QVariantMap> rows;
    };
    // The files with one TMDB id. Copies on a drive that is away are known by their ids only.
    struct Movie {
        QList<Copy> shown, hidden;
        QList<int> away;
        bool watched = false, favorite = false; // any copy's
    };
    // Null for a film with one copy, and when versions aren't grouped. Valid until the next write.
    const Movie *movieOf(int id);
    // The copies to show, by age: the visible ones, else the hidden ones. Just this film when it has no other.
    QList<Copy> movieCopies(int id);
    // Every file of the movie, also hidden and away.
    QList<int> movieIds(int id);
    // The file that stands for the movie on its card.
    int leadOf(int id);
    // Of the copies that are here. Empty: none was played, or there is only one.
    QList<int> copyPlayedLast(int id);
    // What Play starts: the copy played last while it is under way, else the best one.
    QList<int> copyToPlay(int id);
    QList<Copy> bestFirst(QList<Copy> copies);
    // For SQL: "1,2,3".
    QString titleIds(const QString &type, int id);
    void addMovieState(QVariantMap &card, int id);
    // {quality: "4K HDR", edition: "Extended", code: both, or the file's name when neither is known}.
    static QVariantMap versionName(const QList<QVariantMap> &rows);
    // The tiles of a movie's versions, the best first.
    QVariantList versionTiles(const QList<Copy> &copies, const QVariantMap &film);
    void shareWatched(int id);
    // first: its first match, not one looked up again.
    void joinMovie(int id, bool first);
    // One copy turns out to be another movie: what it only had through the others stays with them.
    void leaveMovie(int id);
    QString artRows(const QString &type, int row);
    QStringList moviePaths(const QList<Copy> &copies, bool deleting);
    void keepMarks(const QList<int> &going);
    void forgetItems(const QList<int> &items);
    // How many movies these files are, without the ones that have another copy here.
    int moviesWithout(const QList<int> &items);
    struct FilmProgress {
        bool watched = false, resumable = false;
        double progress = 0;
    };
    static FilmProgress filmProgress(const QList<QVariantMap> &rows);
    struct MovieCache {
        QList<Movie> list;
        QHash<int, qsizetype> index; // item id -> position in list
        quint64 writes = ~quint64(0);
    } m_movies;
    int m_metaPending = 0;
    QString m_tmdbKeyStatus = "none";
    int m_verifySerial = 0;
    QString m_framesDir;
    QString m_imagesDir;
    QVariantList m_joined; // the files of the film joined last (joinedReady "files")
    QString m_artworkDir; // pictures the user chose, kept with the library (not a cache)
    QString m_previewsDir;
    // One file at a time.
    QThreadPool m_framePool;
    // What requestSegments still has to look for in one episode, one part at a time (the intro first).
    struct SegmentJob {
        int itemId = 0;
        QString path;
        QStringList neighbours;
        QHash<QString, int> ids; // of every path, the episode's own too
        int episodes = 0; // in its season, when it was asked
        int parts = 0; // IntroFinder::Part
        bool checkChapters = true; // the first step leaves out what the file's chapters name
        QVariantMap mine; // the answer so far, as segmentsFound gives it
        std::shared_ptr<std::atomic_bool> cancel; // set when another episode is asked for, or the library closes
    };
    void findSegments(SegmentJob job);
    void forgetSegmentJob(const SegmentJob &job);
    void keepSegments(const SegmentJob &job, int part, const QHash<QString, IntroFinder::Found> &found, bool allThere);
    QThreadPool m_introPool; // one season's analysis at a time
    QHash<int, std::shared_ptr<std::atomic_bool>> m_segmentJobs; // items being analysed, and what stops each
    std::atomic_bool m_stopping{false};
    QFutureWatcher<bool> m_frameWatcher;
    int m_frameId = 0;
    QList<int> m_frameWanted; // asked for by the screen, taken before the rest
    QString m_frameFile;
    mutable QHash<QString, QString> m_localUrls; // cleared when a frame is taken or a scan applied (files may have changed)
    bool m_playing = false;
    QThreadPool m_chapterPool;
    QSet<QString> m_chapterPending;
    QSet<QString> m_extrasPending; // "table:id" with a TMDB request in flight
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
    int m_qualityFirst = 0; // the movie whose page is open
    QSet<int> m_qualityTried; // tried again after a scan: the drive just went, or the disk was full
    bool m_metaAgain = false; // startMetadata() came in while a pass ran
    bool m_localLookup = false;
    bool m_detailsRunning = false; // updateDetails() started and its lookups have not all answered
    bool m_detailsAgain = false; // updateDetails() came in while other lookups ran
    qint64 m_cacheBytes = -1;
    bool m_measuring = false;
};
