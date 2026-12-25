#include "MatchScore.h"

#include "FilenameParser.h"

#include <QRegularExpression>
#include <QSet>
#include <QStringList>
#include <algorithm>
#include <cmath>

namespace MatchScore {

namespace {
// normalized() with accents dropped and numbers as digits: "Amélie" -> "amelie", "Rocky II" -> "rocky 2". Only for
// comparing: shows are stored under normalized(), which must not change.
QString folded(const QString &title)
{
    static const QList<QPair<QString, QString>> letters{{"ß", "ss"}, {"æ", "ae"}, {"œ", "oe"}, {"ø", "o"}, {"ł", "l"},
                                                        {"đ", "d"},  {"ı", "i"},  {"²", " 2"}, {"³", " 3"}};
    static const QRegularExpression accents(R"([\x{0300}-\x{036f}])");
    static const QHash<QString, QString> numbers{{"one", "1"},     {"two", "2"},     {"three", "3"}, {"four", "4"}, {"five", "5"},
                                                 {"six", "6"},     {"seven", "7"},   {"eight", "8"}, {"nine", "9"}, {"ten", "10"},
                                                 {"eleven", "11"}, {"twelve", "12"}, {"ii", "2"},    {"iii", "3"},  {"iv", "4"},
                                                 {"vi", "6"},      {"vii", "7"},     {"viii", "8"},  {"ix", "9"},   {"xi", "11"},
                                                 {"xii", "12"},    {"xiii", "13"}};
    static const QHash<QString, QString> letterNumbers{{"i", "1"}, {"v", "5"}, {"x", "10"}};
    QString t = title.toLower();
    for (const auto &[from, to] : letters)
        t.replace(from, to);
    t = t.normalized(QString::NormalizationForm_D);
    t.remove(accents);
    QStringList words = FilenameParser::normalized(t).split(' ', Qt::SkipEmptyParts);
    for (qsizetype i = 0; i < words.size(); ++i) {
        // A single letter is a number only after a title ("Rocky V"), not at its start ("X", "V for Vendetta").
        words[i] = i > 0 ? letterNumbers.value(words[i], words[i]) : words[i];
        words[i] = numbers.value(words[i], words[i]);
    }
    return words.join(' ');
}

// Equal but for spaces: release names drop apostrophes and hyphens ("Charlottes Web", "Spiderman").
bool sameWithoutSpaces(QString a, QString b)
{
    return a.remove(' ') == b.remove(' ');
}
} // namespace

double titleSimilarity(const QString &a, const QString &b)
{
    const QString na = FilenameParser::normalized(a);
    const QString nb = FilenameParser::normalized(b);
    if (na.isEmpty() || nb.isEmpty())
        return 0;
    if (na == nb)
        return 1;
    const QString fa = folded(a);
    const QString fb = folded(b);
    if (sameWithoutSpaces(fa, fb))
        return 0.97;
    const QStringList wa = fa.split(' ', Qt::SkipEmptyParts);
    const QStringList wb = fb.split(' ', Qt::SkipEmptyParts);
    const QSet<QString> sa(wa.cbegin(), wa.cend());
    const QSet<QString> sb(wb.cbegin(), wb.cend());
    const qsizetype common = QSet<QString>(sa).intersect(sb).size();
    const qsizetype all = QSet<QString>(sa).unite(sb).size();
    // Shares of words in common (Jaccard), a little less than equal.
    return all > 0 ? 0.9 * double(common) / double(all) : 0;
}

bool isShortTitle(const QString &want, const QString &full)
{
    const QString w = folded(want);
    if (w.isEmpty())
        return false;
    // Where a subtitle starts: "Borat: ...", "Rogue One - ...", "Birdman or (...)", "Dr. Strangelove or: ...".
    static const QRegularExpression subtitle(R"(\s+or\s*[:(]|:|\s[-\x{2013}\x{2014}]\s|\s\()",
                                             QRegularExpression::CaseInsensitiveOption);
    auto it = subtitle.globalMatch(full);
    while (it.hasNext())
        if (sameWithoutSpaces(folded(full.left(it.next().capturedStart(0))), w))
            return true;
    return false;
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

bool tooShort(double fileMinutes, int filmMinutes)
{
    return fileMinutes > 0 && filmMinutes > 0 && fileMinutes < filmMinutes / 2.0;
}

bool fits(double fileMinutes, int filmMinutes)
{
    return fileMinutes > 0 && filmMinutes > 0 && !tooShort(fileMinutes, filmMinutes) && fileMinutes <= filmMinutes * 2.0;
}

} // namespace MatchScore
