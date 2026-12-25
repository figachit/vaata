#include "NfoReader.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <QStringList>
#include <QXmlStreamReader>

namespace {

const char *const kImageExts[] = {"jpg", "jpeg", "png", "webp"};

QString firstExisting(const QDir &dir, const QStringList &baseNames)
{
    for (const QString &b : baseNames)
        for (const char *ext : kImageExts) {
            const QString p = dir.filePath(b + "." + ext);
            if (QFileInfo::exists(p))
                return p;
        }
    return {};
}

QString baseOf(const QString &videoPath)
{
    return QFileInfo(videoPath).completeBaseName();
}

} // namespace

namespace NfoReader {

NfoData read(const QString &nfoPath)
{
    NfoData d;
    QFile f(nfoPath);
    if (nfoPath.isEmpty() || !f.open(QIODevice::ReadOnly)) // no .nfo is the usual case, not worth a warning
        return d;
    const QByteArray bytes = f.readAll();

    QXmlStreamReader xml(bytes);
    int depth = 0;
    QString uniqueIdType;
    QStringList genres;
    while (!xml.atEnd()) {
        const auto tok = xml.readNext();
        if (tok == QXmlStreamReader::StartElement) {
            ++depth;
            const auto name = xml.name();
            if (depth == 1) {
                d.valid = name == u"movie" || name == u"tvshow" || name == u"episodedetails";
                continue;
            }
            if (depth != 2)
                continue;
            if (name == u"uniqueid")
                uniqueIdType = xml.attributes().value("type").toString();
            const QString text
                = (name == u"ratings") ? QString() : xml.readElementText(QXmlStreamReader::SkipChildElements).trimmed();
            if (name != u"ratings")
                --depth; // readElementText consumed the end element
            if (name == u"title")
                d.title = text.simplified(); // a hand-edited line break would show as one
            else if (name == u"year")
                d.year = text.left(4).toInt();
            else if (name == u"premiered" || name == u"aired") {
                if (!d.year)
                    d.year = text.left(4).toInt();
            } else if (name == u"plot")
                d.plot = text;
            else if (name == u"outline") {
                if (d.plot.isEmpty())
                    d.plot = text;
            } else if (name == u"runtime")
                d.runtime = text.toInt();
            else if (name == u"tmdbid")
                d.tmdbId = text.toInt();
            else if (name == u"imdbid" || name == u"id") {
                if (text.startsWith("tt"))
                    d.imdbId = text;
            } else if (name == u"uniqueid") {
                if (uniqueIdType == "tmdb")
                    d.tmdbId = text.toInt();
                else if (uniqueIdType == "imdb")
                    d.imdbId = text;
            } else if (name == u"rating")
                d.rating = text.toDouble();
            else if (name == u"genre")
                genres << text;
        } else if (tok == QXmlStreamReader::EndElement) {
            --depth;
        }
    }
    d.genres = genres.join(", ");

    // Some .nfo files are just a URL (e.g. "https://www.themoviedb.org/movie/603").
    if (!d.valid) {
        static const QRegularExpression tmdbUrl(R"(themoviedb\.org/(?:movie|tv)/(\d+))");
        static const QRegularExpression imdbUrl(R"(imdb\.com/title/(tt\d+))");
        const QString s = QString::fromUtf8(bytes);
        if (auto m = tmdbUrl.match(s); m.hasMatch()) {
            d.tmdbId = m.captured(1).toInt();
            d.valid = true;
        }
        if (auto m = imdbUrl.match(s); m.hasMatch()) {
            d.imdbId = m.captured(1);
            d.valid = true;
        }
    }
    return d;
}

QString findMovieNfo(const QString &videoPath)
{
    const QFileInfo fi(videoPath);
    if (fi.isDir()) {
        const QString p = QDir(videoPath).filePath("movie.nfo");
        return QFileInfo::exists(p) ? p : QString();
    }
    const QDir dir = fi.absoluteDir();
    for (const QString &c : {baseOf(videoPath) + ".nfo", QStringLiteral("movie.nfo")}) {
        const QString p = dir.filePath(c);
        if (QFileInfo::exists(p))
            return p;
    }
    return {};
}

QString findShowNfo(const QString &showDir)
{
    if (showDir.isEmpty())
        return {};
    const QString p = QDir(showDir).filePath("tvshow.nfo");
    return QFileInfo::exists(p) ? p : QString();
}

QString findEpisodeNfo(const QString &videoPath)
{
    const QString p = QFileInfo(videoPath).absoluteDir().filePath(baseOf(videoPath) + ".nfo");
    return QFileInfo::exists(p) ? p : QString();
}

QString findPoster(const QString &path, bool isDir)
{
    if (path.isEmpty())
        return {};
    if (isDir)
        return firstExisting(QDir(path), {"poster", "folder", "cover"});
    const QFileInfo fi(path);
    const QString b = baseOf(path);
    return firstExisting(fi.absoluteDir(), {b + "-poster", b, "poster", "folder", "cover"});
}

QString findFanart(const QString &path, bool isDir)
{
    if (path.isEmpty())
        return {};
    if (isDir)
        return firstExisting(QDir(path), {"fanart", "backdrop", "background"});
    const QFileInfo fi(path);
    const QString b = baseOf(path);
    return firstExisting(fi.absoluteDir(), {b + "-fanart", "fanart", "backdrop", "background"});
}

QString findThumb(const QString &videoPath)
{
    const QFileInfo fi(videoPath);
    const QString b = baseOf(videoPath);
    return firstExisting(fi.absoluteDir(), {b + "-thumb", b});
}

} // namespace NfoReader
