#include "FilenameParser.h"

#include <QCoreApplication>
#include <QDate>
#include <QMap>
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
    // Subtitle and .nfo extensions never get here, so any other dot is part of the name ("Mr. Robot").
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

// Tags that are also words of real titles ("Charlotte's Web", "The Darjeeling Limited").
const QRegularExpression &wordTagRe()
{
    static const QRegularExpression re(
        R"((?:^|[\s\[\(])(?:web|dvd|rip|sdr|dv|nf|imax|atmos|proper|extended|unrated|limited|internal|multi|dual[\s-]audio|subbed|dubbed|)"
        R"(vo|avo|dub|rus|eng|sub|subs|criterion|uncut|theatrical)(?=$|[\s\]\)\-]))",
        QRegularExpression::CaseInsensitiveOption);
    return re;
}

QString cleanTitle(QString t)
{
    // Unterminated bracket at the end.
    static const QRegularExpression openBracket(R"([\[\(\{][^\]\)\}]*$)");
    static const QRegularExpression spaces(R"(\s+)");
    t.replace(openBracket, " ");
    t.replace(spaces, " ");
    t = t.trimmed();
    static const QRegularExpression trailing(R"([\s\-\x{2013}\x{2014}:,]+$)");
    static const QRegularExpression leading(R"(^[\s\-\x{2013}\x{2014}:,]+)");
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

QString kindOfFolder(const QString &folderName)
{
    static const QRegularExpression movies(R"(^(?:(?:my|all)[\s._\-])?(?:movies|films|фильмы|кинофильмы|фільми|кінофільми)$)",
                                           QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression tv(
        R"(^(?:(?:my|all)[\s._\-])?(?:tv|(?:tv[\s._\-]?)?(?:shows|series)|сериалы|телесериалы|серіали|телесеріали)$)",
        QRegularExpression::CaseInsensitiveOption);
    const QString name = folderName.trimmed();
    if (movies.match(name).hasMatch())
        return QStringLiteral("movies");
    return tv.match(name).hasMatch() ? QStringLiteral("tv") : QString();
}

bool isBonusClip(const QString &fileName, const QStringList &videosBeside, bool ownFolder)
{
    const QString name = stripExtension(fileName);
    static const QRegularExpression trailer(R"([^\s]-trailer\d?$)", QRegularExpression::CaseInsensitiveOption);
    if (trailer.match(name).hasMatch())
        return true;
    static const QRegularExpression plain(R"(^(?:movie-)?trailer\d?$)", QRegularExpression::CaseInsensitiveOption);
    if (plain.match(name).hasMatch())
        return ownFolder && videosBeside.size() > 1;
    // These words end real titles too ("The-Big-Short"), so the title in front must be another video's.
    static const QRegularExpression clip(
        R"(^(.+?)(?:[\s._\-]+trailer|-(?:behindthescenes|deleted(?:scene)?|featurette|interview|scene|short|clip|extra|other))\d?$)",
        QRegularExpression::CaseInsensitiveOption);
    const auto m = clip.match(name);
    if (!m.hasMatch())
        return false;
    const QString title = normalized(parse(m.captured(1)).title);
    for (const QString &other : videosBeside)
        if (other != fileName && normalized(parse(other).title) == title)
            return true;
    return false;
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
    // "Heat.Extended.1995": the words before the year may be tags after all.
    if (const ParsedName p = parse(name); p.year > 0 && !p.isEpisode())
        if (const auto m = wordTagRe().match(p.title); m.hasMatch() && m.capturedStart(0) > 0)
            out << cleanTitle(p.title.left(m.capturedStart(0)));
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

// The name without extension, [Group] tags and "_by.Releaser" credits. Dots and underscores become spaces.
QString separated(const QString &rawName)
{
    QString s = stripExtension(rawName);

    // Leading [Group] tags (common for anime releases).
    static const QRegularExpression leadingGroup(R"(^\s*\[[^\]]*\]\s*)");
    while (leadingGroup.match(s).hasMatch())
        s.remove(leadingGroup);

    // "www.site.com - Heat", "YTS.MX - Heat". A year alone after it means the site is the title ("Startup.com - 2001").
    static const QRegularExpression site(
        R"(^[\s\-]*(?:www\.\S+|[\w\-]+\.(?:com|org|net|mx|info))\s+-\s+(?!(?:19|20)\d{2}\s*(?:\.\w+)?$))",
        QRegularExpression::CaseInsensitiveOption);
    s.remove(site);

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

// The last episode of a file with several, from what follows the first one's number: "E02E03", "-E03", "-03", "-1x03",
// "x03" (after 1x02). Not "-720p", "-x264" or a date. -1: just the one.
int lastEpisode(const QString &s, qsizetype pos, int first, bool nxn)
{
    static const QRegularExpression next(
        R"((?:[\s\-+&]{0,3}(?:s\d{1,3})?e|-(?:\d{1,2}x)?|(x))(\d{1,3})(?!\d)(?!(?![esx]\d)\p{L}))",
        QRegularExpression::CaseInsensitiveOption);
    int last = first;
    while (true) {
        const auto m = next.match(s, pos, QRegularExpression::NormalMatch, QRegularExpression::AnchorAtOffsetMatchOption);
        if (!m.hasMatch() || m.captured(2).toInt() <= last || (!m.captured(1).isEmpty() && !nxn))
            break;
        last = m.captured(2).toInt();
        pos = m.capturedEnd(0);
    }
    return last > first ? last : -1;
}

// Part number or season and episode markers go to out. Returns where the title ends (s.size() if none).
int findParts(const QString &s, bool movie, ParsedName &out)
{
    int cut = int(s.size());
    static const QRegularExpression sxe(R"((?:^|[\s\-\[\(])s(\d{1,3})[\s.\-]{0,3}x?e(\d{1,4})(?!\d)(?:([a-d])(?![\p{L}\d]))?)",
                                        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression nxn(R"((?:^|[\s\-\[\(])(\d{1,2})x(\d{1,3})(?!\d)(?:([a-d])(?![\p{L}\d]))?)",
                                        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression wordy(R"((?:^|[\s\-])season[\s.]*(\d{1,3})[\s.\-]*(?:episode|ep)[\s.]*(\d{1,4}))",
                                          QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression epOnly(R"((?:^|[\s\-\[])(?:episode|ep|e)[\s.]?(\d{1,4})(?=$|[^\d]))",
                                           QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression animeDash(R"(\s-\s(?!(?:19|20)\d{2}(?:$|[\s\[\(]))(\d{1,4})(?:v\d)?(?=$|[\s\[\(]))");

    // A movie part is never an episode marker. "CD2", "Disc 2", "Pt.2" end the title. "Part 2" stays, since real titles have it ("Deathly Hallows Part 1").
    static const QRegularExpression partRe(R"((?:^|[\s\-\[\(])(?:cd|dis[ck]|part|pt|часть)[\s.\-]?(\d{1,2})(?=$|[^\d]))",
                                           QRegularExpression::CaseInsensitiveOption);
    QRegularExpressionMatch m;
    const auto numbered = [&](bool nxnStyle) {
        out.season = m.captured(1).toInt();
        out.episode = m.captured(2).toInt();
        if (const QString half = m.captured(3).toLower(); !half.isEmpty())
            out.episodePart = half.at(0).unicode() - 'a' + 1;
        else
            out.episodeEnd = lastEpisode(s, m.capturedEnd(0), out.episode, nxnStyle);
    };
    // "Show.S02E05.The.End.Part.2" is an episode all the same.
    if (!sxe.match(s).hasMatch() && (m = partRe.match(s)).hasMatch() && m.capturedStart(0) > 0) {
        out.part = m.captured(1).toInt();
        static const QRegularExpression partWord(R"(^[\s\-\[\(]?(?:part|часть))", QRegularExpression::CaseInsensitiveOption);
        if (!partWord.match(m.captured(0)).hasMatch())
            cut = qMin(cut, int(m.capturedStart(0)));
        return cut;
    }
    if ((m = sxe.match(s)).hasMatch()) {
        numbered(false);
    } else if ((m = wordy.match(s)).hasMatch()) {
        out.season = m.captured(1).toInt();
        out.episode = m.captured(2).toInt();
    } else if ((m = nxn.match(s)).hasMatch() && m.captured(1).toInt() > 0) {
        numbered(true);
    } else if (!movie && (m = epOnly.match(s)).hasMatch()) {
        out.episode = m.captured(1).toInt();
    } else if (!movie && (m = animeDash.match(s)).hasMatch()) {
        out.episode = m.captured(1).toInt();
    } else {
        return cut;
    }
    return qMin(cut, int(m.capturedStart(0)));
}

// The release year into out; returns where it starts (-1: none).
int findYear(const QString &s, ParsedName &out)
{
    // The last plausible year that is not the start of the name ("2001 A Space Odyssey 1968" → title "2001 A Space Odyssey", 1968).
    static const QRegularExpression yearRe(R"([\(\[\s\-]((?:19|20)\d{2})(?=$|[\)\]\s\-]))");
    // A range ("Collection 1964-1980") is a span, not a release year: the
    // title ends where it starts.
    static const QRegularExpression rangeRe(R"([\(\[\s]((?:19|20)\d{2})\s?[-–]\s?(?:19|20)\d{2}(?=$|[\)\]\s]))");
    const auto range = rangeRe.match(s);
    if (range.hasMatch() && range.capturedStart(0) > 0) {
        out.year = range.captured(1).toInt();
        return int(range.capturedStart(0));
    }
    // A full date ("Birthday 2023-05-14", "14.05.2023") says when a video was taken, not which film it is: it stays in the title.
    static const QRegularExpression dateRe(R"((?<!\d)(?:(?:19|20)\d{2}([-\s])(?:0[1-9]|1[0-2])\1(?:0[1-9]|[12]\d|3[01]))"
                                           R"(|(?:0[1-9]|[12]\d|3[01])([-\s])(?:0[1-9]|[12]\d|3[01])\2(?:19|20)\d{2})(?!\d))");
    const auto date = dateRe.match(s);
    int yearPos = -1;
    auto it = yearRe.globalMatch(s);
    while (it.hasNext()) {
        const auto ym = it.next();
        if (ym.capturedStart(1) == 0
            || (date.hasMatch() && ym.capturedStart(1) >= date.capturedStart(0) && ym.capturedEnd(1) <= date.capturedEnd(0)))
            continue;
        // "Blade.Runner.2049" is not from 2049.
        if (ym.captured(1).toInt() > QDate::currentDate().year() + 1)
            continue;
        // A year after an episode marker is usually an air date. Keep it, but do not let it move the cut past the marker.
        out.year = ym.captured(1).toInt();
        yearPos = int(ym.capturedStart(0));
    }
    return yearPos;
}

// Where release details end the title: scene tags, file sizes, a bracketed
// part. Sets out.release when the name looks like a release.
int releaseCut(const QString &s, int yearPos, ParsedName &out)
{
    int cut = int(s.size());
    auto tags = junkRe().globalMatch(s);
    out.release = tags.hasNext() || out.year > 0;
    while (tags.hasNext()) {
        const auto tag = tags.next();
        // Release tags follow the year. Before it, a word that can be one is the title's (see alternateTitles()).
        const bool word = tag.capturedStart(0) < yearPos && !out.isEpisode() && wordTagRe().match(tag.captured(0)).hasMatch();
        if (tag.capturedStart(0) > 0 && !word) {
            cut = qMin(cut, int(tag.capturedStart(0)));
            break;
        }
    }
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

ParsedName parse(const QString &rawName, bool movie)
{
    ParsedName out;
    const QString s = separated(rawName);
    int cut = findParts(s, movie, out);
    const int yearPos = findYear(s, out);
    if (yearPos > 0 && !out.isEpisode())
        cut = qMin(cut, yearPos);
    cut = qMin(cut, releaseCut(s, yearPos, out));
    out.title = cleanTitle(withoutTrailingBrackets(s.left(cut)));
    if (out.title.isEmpty())
        out.title = cleanTitle(s);
    // "Alien - 1": the first film of a series doesn't have the number in its title.
    static const QRegularExpression first(R"((?<=\S)\s+-\s+0*1$)");
    if (movie)
        out.title.remove(first);
    return out;
}

QString edition(const QString &fileName, const QString &folderName)
{
    static const QRegularExpression plex(R"(\{edition-([^\}]+)\})", QRegularExpression::CaseInsensitiveOption);
    static const QList<QPair<QRegularExpression, const char *>> cuts = [] {
        QList<QPair<QRegularExpression, const char *>> out;
        for (const auto &[pattern, name] :
             {std::pair{R"(extended)", QT_TRANSLATE_NOOP("FilenameParser", "Extended")},
              std::pair{R"(director['\x{2019}]?s[\s]cut)", QT_TRANSLATE_NOOP("FilenameParser", "Director's Cut")},
              std::pair{R"(final\scut)", QT_TRANSLATE_NOOP("FilenameParser", "Final Cut")},
              std::pair{R"(theatrical)", QT_TRANSLATE_NOOP("FilenameParser", "Theatrical")},
              std::pair{R"(unrated)", QT_TRANSLATE_NOOP("FilenameParser", "Unrated")},
              std::pair{R"(uncut)", QT_TRANSLATE_NOOP("FilenameParser", "Uncut")},
              std::pair{R"(special\sedition)", QT_TRANSLATE_NOOP("FilenameParser", "Special Edition")},
              std::pair{R"(remastered)", QT_TRANSLATE_NOOP("FilenameParser", "Remastered")},
              std::pair{R"(imax)", QT_TRANSLATE_NOOP("FilenameParser", "IMAX")}})
            out.append(
                {QRegularExpression(QStringLiteral(R"((?<![\p{L}\p{N}])(?:%1)(?![\p{L}\p{N}]))").arg(QLatin1String(pattern)),
                                    QRegularExpression::CaseInsensitiveOption),
                 name});
        return out;
    }();
    for (const QString &name : {fileName, folderName}) {
        if (const auto m = plex.match(name); m.hasMatch())
            return m.captured(1).trimmed();
        // What follows the title: the year ends it, else what the parser took for it.
        const QString s = separated(name);
        const ParsedName p = parse(name, true);
        const QString last = p.year > 0 ? QString::number(p.year) : p.title;
        const qsizetype at = last.isEmpty() ? -1 : p.year > 0 ? s.lastIndexOf(last) : s.indexOf(last, 0, Qt::CaseInsensitive);
        if (at < 0)
            continue;
        QMap<qsizetype, QString> found; // in the order of the name
        for (const auto &[re, cut] : cuts)
            if (const auto m = re.match(s, at + last.size()); m.hasMatch())
                found.insert(m.capturedStart(), QCoreApplication::translate("FilenameParser", cut));
        if (!found.isEmpty())
            return QStringList(found.cbegin(), found.cend()).join(QLatin1Char(' '));
    }
    return {};
}

} // namespace FilenameParser
