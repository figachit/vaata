#include "MatchScore.h"

#include "FilenameParser.h"

#include <QSet>
#include <QStringList>
#include <algorithm>
#include <cmath>

namespace MatchScore {

double titleSimilarity(const QString &a, const QString &b)
{
    const QString na = FilenameParser::normalized(a);
    const QString nb = FilenameParser::normalized(b);
    if (na.isEmpty() || nb.isEmpty())
        return 0;
    if (na == nb)
        return 1;
    const QStringList wa = na.split(' ', Qt::SkipEmptyParts);
    const QStringList wb = nb.split(' ', Qt::SkipEmptyParts);
    const QSet<QString> sa(wa.cbegin(), wa.cend());
    const QSet<QString> sb(wb.cbegin(), wb.cend());
    const qsizetype common = QSet<QString>(sa).intersect(sb).size();
    const qsizetype all = QSet<QString>(sa).unite(sb).size();
    // Shares of words in common (Jaccard), a little less than equal.
    return all > 0 ? 0.9 * double(common) / double(all) : 0;
}

int score(const QString &want, int wantYear, const QString &name, const QString &original, int year, int rank)
{
    // Title: up to 60, the better of the shown and the original title.
    const double sim = std::max(titleSimilarity(want, name), titleSimilarity(want, original));
    double s = 60.0 * sim;
    // Year: +30 equal, +20 one off (release vs. festival year), +10 when the
    // file has none (no evidence either way), -10 when it disagrees.
    if (wantYear <= 0)
        s += 10;
    else if (year == wantYear)
        s += 30;
    else if (year > 0 && std::abs(year - wantYear) == 1)
        s += 20;
    else
        s -= 10;
    // TMDB's own ranking: +10 for its first result, +5 for the second.
    s += rank == 0 ? 10 : rank == 1 ? 5 : 0;
    return std::clamp(static_cast<int>(std::lround(s)), 0, 100);
}

} // namespace MatchScore
