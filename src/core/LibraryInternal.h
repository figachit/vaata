#pragma once

#include <QJsonArray>
#include <QJsonObject>
#include <QPair>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// Helpers the Library*.cpp files share; not part of Library's interface.

// meta_state values (items, shows)
enum MetaState { MetaPending = 0, MetaDone = 1, MetaUnmatched = 2 };

// items.length_check: the file's length against the film's. Too short: a clip that shares a name with it.
enum LengthCheck { LengthUnchecked = 0, LengthFits = 1, LengthTooShort = 2 };

namespace LibraryInternal {

inline constexpr double kWatchedThreshold = 0.90;

// TMDB answered that the title or season doesn't exist (its status code 34), rather than not answering: a failed request
// is tried again later, a missing title is settled.
inline bool tmdbNotFound(const QJsonObject &json)
{
    return json.value(QLatin1String("status_code")).toInt() == 34;
}

// Bump to fetch logos/trailers/backdrop paths (and the credits) again for matched titles.
inline constexpr int kExtrasVersion = 2;

// Hand-picked artwork and locked matches stay. Add "WHERE ..." after each.
// Hand-picked artwork and locked matches stay.
inline constexpr char kResetMovieSql[]
    = "UPDATE items SET title=NULL, overview=NULL, genres=NULL, rating=0, "
      "poster=CASE WHEN art_locked&1 THEN poster ELSE NULL END, fanart=CASE WHEN art_locked&2 THEN fanart ELSE NULL END, "
      "fanart_path=CASE WHEN art_locked&2 THEN fanart_path ELSE NULL END, logo=NULL, trailer=NULL, extras=0, "
      "runtime=0, year=0, length_check=0, meta_state=0, tmdb_id=CASE WHEN locked=1 THEN tmdb_id ELSE 0 END ";
inline constexpr char kResetShowSql[]
    = "UPDATE shows SET title=NULL, overview=NULL, genres=NULL, rating=0, year=0, "
      "poster=CASE WHEN art_locked&1 THEN poster ELSE NULL END, fanart=CASE WHEN art_locked&2 THEN fanart ELSE NULL END, "
      "fanart_path=CASE WHEN art_locked&2 THEN fanart_path ELSE NULL END, logo=NULL, trailer=NULL, extras=0, "
      "meta_state=0, tmdb_id=CASE WHEN locked=1 THEN tmdb_id ELSE 0 END ";
inline constexpr char kResetEpisodesSql[]
    = "UPDATE items SET title=NULL, overview=NULL, still=CASE WHEN art_locked&4 THEN still END, rating=0, runtime=0, "
      "meta_state=0 "; // a still picked by hand stays

// Episode totals for show cards; add " WHERE ..." or " WHERE ... GROUP BY show_id".
// A show's episodes as its picture of last resort needs them (the first one stands in).
inline constexpr char kFirstEpisodeSql[]
    = "SELECT id, show_id, season, episode, still, still_path, frame FROM items WHERE kind='episode' AND missing=0";
inline constexpr char kShowCountsSql[]
    = "SELECT show_id, COUNT(*) AS total, SUM(watched) AS seen, COUNT(DISTINCT season) AS seasons, "
      "SUM(CASE WHEN runtime>0 THEN runtime ELSE CAST(duration/60 AS INT) END) AS minutes, "
      "SUM(CASE WHEN watched=0 AND new_since > CAST(strftime('%s','now') AS INT) - 2592000 THEN 1 ELSE 0 END) AS fresh "
      "FROM items";

QString displayTitle(const QVariantMap &r);

int displayYear(const QVariantMap &r);

QString fileUrl(const QString &path);

// For an unplugged drive's folder under one of `bases`: the nearest existing folder above it, where the mount point reappears. Empty if the folder exists or lies outside the bases.
QString mountParent(const QString &path, const QStringList &bases);

// Who made it, as TMDB's JSON says: a film's directors (from its credits), a show's creators. Joined with kCreditSeparator; empty when
// TMDB lists none.
QString creditNames(const QJsonObject &json, bool show);

// Between names in the stored credits. Not ", ": a name can hold one ("Sammy Davis, Jr.").
inline constexpr QLatin1String kCreditSeparator("; ");

// "A, B, C +1": the names TMDB gave (joined with kCreditSeparator), at most three, then how many more. Empty when there are none.
QString creditText(const QString &names);

QString runtimeText(int minutes);

// How far into a file the saved position is, 0 to 1. A rewatch counts as a viewing in progress. Marking watched or finishing resets it to 0.
double progressOf(const QVariantMap &r);

// Its length in minutes: TMDB's runtime, else the file's duration.
int minutesOf(const QVariantMap &r);

// The still taken from the video, if any ("-": none could be taken).
QString frameUrl(const QVariantMap &r);
bool frameWanted(const QVariantMap &r);

QString yearOf(const QString &date);

QStringList genreNames(const QJsonArray &genres);

// Best search result for the file's title, with its MatchScore (0-100). Popularity only breaks ties. skip: TMDB ids to pass over.
QPair<QJsonObject, int> bestMatch(const QJsonArray &results, const QString &title, int year, bool tv, const QSet<int> &skip = {});

// Named like a home video or clip (VID_20230514_181203.mp4): no year or release tags in the file name or its folder.
bool looksLikeHomeVideo(const QVariantMap &r);

QString sortKey(const QString &title);

// Sort key. Stored with matched or named titles. Computed for titles still shown by file name, which can change on a rescan.
QString sortTitleOf(const QVariantMap &r);

// Grid options a card must pass: {show, genre, decade}. show: "" (all),
// "unwatched", "watched" or "favorites"; the older hideWatched means
// "unwatched".
bool passesOptions(const QVariantMap &c, const QVariantMap &opts);

// Sorts by sort: title|year|added|unwatched|runtime. Keys are read once per card, not per comparison.
void sortCards(QVariantList &cards, const QString &sort, bool reverse = false);

// Logo path from a TMDB details reply: PNG only, in lang, then English, then no language. TMDB lists the best first. Empty if none.
QString bestLogo(const QJsonObject &details, const QString &lang);
// Trailer YouTube key: in lang, then English, then any. A trailer over a teaser, then an official one. Empty if none.
QString bestTrailer(const QJsonObject &details, const QString &lang);

// A file's size, or everything in a folder.
qint64 pathSize(const QString &path);

} // namespace LibraryInternal
