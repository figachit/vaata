#pragma once

#include <QJsonArray>
#include <QJsonObject>
#include <QPair>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// Helpers the Library*.cpp files share; not part of Library's interface.

// meta_state values (items, shows)
enum MetaState { MetaPending = 0, MetaDone = 1, MetaUnmatched = 2 };

namespace LibraryInternal {

inline constexpr double kWatchedThreshold = 0.90;

// Bump to fetch logos/trailers/backdrop paths again for matched titles.
inline constexpr int kExtrasVersion = 1;

// Episode totals for show cards; add " WHERE ..." or " WHERE ... GROUP BY show_id".
inline constexpr char kShowCountsSql[]
    = "SELECT show_id, COUNT(*) AS total, SUM(watched) AS seen, COUNT(DISTINCT season) AS seasons, "
      "SUM(CASE WHEN runtime>0 THEN runtime ELSE CAST(duration/60 AS INT) END) AS minutes, "
      "SUM(CASE WHEN watched=0 AND new_since > CAST(strftime('%s','now') AS INT) - 2592000 THEN 1 ELSE 0 END) AS fresh "
      "FROM items";

QString displayTitle(const QVariantMap &r);

int displayYear(const QVariantMap &r);

QString fileUrl(const QString &path);

// For a folder on a removable drive that is not there now (under one of
// `bases`, e.g. /run/media), the nearest folder above it that exists: where
// its mount point appears when the drive is plugged back in. Empty when the
// folder exists, or is not under any of the bases.
QString mountParent(const QString &path, const QStringList &bases);

QString runtimeText(int minutes);

// How far into a file its saved position is, 0 to 1. A saved position means a
// viewing in progress, also a rewatch of a watched title (marking watched or
// finishing resets it to 0).
double progressOf(const QVariantMap &r);

// Its length in minutes: TMDB's runtime, else the file's duration.
int minutesOf(const QVariantMap &r);

// The still taken from the video, if any ("-": none could be taken).
QString frameUrl(const QVariantMap &r);

QString yearOf(const QString &date);

QStringList genreNames(const QJsonArray &genres);

// The search result most likely to be the title the file names, and how
// sure that is (MatchScore, 0-100). Popularity only breaks ties.
QPair<QJsonObject, int> bestMatch(const QJsonArray &results, const QString &title, int year, bool tv);

// Named like a home video or a clip ("VID_20230514_181203.mp4"), not a film:
// no year and no release tags in the file name, and no year in its folder's.
bool looksLikeHomeVideo(const QVariantMap &r);

QString sortKey(const QString &title);

// The sort key: stored with a matched or named title (every place that sets
// the title sets it too); worked out for titles still shown by their file
// name, whose name can change on a rescan.
QString sortTitleOf(const QVariantMap &r);

// Grid options a card must pass: {show, genre, decade}. show: "" (all),
// "unwatched", "watched" or "favorites"; the older hideWatched means
// "unwatched".
bool passesOptions(const QVariantMap &c, const QVariantMap &opts);

// Sorts cards by sort: title|year|added|unwatched|runtime. The keys are
// read out of each card once, not on every comparison.
void sortCards(QVariantList &cards, const QString &sort, bool reverse = false);

// From a TMDB details reply with images and videos (lang: the metadata
// language, "de"):
// the logo's path: PNG only (no SVG support), in lang, then English, then
// without language; TMDB lists the best voted first. Empty: none.
QString bestLogo(const QJsonObject &details, const QString &lang);
// the YouTube key of the trailer: in lang (then English, then any), a
// trailer over a teaser, then an official one. Empty: none.
QString bestTrailer(const QJsonObject &details, const QString &lang);

// A file's size, or everything in a folder.
qint64 pathSize(const QString &path);

} // namespace LibraryInternal
