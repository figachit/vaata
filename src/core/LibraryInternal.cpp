#include "LibraryInternal.h"

#include "FilenameParser.h"
#include "MatchScore.h"

#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QUrl>
#include <algorithm>
#include <limits>
#include <numeric>

namespace LibraryInternal {

QString displayTitle(const QVariantMap &r)
{
    const QString t = r.value("title").toString();
    return t.isEmpty() ? r.value("guess_title").toString() : t;
}

int displayYear(const QVariantMap &r)
{
    const int y = r.value("year").toInt();
    return y > 0 ? y : r.value("guess_year").toInt();
}

QString fileUrl(const QString &path)
{
    return path.isEmpty() ? QString() : QUrl::fromLocalFile(path).toString();
}

QString mountParent(const QString &path, const QStringList &bases)
{
    if (QFileInfo(path).isDir())
        return {};
    for (const QString &b : bases) {
        const QString base = QDir::cleanPath(b);
        QString up = QDir::cleanPath(path);
        if (!up.startsWith(base + QLatin1Char('/')))
            continue;
        // (By name: QDir::cdUp() fails on a folder that is not there.)
        while (up.size() > base.size()) {
            up = QFileInfo(up).path();
            if (QFileInfo(up).isDir())
                return up;
        }
        return {};
    }
    return {};
}

QString runtimeText(int minutes)
{
    if (minutes <= 0)
        return {};
    if (minutes < 60)
        return QStringLiteral("%1m").arg(minutes);
    return QStringLiteral("%1h %2m").arg(minutes / 60).arg(minutes % 60);
}

// How far into a file its saved position is, 0 to 1. A saved position means a
// viewing in progress, also a rewatch of a watched title (marking watched or
// finishing resets it to 0).
double progressOf(const QVariantMap &r)
{
    const double pos = r.value("position").toDouble(), dur = r.value("duration").toDouble();
    return dur > 0 && pos > 0 ? pos / dur : 0.0;
}

// Its length in minutes: TMDB's runtime, else the file's duration.
int minutesOf(const QVariantMap &r)
{
    const int runtime = r.value("runtime").toInt();
    return runtime > 0 ? runtime : int(r.value("duration").toDouble() / 60);
}

// The still taken from the video, if any ("-": none could be taken).
QString frameUrl(const QVariantMap &r)
{
    const QString frame = r.value("frame").toString();
    return fileUrl(frame == QLatin1String("-") ? QString() : frame);
}

QString yearOf(const QString &date)
{
    return date.left(4);
}

QStringList genreNames(const QJsonArray &genres)
{
    QStringList out;
    for (const auto &g : genres)
        out << g.toObject().value("name").toString();
    return out;
}

// The search result most likely to be the title the file names, and how
// sure that is (MatchScore, 0-100). Popularity only breaks ties.
QPair<QJsonObject, int> bestMatch(const QJsonArray &results, const QString &title, int year, bool tv)
{
    QJsonObject best;
    int bestScore = -1;
    double bestPopularity = -1;
    for (int i = 0; i < results.size(); ++i) {
        const QJsonObject r = results[i].toObject();
        const int s = MatchScore::score(title, year, r.value(tv ? "name" : "title").toString(),
                                        r.value(tv ? "original_name" : "original_title").toString(),
                                        yearOf(r.value(tv ? "first_air_date" : "release_date").toString()).toInt(), i);
        const double popularity = r.value("popularity").toDouble();
        if (s > bestScore || (s == bestScore && popularity > bestPopularity)) {
            bestScore = s;
            bestPopularity = popularity;
            best = r;
        }
    }
    return {best, bestScore};
}

// Named like a home video or a clip ("VID_20230514_181203.mp4"), not a film:
// no year and no release tags in the file name, and no year in its folder's.
bool looksLikeHomeVideo(const QVariantMap &r)
{
    const QFileInfo fi(r.value("path").toString());
    if (r.value("guess_year").toInt() > 0 || FilenameParser::parse(fi.fileName()).release)
        return false;
    return FilenameParser::parse(QFileInfo(fi.absolutePath()).fileName()).year <= 0;
}

QString sortKey(const QString &title)
{
    return FilenameParser::normalized(title);
}

// The sort key: stored with a matched or named title (every place that sets
// the title sets it too); worked out for titles still shown by their file
// name, whose name can change on a rescan.
QString sortTitleOf(const QVariantMap &r)
{
    const QString stored = r.value("sort_title").toString();
    return stored.isEmpty() || r.value("title").toString().isEmpty() ? sortKey(displayTitle(r)) : stored;
}

// Grid options a card must pass: {show, genre, decade}. show: "" (all),
// "unwatched", "watched" or "favorites"; the older hideWatched means
// "unwatched".
bool passesOptions(const QVariantMap &c, const QVariantMap &opts)
{
    QString show = opts.value("show").toString();
    if (show.isEmpty() && opts.value("hideWatched").toBool())
        show = QStringLiteral("unwatched");
    const bool watched = c.value("watched").toBool();
    if ((show == QLatin1String("unwatched") && watched) || (show == QLatin1String("watched") && !watched)
        || (show == QLatin1String("favorites") && !c.value("favorite").toBool()))
        return false;
    const QString genre = opts.value("genre").toString();
    if (!genre.isEmpty() && !c.value("genres").toString().split(", ").contains(genre, Qt::CaseInsensitive))
        return false;
    const int decade = opts.value("decade").toInt();
    return decade <= 0 || c.value("year").toInt() / 10 * 10 == decade;
}

// Sorts cards by sort: title|year|added|unwatched|runtime. The keys are
// read out of each card once, not on every comparison.
void sortCards(QVariantList &cards, const QString &sort, bool reverse)
{
    struct Key {
        qint64 value; // the sort's own key, smaller first
        QString title;
    };
    QList<Key> keys;
    keys.reserve(cards.size());
    for (const QVariant &v : std::as_const(cards)) {
        const QVariantMap c = v.toMap();
        qint64 value = 0;
        if (sort == "year") {
            const int y = c.value("year").toInt();
            value = y == 0 ? std::numeric_limits<qint64>::max() : -y; // newest first, unknown last
        } else if (sort == "added") {
            value = -c.value("addedAt").toLongLong();
        } else if (sort == "unwatched") {
            // in progress, then not started, then watched
            value = c.value("watched").toBool() ? 2 : c.value("progress").toDouble() > 0 ? 0 : 1;
        } else if (sort == "runtime") {
            const int m = c.value("runtimeMin").toInt();
            value = m == 0 ? std::numeric_limits<qint64>::max() : m; // shortest first, unknown last
        }
        keys.append({value, c.value("sortTitle").toString()});
    }
    QList<qsizetype> order(cards.size());
    std::iota(order.begin(), order.end(), 0);
    std::stable_sort(order.begin(), order.end(), [&](qsizetype ia, qsizetype ib) {
        const Key &a = keys[ia], &b = keys[ib];
        int cmp = a.value < b.value ? -1 : a.value > b.value ? 1 : 0;
        if (cmp == 0)
            cmp = a.title.compare(b.title);
        return reverse ? cmp > 0 : cmp < 0;
    });
    QVariantList sorted;
    sorted.reserve(cards.size());
    for (qsizetype i : std::as_const(order))
        sorted.append(cards[i]);
    cards = sorted;
}

namespace {
int langRank(const QJsonObject &o, const QString &lang)
{
    const QString l = o.value("iso_639_1").toString();
    return l == lang ? 0 : l == QLatin1String("en") ? 1 : 2;
}
} // namespace

QString bestLogo(const QJsonObject &details, const QString &lang)
{
    QString logo;
    int logoRank = 3;
    // Named const arrays: looping over a temporary would detach (copy) it.
    const QJsonArray logos = details.value("images").toObject().value("logos").toArray();
    for (const auto &v : logos) {
        const QJsonObject o = v.toObject();
        const QString path = o.value("file_path").toString();
        if (path.endsWith(QLatin1String(".png")) && langRank(o, lang) < logoRank) {
            logo = path;
            logoRank = langRank(o, lang);
        }
    }
    return logo;
}

QString bestTrailer(const QJsonObject &details, const QString &lang)
{
    QString trailer;
    int best = 1000;
    const QJsonArray videos = details.value("videos").toObject().value("results").toArray();
    for (const auto &v : videos) {
        const QJsonObject o = v.toObject();
        const QString type = o.value("type").toString();
        if (o.value("site").toString() != QLatin1String("YouTube") || (type != "Trailer" && type != "Teaser"))
            continue;
        const int score = langRank(o, lang) * 4 + (type == "Trailer" ? 0 : 2) + (o.value("official").toBool() ? 0 : 1);
        if (score < best) {
            trailer = o.value("key").toString();
            best = score;
        }
    }
    return trailer;
}

qint64 pathSize(const QString &path)
{
    const QFileInfo fi(path);
    if (!fi.isDir())
        return fi.size();
    qint64 total = 0;
    QDirIterator it(path, QDir::Files | QDir::Hidden | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
    while (it.hasNext())
        total += QFileInfo(it.next()).size();
    return total;
}

} // namespace LibraryInternal
