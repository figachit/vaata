#include "FilenameParser.h"

#include <QRegularExpression>
#include <QSet>

namespace {

const QSet<QString> &videoExtensions()
{
    static const QSet<QString> exts = {
        "mkv", "mp4", "m4v",  "avi", "mov", "webm", "ts",  "m2ts", "mts",  "wmv",
        "flv", "mpg", "mpeg", "ogv", "vob", "divx", "3gp", "iso",  "rmvb",
    };
    return exts;
}

QString stripExtension(const QString &name)
{
    const int dot = name.lastIndexOf('.');
    if (dot > 0 && videoExtensions().contains(name.mid(dot + 1).toLower()))
        return name.left(dot);
    // Subtitle/nfo extensions are never passed here, so anything else is
    // part of the name (e.g. "Mr. Robot").
    return name;
}

// Tokens that mark the end of the title in release names.
const QRegularExpression &junkRe()
{
    static const QRegularExpression re(
        R"((?:^|[\s\[\(])()"
        R"(480p|576p|720p|1080[pi]|2160p|4k|uhd|hdr10?\+?|hdr|dv|dolby[\s.]?vision|sdr|)"
        R"(blu[\s-]?ray|bdrip|brrip|bdremux|remux|web[\s-]?dl|web[\s-]?rip|webrip|web|hdtv|hdrip|dvdrip|dvdscr|dvd|)"
        R"(x26[45]|h[\s.]?26[45]|hevc|avc|av1|xvid|divx|10bit|8bit|)"
        R"(aac(?:2[\s.]0)?|ac3|eac3|e-ac-3|dts(?:-hd)?|truehd|atmos|ddp?(?:5[\s.]1)?|flac|mp3|5[\s.]1|7[\s.]1|)"
        R"(proper|repack|extended|unrated|directors[\s.]cut|limited|internal|multi|dual[\s-]audio|subbed|dubbed|)"
        R"(amzn|nf|dsnp|hmax|atvp|hulu|imax|)"
        // Rips, voice-over and language tags common in (Russian) release names.
        R"(web[\s-]?dlrip|hdtvrip|tvrip|satrip|dvb|camrip|telesync|bdremux|rip|)"
        R"(mvo|dvo|avo|vo|dub|rus|eng|ukr|sub|subs|criterion|remastered|uncut|theatrical)"
        R"()(?=$|[\s\]\)\-]))",
        QRegularExpression::CaseInsensitiveOption);
    return re;
}

QString cleanTitle(QString t)
{
    static const QRegularExpression openBracket(R"([\[\(\{][^\]\)\}]*$)"); // unterminated bracket at end
    static const QRegularExpression spaces(R"(\s+)");
    t.replace(openBracket, " ");
    t.replace(spaces, " ");
    t = t.trimmed();
    static const QRegularExpression trailing(R"([\s\-–—:,]+$)");
    static const QRegularExpression leading(R"(^[\s\-–—:,]+)");
    t.remove(trailing);
    t.remove(leading);
    return t;
}

} // namespace

namespace FilenameParser {

bool isVideoFile(const QString &fileName)
{
    const int dot = fileName.lastIndexOf('.');
    return dot > 0 && videoExtensions().contains(fileName.mid(dot + 1).toLower());
}

bool isExtrasFolder(const QString &folderName)
{
    static const QRegularExpression re(
        R"(^(extras?|featurettes?|behind[\s._-]the[\s._-]scenes|deleted[\s._-]scenes|interviews?|scenes|shorts|trailers?|samples?|bonus|other|subs|subtitles)$)",
        QRegularExpression::CaseInsensitiveOption);
    return re.match(folderName.trimmed()).hasMatch();
}

int seasonFromFolder(const QString &folderName)
{
    static const QRegularExpression re(
        R"(^(?:season|series|staffel|saison|temporada|stagione|sezon|сезон)[\s._-]*(\d{1,3})$|^s(\d{1,3})$)",
        QRegularExpression::CaseInsensitiveOption);
    const QString n = folderName.trimmed();
    const auto m = re.match(n);
    if (m.hasMatch())
        return (m.captured(1).isEmpty() ? m.captured(2) : m.captured(1)).toInt();
    if (n.compare("specials", Qt::CaseInsensitive) == 0 || n.compare("extras", Qt::CaseInsensitive) == 0)
        return n.compare("specials", Qt::CaseInsensitive) == 0 ? 0 : -1;
    return -1;
}

QStringList alternateTitles(const QString &name)
{
    QStringList out;
    const QString s = stripExtension(name);
    // Top-level bracket groups (nested ones stay inside).
    int depth = 0, start = -1;
    for (int i = 0; i < s.size(); ++i) {
        const QChar c = s[i];
        if (c == '[' || c == '(') {
            if (depth++ == 0)
                start = i + 1;
        } else if ((c == ']' || c == ')') && depth > 0) {
            if (--depth == 0 && start > 0) {
                const ParsedName p = parse(s.mid(start, i - start));
                // Skip years, sizes and release tags.
                static const QRegularExpression word(R"(\p{L}{3})");
                if (p.title.size() >= 3 && p.title.contains(word))
                    out << p.title;
            }
        }
    }
    return out;
}

QString toCyrillic(const QString &latin)
{
    static const QRegularExpression plain(R"(^[A-Za-z' \-]+$)");
    if (!plain.match(latin).hasMatch() || latin.size() < 3)
        return {};
    // Longest sequences first.
    static const QList<QPair<QString, QString>> map = {
        {"shch", "щ"}, {"sch", "щ"},  {"yo", "ё"},   {"zh", "ж"}, {"kh", "х"}, {"ts", "ц"}, {"ch", "ч"},  {"sh", "ш"},
        {"iya", "ия"}, {"iye", "ие"}, {"iyu", "ию"}, {"yu", "ю"}, {"ya", "я"}, {"ye", "е"}, {"iy", "ий"}, {"yy", "ый"},
        {"'", "ь"},    {"a", "а"},    {"b", "б"},    {"v", "в"},  {"g", "г"},  {"d", "д"},  {"e", "е"},   {"z", "з"},
        {"i", "и"},    {"j", "й"},    {"k", "к"},    {"l", "л"},  {"m", "м"},  {"n", "н"},  {"o", "о"},   {"p", "п"},
        {"r", "р"},    {"s", "с"},    {"t", "т"},    {"u", "у"},  {"f", "ф"},  {"h", "х"},  {"c", "к"},   {"y", "ы"},
        {"w", "в"},    {"x", "кс"},   {"q", "к"},
    };
    QStringList words;
    for (const QString &word : latin.toLower().split(' ', Qt::SkipEmptyParts)) {
        QString w = word, out;
        // Second-person verbs: "ubivaesh" -> "убиваешь".
        if (w.endsWith("esh") || w.endsWith("ish"))
            w += "'";
        for (int i = 0; i < w.size();) {
            bool hit = false;
            for (const auto &[from, to] : map) {
                if (w.mid(i, from.size()) == from) {
                    out += to;
                    i += from.size();
                    hit = true;
                    break;
                }
            }
            if (!hit)
                out += w[i++];
        }
        words << out;
    }
    QString r = words.join(' ');
    if (!r.isEmpty())
        r[0] = r[0].toUpper();
    return r;
}

QString normalized(const QString &title)
{
    QString t = title.toLower();
    t.replace('&', " and ");
    static const QRegularExpression nonWord(R"([^\p{L}\p{N}]+)");
    static const QRegularExpression article(R"(^(the|a|an) )");
    t.replace(nonWord, " ");
    t.replace(article, "");
    return t.simplified();
}

namespace {

// The name without extension, leading [Group] tags and "_by.Releaser"
// credits, with dots and underscores as spaces.
QString separated(const QString &rawName)
{
    QString s = stripExtension(rawName);

    // Leading [Group] tags (common for anime releases).
    static const QRegularExpression leadingGroup(R"(^\s*\[[^\]]*\]\s*)");
    while (leadingGroup.match(s).hasMatch())
        s.remove(leadingGroup);

    // "_by.Releaser" / "_by_Releaser" credits at the end ("Trois.couleurs-Blanc_by.Atropos").
    static const QRegularExpression byGroup(R"(_by[._ ]\S+$)", QRegularExpression::CaseInsensitiveOption);
    s.remove(byGroup);

    // Dots and underscores are word separators unless the name already has spaces.
    if (!s.contains(' ') || s.count('.') > 2)
        s.replace('.', ' ');
    // A dot right before a year separates even in names with spaces ("Асфальтовые джунгли.1950").
    static const QRegularExpression dotYear(R"(\.(?=(?:19|20)\d{2}(?:\D|$)))");
    s.replace(dotYear, " ");
    s.replace('_', ' ');
    return s;
}

// A film's part number, or else the season and episode markers, into out;
// returns where the title ends because of them (s.size() if it doesn't).
int findParts(const QString &s, ParsedName &out)
{
    int cut = int(s.size());
    static const QRegularExpression sxe(R"((?:^|[\s\-\[\(])s(\d{1,3})[\s.\-]?e(\d{1,4})(?:[\s\-]?e?(\d{1,4}))?(?=$|[^\d]))",
                                        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression nxn(R"((?:^|[\s\-\[\(])(\d{1,2})x(\d{1,3})(?=$|[^\d]))",
                                        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression wordy(R"((?:^|[\s\-])season[\s.]*(\d{1,3})[\s.\-]*(?:episode|ep)[\s.]*(\d{1,4}))",
                                          QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression epOnly(R"((?:^|[\s\-\[])(?:episode|ep|e)[\s.]?(\d{1,4})(?=$|[^\d]))",
                                           QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression animeDash(R"(\s-\s(\d{1,4})(?:v\d)?(?=$|[\s\[\(]))");

    // A part of a movie split over files is never an episode marker. "CD2",
    // "Disc 2", "Pt.2" end the title; "Part 2" stays in it, since real titles
    // have it ("Deathly Hallows Part 1"; the folder name is tried too).
    static const QRegularExpression partRe(R"((?:^|[\s\-\[\(])(?:cd|dis[ck]|part|pt|часть)[\s.\-]?(\d{1,2})(?=$|[^\d]))",
                                           QRegularExpression::CaseInsensitiveOption);
    QRegularExpressionMatch m;
    if ((m = partRe.match(s)).hasMatch() && m.capturedStart(0) > 0) {
        out.part = m.captured(1).toInt();
        static const QRegularExpression partWord(R"(^[\s\-\[\(]?(?:part|часть))", QRegularExpression::CaseInsensitiveOption);
        if (!partWord.match(m.captured(0)).hasMatch())
            cut = qMin(cut, int(m.capturedStart(0)));
        return cut; // no episode markers on a movie part
    }
    if ((m = sxe.match(s)).hasMatch()) {
        out.season = m.captured(1).toInt();
        out.episode = m.captured(2).toInt();
        if (!m.captured(3).isEmpty() && m.captured(3).toInt() > out.episode)
            out.episodeEnd = m.captured(3).toInt();
    } else if ((m = wordy.match(s)).hasMatch()) {
        out.season = m.captured(1).toInt();
        out.episode = m.captured(2).toInt();
    } else if ((m = nxn.match(s)).hasMatch() && m.captured(1).toInt() > 0) {
        out.season = m.captured(1).toInt();
        out.episode = m.captured(2).toInt();
    } else if ((m = epOnly.match(s)).hasMatch()) {
        out.episode = m.captured(1).toInt();
    } else if ((m = animeDash.match(s)).hasMatch()) {
        out.episode = m.captured(1).toInt();
    } else {
        return cut;
    }
    return qMin(cut, int(m.capturedStart(0)));
}

// The release year into out; returns where it starts (-1: none).
int findYear(const QString &s, ParsedName &out)
{
    // Take the last plausible year that is not the very start of the name
    // (so "2001 A Space Odyssey 1968" → title "2001 A Space Odyssey", 1968).
    static const QRegularExpression yearRe(R"([\(\[\s\-]((?:19|20)\d{2})(?=$|[\)\]\s\-]))");
    // A range ("Collection 1964-1980") is a span, not a release year: the
    // title ends where it starts.
    static const QRegularExpression rangeRe(R"([\(\[\s]((?:19|20)\d{2})\s?[-–]\s?(?:19|20)\d{2}(?=$|[\)\]\s]))");
    const auto range = rangeRe.match(s);
    if (range.hasMatch() && range.capturedStart(0) > 0) {
        out.year = range.captured(1).toInt();
        return int(range.capturedStart(0));
    }
    int yearPos = -1;
    auto it = yearRe.globalMatch(s);
    while (it.hasNext()) {
        const auto ym = it.next();
        if (ym.capturedStart(1) == 0)
            continue;
        // A year after an episode marker is usually an air date; keep it but
        // don't let it move the cut point beyond the marker (see parse()).
        out.year = ym.captured(1).toInt();
        yearPos = int(ym.capturedStart(0));
    }
    return yearPos;
}

// Where release details end the title: scene tags, file sizes, a bracketed
// part. Sets out.release when the name looks like a release.
int releaseCut(const QString &s, ParsedName &out)
{
    int cut = int(s.size());
    const auto jm = junkRe().match(s);
    if (jm.hasMatch() && jm.capturedStart(0) > 0)
        cut = qMin(cut, int(jm.capturedStart(0)));
    out.release = jm.hasMatch() || out.year > 0;
    // File sizes ("1,46", "[2.18]", "1.46 Гб") end the title too.
    static const QRegularExpression sizeRe(R"((?:^|[\s\[\(])\d{1,2}[.,]\d{1,2}(?:\s?(?:gb|mb|гб|мб))?(?=$|[\s\]\)]))",
                                           QRegularExpression::CaseInsensitiveOption);
    if (const auto sm = sizeRe.match(s); sm.hasMatch() && sm.capturedStart(0) > 0)
        cut = qMin(cut, int(sm.capturedStart(0)));
    // A bracketed part after the title is an alternate title or a tag
    // ("Noroi [Проклятие (демона)]"); see alternateTitles().
    // Country tags such as "(US)" belong to the title.
    static const QRegularExpression openBracket(R"(\s[\[\(](?!(?:US|UK|AU|NZ|CA|IE)[\]\)]))");
    if (const auto bm = openBracket.match(s); bm.hasMatch() && bm.capturedStart(0) > 0)
        cut = qMin(cut, int(bm.capturedStart(0)));
    return cut;
}

// The title without trailing bracket groups ("Title [1080p]", "Title (Extended)").
QString withoutTrailingBrackets(QString title)
{
    static const QRegularExpression trailingBrackets(R"(\s*[\[\(](?!(?:US|UK|AU|NZ|CA|IE)[\]\)])[^\]\)]*[\]\)]\s*$)");
    while (trailingBrackets.match(title).hasMatch() && title.size() > 1) {
        const QString before = title;
        title.remove(trailingBrackets);
        if (title.trimmed().isEmpty())
            return before;
    }
    return title;
}

} // namespace

ParsedName parse(const QString &rawName)
{
    ParsedName out;
    const QString s = separated(rawName);
    int cut = findParts(s, out);
    const int yearPos = findYear(s, out);
    if (yearPos > 0 && !out.isEpisode())
        cut = qMin(cut, yearPos);
    cut = qMin(cut, releaseCut(s, out));
    out.title = cleanTitle(withoutTrailingBrackets(s.left(cut)));
    if (out.title.isEmpty())
        out.title = cleanTitle(s);
    return out;
}

} // namespace FilenameParser
