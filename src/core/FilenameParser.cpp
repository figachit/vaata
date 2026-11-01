#include "FilenameParser.h"

#include <QRegularExpression>
#include <QSet>

namespace {

const QSet<QString> &videoExtensions()
{
    static const QSet<QString> exts = {
        "mkv", "mp4", "m4v", "avi", "mov", "webm", "ts", "m2ts", "mts", "wmv",
        "flv", "mpg", "mpeg", "ogv", "vob", "divx", "3gp", "iso", "rmvb",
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
        R"(amzn|nf|dsnp|hmax|atvp|hulu|imax)"
        R"()(?=$|[\s\]\)\-]))",
        QRegularExpression::CaseInsensitiveOption);
    return re;
}

QString cleanTitle(QString t)
{
    t.replace(QRegularExpression(R"([\[\(\{][^\]\)\}]*$)"), " "); // unterminated bracket at end
    t.replace(QRegularExpression(R"(\s+)"), " ");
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

QString normalized(const QString &title)
{
    QString t = title.toLower();
    t.replace('&', " and ");
    t.replace(QRegularExpression(R"([^\p{L}\p{N}]+)"), " ");
    t.replace(QRegularExpression(R"(^(the|a|an) )"), "");
    return t.simplified();
}

ParsedName parse(const QString &rawName)
{
    ParsedName out;
    QString s = stripExtension(rawName);

    // Leading [Group] tags (common for anime releases).
    static const QRegularExpression leadingGroup(R"(^\s*\[[^\]]*\]\s*)");
    while (leadingGroup.match(s).hasMatch())
        s.remove(leadingGroup);

    // Dots and underscores are word separators unless the name already has spaces.
    if (!s.contains(' ') || s.count('.') > 2)
        s.replace('.', ' ');
    s.replace('_', ' ');

    int cut = s.size();

    // --- Episode markers -------------------------------------------------
    static const QRegularExpression sxe(
        R"((?:^|[\s\-\[\(])s(\d{1,3})[\s.\-]?e(\d{1,4})(?:[\s\-]?e?(\d{1,4}))?(?=$|[^\d]))",
        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression nxn(
        R"((?:^|[\s\-\[\(])(\d{1,2})x(\d{1,3})(?=$|[^\d]))", QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression wordy(
        R"((?:^|[\s\-])season[\s.]*(\d{1,3})[\s.\-]*(?:episode|ep)[\s.]*(\d{1,4}))",
        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression epOnly(
        R"((?:^|[\s\-\[])(?:episode|ep|e)[\s.]?(\d{1,4})(?=$|[^\d]))", QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression animeDash(R"(\s-\s(\d{1,4})(?:v\d)?(?=$|[\s\[\(]))");

    QRegularExpressionMatch m;
    if ((m = sxe.match(s)).hasMatch()) {
        out.season = m.captured(1).toInt();
        out.episode = m.captured(2).toInt();
        if (!m.captured(3).isEmpty() && m.captured(3).toInt() > out.episode)
            out.episodeEnd = m.captured(3).toInt();
        cut = qMin(cut, m.capturedStart(0));
    } else if ((m = wordy.match(s)).hasMatch()) {
        out.season = m.captured(1).toInt();
        out.episode = m.captured(2).toInt();
        cut = qMin(cut, m.capturedStart(0));
    } else if ((m = nxn.match(s)).hasMatch() && m.captured(1).toInt() > 0) {
        out.season = m.captured(1).toInt();
        out.episode = m.captured(2).toInt();
        cut = qMin(cut, m.capturedStart(0));
    } else if ((m = epOnly.match(s)).hasMatch()) {
        out.episode = m.captured(1).toInt();
        cut = qMin(cut, m.capturedStart(0));
    } else if ((m = animeDash.match(s)).hasMatch()) {
        out.episode = m.captured(1).toInt();
        cut = qMin(cut, m.capturedStart(0));
    }

    // --- Year ------------------------------------------------------------
    // Take the last plausible year that is not the very start of the name
    // (so "2001 A Space Odyssey 1968" → title "2001 A Space Odyssey", 1968).
    static const QRegularExpression yearRe(R"([\(\[\s\-]((?:19|20)\d{2})(?=$|[\)\]\s\-]))");
    // A range ("Collection 1964-1980") is a span, not a release year: the
    // title ends where it starts.
    static const QRegularExpression rangeRe(
        R"([\(\[\s]((?:19|20)\d{2})\s?[-–]\s?(?:19|20)\d{2}(?=$|[\)\]\s]))");
    auto it = yearRe.globalMatch(s);
    int yearPos = -1;
    const auto range = rangeRe.match(s);
    if (range.hasMatch() && range.capturedStart(0) > 0) {
        out.year = range.captured(1).toInt();
        yearPos = range.capturedStart(0);
        it = QRegularExpressionMatchIterator();
    }
    while (it.hasNext()) {
        const auto ym = it.next();
        if (ym.capturedStart(1) == 0)
            continue;
        // A year after an episode marker is usually an air date; keep it but
        // don't let it move the cut point beyond the marker.
        out.year = ym.captured(1).toInt();
        yearPos = ym.capturedStart(0);
    }
    if (yearPos > 0 && !out.isEpisode())
        cut = qMin(cut, yearPos);

    // --- Release junk ----------------------------------------------------
    const auto jm = junkRe().match(s);
    if (jm.hasMatch() && jm.capturedStart(0) > 0)
        cut = qMin(cut, jm.capturedStart(0));

    // Trailing bracket groups: "Title [1080p]" or "Title (Extended)".
    QString title = s.left(cut);
    static const QRegularExpression trailingBrackets(R"(\s*[\[\(][^\]\)]*[\]\)]\s*$)");
    while (trailingBrackets.match(title).hasMatch() && title.size() > 1) {
        const QString before = title;
        title.remove(trailingBrackets);
        if (title.trimmed().isEmpty()) {
            title = before;
            break;
        }
    }
    out.title = cleanTitle(title);
    if (out.title.isEmpty())
        out.title = cleanTitle(s);
    return out;
}

} // namespace FilenameParser
