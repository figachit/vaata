#include "Scanner.h"
#include "FilenameParser.h"

#include <QDir>
#include <QFileInfo>
#include <QRegularExpression>
#include <QSet>

namespace {

constexpr int kMaxDepth = 8;
constexpr qint64 kSampleMaxSize = 300LL * 1024 * 1024;

bool isSample(const QFileInfo &fi)
{
    static const QRegularExpression re(R"((^|[\s._\-\[\(])sample([\s._\-\]\)]|$))", QRegularExpression::CaseInsensitiveOption);
    return fi.size() < kSampleMaxSize && re.match(fi.completeBaseName()).hasMatch();
}

// "Breaking.Bad.S01.1080p.WEB" or "Show Name Season 2 Complete" style folders.
int seasonPackNumber(const QString &folder)
{
    static const QRegularExpression re(R"((?:^|[\s._\-\[])(?:s|season[\s._]?)(\d{1,2})(?:$|[\s._\-\]])(?!.*\be\d))",
                                       QRegularExpression::CaseInsensitiveOption);
    const auto m = re.match(folder);
    return m.hasMatch() ? m.captured(1).toInt() : -1;
}

QString stripSeasonPack(const QString &folder)
{
    static const QRegularExpression re(R"([\s._\-\[](?:s|season[\s._]?)\d{1,2}(?:$|[\s._\-\]]).*$)",
                                       QRegularExpression::CaseInsensitiveOption);
    QString s = folder;
    s.remove(re);
    return s;
}

const QRegularExpression &numberPrefixRe()
{
    // 1-3 digits then a separator (or nothing): "001_", "02 - ", "3.".
    // Four digits are left alone so "1917.mkv" or "2001 A Space Odyssey" stay movies.
    static const QRegularExpression re(R"(^\s*(\d{1,3})(?:[\s._\-]+|$))");
    return re;
}

// file name -> episode number, when most videos in the folder start with
// distinct numbers. Empty when the folder doesn't look like a collection.
QHash<QString, int> numberedCollection(const QFileInfoList &files)
{
    constexpr int kMinFiles = 3;
    QHash<QString, int> out;
    if (files.size() < kMinFiles)
        return out;
    QSet<int> seen;
    for (const QFileInfo &fi : files) {
        const auto m = numberPrefixRe().match(fi.completeBaseName());
        if (!m.hasMatch())
            continue;
        const int n = m.captured(1).toInt();
        if (seen.contains(n))
            return {}; // repeated numbers: not an episode sequence
        seen.insert(n);
        out.insert(fi.fileName(), n);
    }
    if (out.size() < kMinFiles || out.size() * 5 < files.size() * 4) // at least 80%
        return {};
    return out;
}

// Files that are parts of one movie rather than episodes: "Title - 1.mkv",
// "Title - 2.mkv" (or just "1.avi", "2.avi" in "Title (2004)/"), 2 to 4
// files numbered 1..n, all with the same title, and a year in the names or
// the folder (episodes rarely have one). They stay separate movies. Files
// with an explicit part token ("CD2", "Part 2") are handled by the parser.
QHash<QString, int> movieParts(const QFileInfoList &files, const QString &folderName)
{
    const ParsedName folder = FilenameParser::parse(folderName);
    QHash<QString, QList<QPair<QString, int>>> groups; // title -> (file, number)
    bool year = folder.year > 0;
    for (const QFileInfo &fi : files) {
        ParsedName p = FilenameParser::parse(fi.fileName());
        if (p.part > 0 || p.season >= 0)
            continue;
        int n = p.episode;
        QString title = FilenameParser::normalized(p.title);
        if (n < 0) {
            // A bare number: "1.avi".
            static const QRegularExpression bare(R"(^\s*(\d)\s*$)");
            const auto m = bare.match(fi.completeBaseName());
            if (!m.hasMatch())
                continue;
            n = m.captured(1).toInt();
            title = QStringLiteral("#");
        }
        year |= p.year > 0;
        groups[title].append({fi.fileName(), n});
    }
    QHash<QString, int> out; // file -> part number
    if (!year)
        return out;
    for (auto it = groups.cbegin(); it != groups.cend(); ++it) {
        const auto &g = it.value();
        if (g.size() < 2 || g.size() > 4)
            continue;
        QSet<int> numbers;
        for (const auto &f : g)
            numbers.insert(f.second);
        bool oneToN = numbers.size() == g.size();
        for (int i = 1; oneToN && i <= int(g.size()); ++i)
            oneToN = numbers.contains(i);
        if (oneToN)
            for (const auto &f : g)
                out.insert(f.first, f.second);
    }
    return out;
}

struct Walker {
    LibraryRoot root;
    QString rootPath;
    QList<ScanEntry> out;

    bool isRoot(const QString &dir) const { return QDir::cleanPath(dir) == rootPath; }
    bool isExcluded(const QString &path) const { return root.excluded.contains(QDir::cleanPath(path)); }

    void addMovie(const QFileInfo &fi, qint64 size, const QString &displayPath, int part = 0)
    {
        ScanEntry e;
        e.kind = ScanEntry::Movie;
        e.path = displayPath;
        e.size = size;
        e.mtime = fi.lastModified().toSecsSinceEpoch();
        ParsedName p = FilenameParser::parse(fi.fileName());
        const QString parentDir = fi.absolutePath();
        if (!isRoot(parentDir) && !fi.isDir()) {
            const ParsedName folder = FilenameParser::parse(QFileInfo(parentDir).fileName());
            // Folder names are usually cleaner ("Heat (1995)/heat.1080p.mkv").
            if (folder.year > 0 && (p.year == 0 || p.year == folder.year)) {
                p.title = folder.title;
                p.year = folder.year;
            }
        }
        e.title = p.title;
        e.year = p.year;
        e.part = part > 0 ? part : p.part;
        out.append(e);
    }

    void addEpisode(const QFileInfo &fi, const ParsedName &p, int folderSeason, const QString &title = QString())
    {
        ScanEntry e;
        e.kind = ScanEntry::Episode;
        e.path = fi.absoluteFilePath();
        e.size = fi.size();
        e.mtime = fi.lastModified().toSecsSinceEpoch();
        e.episode = p.episode; // -1 = no number; numbered after the walk
        e.episodeEnd = p.episodeEnd;
        e.season = p.season >= 0 ? p.season : (folderSeason >= 0 ? folderSeason : 1);

        // Find the show folder: climb out of "Season N" and season-pack folders.
        QDir dir(fi.absolutePath());
        QString showDir;
        QString packTitle;
        while (!isRoot(dir.absolutePath())) {
            const QString name = dir.dirName();
            const int s = FilenameParser::seasonFromFolder(name);
            const int pack = s < 0 ? seasonPackNumber(name) : -1;
            if (s < 0 && pack < 0) {
                showDir = dir.absolutePath();
                break;
            }
            if (pack >= 0 && packTitle.isEmpty())
                packTitle = stripSeasonPack(name);
            if (!dir.cdUp())
                break;
        }

        if (!showDir.isEmpty()) {
            const ParsedName sp = FilenameParser::parse(QFileInfo(showDir).fileName());
            e.showDir = showDir;
            e.showKey = showDir;
            e.showTitle = sp.title;
            e.showYear = sp.year;
        } else if (!packTitle.isEmpty()) {
            const ParsedName sp = FilenameParser::parse(packTitle);
            e.showKey = rootPath + "#" + FilenameParser::normalized(sp.title);
            e.showTitle = sp.title;
            e.showYear = sp.year;
        } else {
            e.showTitle = p.title;
            e.showKey = rootPath + "#" + FilenameParser::normalized(p.title);
        }
        // Episode title guess: anything after the SxxEyy marker is release junk
        // most of the time, so leave it empty and let metadata fill it.
        // Numbered collections ("001_The.Pink.Phink.avi") pass a real title.
        e.title = title;
        out.append(e);
    }

    void walk(const QString &dirPath, int depth)
    {
        if (depth > kMaxDepth)
            return;
        QDir dir(dirPath);

        // Disc structures play as a single item.
        if (!isRoot(dirPath) && (dir.exists("VIDEO_TS") || dir.exists("BDMV"))) {
            if (root.kind != "tv")
                addMovie(QFileInfo(dirPath), 0, dir.absolutePath());
            return;
        }

        const int folderSeason = isRoot(dirPath) ? -1 : FilenameParser::seasonFromFolder(dir.dirName());
        QFileInfoList files;
        for (const QFileInfo &fi : dir.entryInfoList(QDir::Files | QDir::Readable, QDir::Name))
            if (FilenameParser::isVideoFile(fi.fileName()) && !isSample(fi) && !isExcluded(fi.absoluteFilePath()))
                files.append(fi);

        // A folder of numbered files ("001_Title.avi", "02 - Title.mkv",
        // "03.mkv") is a series even without SxxEyy markers.
        // Parts of a movie are movies, not a numbered series (see movieParts).
        const QHash<QString, int> parts
            = root.kind == "tv" || isRoot(dirPath) ? QHash<QString, int>() : movieParts(files, dir.dirName());
        const QHash<QString, int> numbered
            = root.kind == "movies" || isRoot(dirPath) ? QHash<QString, int>() : numberedCollection(files);

        for (const QFileInfo &fi : files) {
            const ParsedName p = FilenameParser::parse(fi.fileName());
            if (root.kind != "tv" && (p.part > 0 || parts.contains(fi.fileName()))) {
                addMovie(fi, fi.size(), fi.absoluteFilePath(), parts.value(fi.fileName()));
                continue;
            }
            if (numbered.contains(fi.fileName()) && !p.isEpisode()) {
                ParsedName np = p;
                np.episode = numbered.value(fi.fileName());
                const QString rest = fi.completeBaseName().remove(numberPrefixRe());
                addEpisode(fi, np, folderSeason, rest.isEmpty() ? QString() : FilenameParser::parse(rest).title);
                continue;
            }
            bool episode = false;
            if (root.kind == "tv")
                episode = true;
            else if (root.kind == "auto" || root.kind == "other")
                episode = (p.isEpisode() && (p.season >= 0 || !isRoot(dirPath))) || folderSeason >= 0;
            if (episode)
                addEpisode(fi, p, folderSeason);
            else
                addMovie(fi, fi.size(), fi.absoluteFilePath());
        }

        const auto dirs = dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable, QDir::Name);
        for (const QFileInfo &di : dirs) {
            if (di.fileName().startsWith('.') || FilenameParser::isExtrasFolder(di.fileName())
                || isExcluded(di.absoluteFilePath()))
                continue;
            walk(di.absoluteFilePath(), depth + 1);
        }
    }
};

} // namespace

namespace Scanner {

QList<ScanEntry> scanRoot(const LibraryRoot &root)
{
    Walker w;
    w.root = root;
    w.rootPath = QDir::cleanPath(QFileInfo(root.path).absoluteFilePath());
    if (QFileInfo(w.rootPath).isDir())
        w.walk(w.rootPath, 0);

    // Files without numbers get the next free episode numbers of their show
    // and season (a real episode 0, "S01E00", keeps its number).
    QHash<QString, QSet<int>> used;
    for (const ScanEntry &e : std::as_const(w.out))
        if (e.kind == ScanEntry::Episode && e.episode >= 0)
            for (int n = e.episode; n <= std::max(e.episode, e.episodeEnd); ++n)
                used[e.showKey + '#' + QString::number(e.season)].insert(n);
    QHash<QString, int> counter;
    for (ScanEntry &e : w.out) {
        if (e.kind != ScanEntry::Episode || e.episode >= 0)
            continue;
        const QString key = e.showKey + '#' + QString::number(e.season);
        int &n = counter[key];
        do
            ++n;
        while (used[key].contains(n));
        e.episode = n;
    }
    return w.out;
}

QList<ScanEntry> scan(const QList<LibraryRoot> &roots)
{
    QList<ScanEntry> all;
    for (const LibraryRoot &r : roots)
        all += scanRoot(r);
    return all;
}

} // namespace Scanner
