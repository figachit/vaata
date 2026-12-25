#include "LibraryInternal.h"

#include "FilenameParser.h"
#include "MatchScore.h"

#include <QDateTime>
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
    if (path.isEmpty())
        return {};
    QString url = QUrl::fromLocalFile(path).toString();
    // The file's time in the address: a picture replaced under the same name is a new address, so it is read again
    // rather than the old one shown from memory (Qt's image cache, ArtKeeper). Qt Quick ignores the query when reading.
    if (const QDateTime t = QFileInfo(path).lastModified(); t.isValid())
        url += QStringLiteral("?v=") + QString::number(t.toMSecsSinceEpoch());
    return url;
}

QString creditNames(const QJsonObject &json, bool show)
{
    QStringList names;
    if (show) {
        const QJsonArray creators = json.value("created_by").toArray();
        for (const auto &c : creators)
            names.append(c.toObject().value("name").toString());
    } else {
        const QJsonArray crew = json.value("credits").toObject().value("crew").toArray();
        for (const auto &c : crew)
            if (c.toObject().value("job").toString() == QLatin1String("Director"))
                names.append(c.toObject().value("name").toString());
    }
    names.removeDuplicates();
    return names.join(kCreditSeparator);
}

QString creditText(const QString &names)
{
    const QStringList list = names.split(kCreditSeparator, Qt::SkipEmptyParts);
    if (list.isEmpty())
        return {};
    QString text = list.mid(0, 3).join(QStringLiteral(", "));
    if (list.size() > 3)
        text += QStringLiteral(" +%1").arg(list.size() - 3);
    return text;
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

double progressOf(const QVariantMap &r)
{
    const double pos = r.value("position").toDouble(), dur = r.value("duration").toDouble();
    return dur > 0 && pos > 0 ? pos / dur : 0.0;
}

int minutesOf(const QVariantMap &r)
{
    const int runtime = r.value("runtime").toInt();
    return runtime > 0 ? runtime : int(r.value("duration").toDouble() / 60);
}

QString frameUrl(const QVariantMap &r)
{
    const QString frame = r.value("frame").toString();
    return fileUrl(frame == QLatin1String("-") ? QString() : frame);
}

// No frame taken yet, and none ruled out ("-"): one can still come.
bool frameWanted(const QVariantMap &r)
{
    return !r.isEmpty() && r.value("frame").toString().isEmpty();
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

QPair<QJsonObject, int> bestMatch(const QJsonArray &results, const QString &title, int year, bool tv, const QSet<int> &skip)
{
    QJsonObject best;
    int bestScore = -1;
    double bestPopularity = -1;
    for (int i = 0; i < results.size(); ++i) {
        const QJsonObject r = results[i].toObject();
        if (skip.contains(r.value("id").toInt()))
            continue;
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
    if (bestScore >= MatchScore::kAccept || year <= 0)
        return {best, bestScore};
    // "Borat (2006)": the title without its subtitle, taken when exactly one title of that very year has it.
    QJsonObject only;
    for (const auto &v : results) {
        const QJsonObject r = v.toObject();
        if (skip.contains(r.value("id").toInt())
            || yearOf(r.value(tv ? "first_air_date" : "release_date").toString()).toInt() != year
            || !(MatchScore::isShortTitle(title, r.value(tv ? "name" : "title").toString())
                 || MatchScore::isShortTitle(title, r.value(tv ? "original_name" : "original_title").toString())))
            continue;
        if (!only.isEmpty())
            return {best, bestScore};
        only = r;
    }
    return only.isEmpty() ? qMakePair(best, bestScore) : qMakePair(only, MatchScore::kAccept);
}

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

QString sortTitleOf(const QVariantMap &r)
{
    const QString stored = r.value("sort_title").toString();
    return stored.isEmpty() || r.value("title").toString().isEmpty() ? sortKey(displayTitle(r)) : stored;
}

bool passesOptions(const QVariantMap &c, const QVariantMap &opts)
{
    QString show = opts.value("show").toString();
    if (show.isEmpty() && opts.value("hideWatched").toBool())
        show = QStringLiteral("unwatched");
    const bool watched = c.value("watched").toBool();
    if ((show == QLatin1String("unwatched") && watched) || (show == QLatin1String("watched") && !watched)
        || (show == QLatin1String("favorites") && !c.value("favorite").toBool()))
        return false;
    // Several picks in a list: any of them passes; both lists must pass.
    const QStringList genres = opts.value("genres").toStringList();
    if (!genres.isEmpty()) {
        const QStringList have = c.value("genres").toString().split(", ");
        const auto hasPick = std::any_of(genres.cbegin(), genres.cend(),
                                         [&](const QString &g) { return have.contains(g, Qt::CaseInsensitive); });
        if (!hasPick)
            return false;
    }
    const QVariantList decades = opts.value("decades").toList();
    if (decades.isEmpty())
        return true;
    const int decade = c.value("year").toInt() / 10 * 10;
    return std::any_of(decades.cbegin(), decades.cend(), [decade](const QVariant &d) { return d.toInt() == decade; });
}

void sortCards(QVariantList &cards, const QString &sort, bool reverse)
{
    struct Key {
        qint64 value;
        QString title;
    };
    QList<Key> keys;
    keys.reserve(cards.size());
    for (const QVariant &v : std::as_const(cards)) {
        const QVariantMap c = v.toMap();
        qint64 value = 0;
        if (sort == "year") {
            const int y = c.value("year").toInt();
            // Newest first, unknown last.
            value = y == 0 ? std::numeric_limits<qint64>::max() : -y;
        } else if (sort == "added") {
            value = -c.value("addedAt").toLongLong();
        } else if (sort == "unwatched") {
            // in progress, then not started, then watched
            value = c.value("watched").toBool() ? 2 : c.value("progress").toDouble() > 0 ? 0 : 1;
        } else if (sort == "runtime") {
            const int m = c.value("runtimeMin").toInt();
            // Shortest first, unknown last.
            value = m == 0 ? std::numeric_limits<qint64>::max() : m;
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
