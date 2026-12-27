#include "DiscInfo.h"

#include "FilenameParser.h"
#include "MediaProbe.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QRegularExpression>
#include <QXmlStreamReader>
#include <algorithm>

namespace DiscInfo {

namespace {
// Number 0 is the set's menu.
const QRegularExpression &vobRe()
{
    static const QRegularExpression re(R"(^VTS_(\d\d)_(\d)\.VOB$)", QRegularExpression::CaseInsensitiveOption);
    return re;
}

QString volumeLabel(const QString &iso)
{
    // ISO 9660: sector 16, the name at byte 40. UDF-only images have none.
    constexpr qint64 kDescriptor = 16 * 2048;
    QFile f(iso);
    if (!f.open(QIODevice::ReadOnly) || !f.seek(kDescriptor))
        return {};
    const QByteArray d = f.read(72);
    if (d.size() < 72 || d.at(0) != 1 || d.mid(1, 5) != "CD001")
        return {};
    return QString::fromLatin1(d.mid(40, 32)).remove(QChar(0)).trimmed();
}

QString blurayTitle(const QString &dir)
{
    const QDir meta(QDir(dir).filePath("BDMV/META/DL"));
    QStringList files = meta.entryList({"bdmt_*.xml"}, QDir::Files, QDir::Name);
    if (files.isEmpty())
        return {};
    const qsizetype english = files.indexOf("bdmt_eng.xml", 0, Qt::CaseInsensitive);
    QFile f(meta.filePath(files.at(qMax(qsizetype(0), english))));
    if (!f.open(QIODevice::ReadOnly))
        return {};
    QXmlStreamReader xml(&f);
    while (!xml.atEnd())
        if (xml.readNext() == QXmlStreamReader::StartElement && xml.name() == QLatin1String("name"))
            return xml.readElementText(QXmlStreamReader::IncludeChildElements).trimmed();
    return {};
}
} // namespace

bool isGenericName(const QString &name)
{
    static const QRegularExpression re(
        R"(^(?:(?:my )?dvd(?: ?(?:video|volume|rom))?|video ts|bdmv|bd|blu ?ray|dis[ck]|cd ?(?:rom)?|new folder|new|untitled)"
        R"(|no name|undefined|unknown|(?:logical )?volume(?: id)?|video|movie|film|image|iso) ?\d?$)",
        QRegularExpression::CaseInsensitiveOption);
    QString s = name;
    static const QRegularExpression separators(R"([\s_.\-]+)");
    s.replace(separators, QStringLiteral(" "));
    s = s.trimmed();
    return s.isEmpty() || re.match(s).hasMatch();
}

QString titleFromLabel(const QString &label)
{
    QString s = label;
    s.replace(QLatin1Char('_'), QLatin1Char(' '));
    s = s.simplified();
    static const QRegularExpression tail(
        R"(\s(?:16 ?x ?9|4 ?x ?3|ws|fs|pal|ntsc|r[1-6]|d\d|dvd ?\d?|dis[ck] ?\d?|side ?[ab\d])$)",
        QRegularExpression::CaseInsensitiveOption);
    for (auto m = tail.match(s); m.hasMatch(); m = tail.match(s))
        s.truncate(m.capturedStart(0));
    return isGenericName(s) ? QString() : s;
}

QString title(const QString &path)
{
    if (QFileInfo(path).isDir())
        return titleFromLabel(blurayTitle(path));
    if (path.endsWith(QLatin1String(".iso"), Qt::CaseInsensitive))
        return titleFromLabel(volumeLabel(path));
    return {};
}

bool isLooseDvd(const QStringList &videoNames)
{
    bool film = false;
    for (const QString &name : videoNames) {
        const auto m = vobRe().match(name);
        if (!m.hasMatch() && name.compare(QLatin1String("VIDEO_TS.VOB"), Qt::CaseInsensitive) != 0)
            return false;
        film |= m.hasMatch() && m.captured(2) != QLatin1String("0");
    }
    return film;
}

CdFolder cdFolder(const QString &folderName)
{
    static const QRegularExpression re(R"(^(?:(.*)[\s._\-(\[])?(?:cd|dvd|dis[ck])[\s._\-]*(\d{1,2})[)\]]?$)",
                                       QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression plainPart(R"(^(?:part|pt)[\s._\-]*(\d)$)", QRegularExpression::CaseInsensitiveOption);
    if (const auto m = re.match(folderName); m.hasMatch())
        return {m.captured(2).toInt(), m.captured(1)};
    return {plainPart.match(folderName).captured(1).toInt(), {}};
}

QString filmFolder(const QString &filePath)
{
    const QString dir = QFileInfo(filePath).absolutePath();
    return cdFolder(QFileInfo(dir).fileName()).part > 0 ? QFileInfo(dir).absolutePath() : dir;
}

QString playPath(const QString &path)
{
    const QDir folder(path);
    if (!QFileInfo(path).isDir() || folder.exists("BDMV"))
        return path;
    const QDir dir(folder.exists("VIDEO_TS") ? folder.filePath("VIDEO_TS") : path);
    if (!dir.entryList({"VIDEO_TS.IFO"}, QDir::Files).isEmpty())
        return path; // mpv reads the disc by its index
    QHash<QString, qint64> sizes;
    QHash<QString, QStringList> files;
    for (const QFileInfo &fi : dir.entryInfoList({"*.VOB"}, QDir::Files, QDir::Name | QDir::IgnoreCase)) {
        const auto m = vobRe().match(fi.fileName());
        if (!m.hasMatch() || m.captured(2) == QLatin1String("0"))
            continue;
        sizes[m.captured(1)] += fi.size();
        files[m.captured(1)].append(fi.absoluteFilePath());
    }
    if (files.isEmpty())
        return path;
    QStringList sets = files.keys();
    std::sort(sets.begin(), sets.end());
    const QStringList film = files.value(
        *std::max_element(sets.cbegin(), sets.cend(), [&](const QString &a, const QString &b) { return sizes[a] < sizes[b]; }));
    // Joined byte for byte. FFmpeg has no way to write a | in a name.
    if (film.size() == 1 || film.first().contains(QLatin1Char('|')))
        return film.first();
    return QStringLiteral("lavf://concat:") + film.join(QLatin1Char('|'));
}

bool mayOpenLinks(const QString &url)
{
    if (!QFileInfo(url).isFile())
        return true;
    // A disc image starts with zeros, a list of links with text.
    QFile f(url);
    return isDisc(url) && f.open(QIODevice::ReadOnly) && f.read(16) == QByteArray(16, 0);
}

bool isDisc(const QString &url)
{
    if (url.contains(QLatin1String("://")))
        return false;
    const QString kind = QFileInfo(url).suffix().toLower();
    return kind == QLatin1String("iso") || kind == QLatin1String("img") || QFileInfo(url).isDir();
}

SideFiles filesBeside(const QString &disc, const SideKinds &kinds)
{
    // No stricter than mpv's own match: what is missed here opens unchecked.
    const auto plain = [](const QString &name) { return name.normalized(QString::NormalizationForm_C).toCaseFolded(); };
    const QFileInfo film(disc);
    const QString stem = plain(film.completeBaseName().trimmed());
    SideFiles out;
    for (const QString &folder : QStringList{QStringLiteral(".")} + kinds.folders) {
        const QDir dir(film.absoluteDir().filePath(folder));
        const QFileInfoList files = dir.entryInfoList(QDir::Files | QDir::Hidden, QDir::Name);
        for (const QFileInfo &f : files) {
            const QString kind = f.suffix().toLower();
            const bool subtitle = kinds.subtitles.contains(kind);
            if ((!subtitle && !kinds.audio.contains(kind)) || !plain(f.fileName()).contains(stem))
                continue;
            // The pictures of an .idx, which mpv opens with it.
            if (kind == QLatin1String("sub") && QFileInfo::exists(dir.filePath(f.completeBaseName() + ".idx")))
                continue;
            const QString path = QDir::cleanPath(f.absoluteFilePath());
            if (MediaProbe::tracks(path).isEmpty())
                out.refused = true;
            else
                (subtitle ? out.subtitles : out.audio).append(path);
        }
    }
    return out;
}

} // namespace DiscInfo
