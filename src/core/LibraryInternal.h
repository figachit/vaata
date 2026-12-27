#pragma once

#include <QJsonArray>
#include <QJsonObject>
#include <QPair>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

enum MetaState { MetaPending = 0, MetaDone = 1, MetaUnmatched = 2 };

enum LengthCheck { LengthUnchecked = 0, LengthFits = 1, LengthTooShort = 2 };

namespace LibraryInternal {

inline constexpr double kWatchedThreshold = 0.90;

// Code 34: it doesn't exist. Any other failure is tried again.
inline bool tmdbNotFound(const QJsonObject &json)
{
    return json.value(QLatin1String("status_code")).toInt() == 34;
}

// Bump to fetch logos, trailers and credits again.
inline constexpr int kExtrasVersion = 2;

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
      "meta_state=0 ";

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

QString mountParent(const QString &path, const QStringList &bases);

QString creditNames(const QJsonObject &json, bool show);

// Not ", ": a name can hold one ("Sammy Davis, Jr.").
inline constexpr QLatin1String kCreditSeparator("; ");

QString creditText(const QString &names);

QString runtimeText(int minutes);

double progressOf(const QVariantMap &r);

int minutesOf(const QVariantMap &r);

QString frameUrl(const QVariantMap &r);
bool frameWanted(const QVariantMap &r);

QString yearOf(const QString &date);

QStringList genreNames(const QJsonArray &genres);

QPair<QJsonObject, int> bestMatch(const QJsonArray &results, const QString &title, int year, bool tv, const QSet<int> &skip = {});

bool looksLikeHomeVideo(const QVariantMap &r);

QString sortKey(const QString &title);

QString sortTitleOf(const QVariantMap &r);

// hideWatched is the older "unwatched".
bool passesOptions(const QVariantMap &c, const QVariantMap &opts);

void sortCards(QVariantList &cards, const QString &sort, bool reverse = false);

QString bestLogo(const QJsonObject &details, const QString &lang);
QString bestTrailer(const QJsonObject &details, const QString &lang);

qint64 pathSize(const QString &path);

} // namespace LibraryInternal
