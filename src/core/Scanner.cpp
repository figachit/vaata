#include "Scanner.h"
#include "DiscInfo.h"
#include "FilenameParser.h"

#include <QDir>
#include <QFileInfo>
#include <QRegularExpression>
#include <QSet>
#include <algorithm>

namespace {

constexpr int kMaxDepth = 8;
constexpr qint64 kSampleMaxSize = 300LL * 1024 * 1024;

bool isSample(const QFileInfo &fi)
{
    static const QRegularExpression re(R"((^|[\s._\-\[\(])sample([\s._\-\]\)]|$))", QRegularExpression::CaseInsensitiveOption);
    return fi.size() < kSampleMaxSize && re.match(fi.completeBaseName()).hasMatch();
}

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

// Left by a NAS or a trash can, or proof of a release.
bool isIgnoredFolder(const QString &name, bool atTop)
{
    static const QRegularExpression system(R"(^(?:@eadir|[@#]recycle|\$recycle\.bin)$)",
                                           QRegularExpression::CaseInsensitiveOption);
    // May be the film "Proof".
    return system.match(name).hasMatch() || (!atTop && name.compare(QLatin1String("proof"), Qt::CaseInsensitive) == 0);
}

int letteredPart(const QString &baseName, QString *rest)
{
    static const QRegularExpression word(R"(^(.+?)[\s._\-(\[]+(?:cd|dvd|dis[ck]|part|pt)[\s._\-]*([a-d])(?=$|[\s._\-)\]])(.*)$)",
                                         QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression atEnd(R"(^(.*[\s._\-)\]])([a-d])$)", QRegularExpression::CaseInsensitiveOption);
    auto m = word.match(baseName);
    if (!m.hasMatch())
        m = atEnd.match(baseName);
    if (!m.hasMatch())
        return 0;
    *rest = m.captured(1) + m.captured(3);
    return m.captured(2).toLower().at(0).unicode() - 'a' + 1;
}

const QRegularExpression &numberPrefixRe()
{
    // Not four digits: "1917.mkv".
    static const QRegularExpression re(R"(^\s*(\d{1,3})(?:[\s._\-]+|$))");
    return re;
}

QHash<QString, int> numberedCollection(const QFileInfoList &files, int minFiles)
{
    QHash<QString, int> out;
    if (files.size() < minFiles)
        return out;
    QSet<int> seen;
    for (const QFileInfo &fi : files) {
        const auto m = numberPrefixRe().match(fi.completeBaseName());
        if (!m.hasMatch())
            continue;
        const int n = m.captured(1).toInt();
        if (seen.contains(n))
            return {};
        seen.insert(n);
        out.insert(fi.fileName(), n);
    }
    if (out.size() < minFiles || out.size() * 5 < files.size() * 4)
        return {};
    return out;
}

// Not "24 Hours.mkv".
QHash<QString, int> ownNumbers(const QFileInfoList &files)
{
    static const QRegularExpression re(R"(^\s*(\d{1,3})(?:$|\s+-\s|[.)_\-]\s|(?<=0\d)[\s._\-]))");
    QHash<QString, int> out;
    QSet<int> seen;
    for (const QFileInfo &fi : files) {
        const auto m = re.match(fi.completeBaseName());
        if (!m.hasMatch())
            continue;
        if (seen.contains(m.captured(1).toInt())) // "24 - Day 1": the show's name
            return {};
        seen.insert(m.captured(1).toInt());
        out.insert(fi.fileName(), m.captured(1).toInt());
    }
    return out;
}

// "Season 1/101.mkv"
void dropSeasonDigit(QHash<QString, int> &numbers, int season)
{
    if (season <= 0 || !std::all_of(numbers.cbegin(), numbers.cend(), [=](int n) { return n / 100 == season && n % 100 > 0; }))
        return;
    for (int &n : numbers)
        n %= 100;
}

// "01 Rocky", not "12 Angry Men".
bool isFilmOrder(const QHash<QString, int> &numbers)
{
    return !numbers.isEmpty() && std::find(numbers.cbegin(), numbers.cend(), 1) != numbers.cend()
        && *std::max_element(numbers.cbegin(), numbers.cend()) <= numbers.size() * 3 / 2;
}

// "Title - 1.mkv", "Title a.mkv", or "1.avi" in "Title (2004)/".
QHash<QString, int> movieParts(const QFileInfoList &files, const QString &folderName)
{
    const ParsedName folder = FilenameParser::parse(folderName);
    QHash<QString, QList<QPair<QString, int>>> groups;
    bool year = folder.year > 0;
    for (const QFileInfo &fi : files) {
        ParsedName p = FilenameParser::parse(fi.fileName());
        if (p.part > 0 || p.season >= 0)
            continue;
        int n = p.episode;
        QString rest;
        if (const int letter = n < 0 ? letteredPart(fi.completeBaseName(), &rest) : 0; letter > 0) {
            n = letter;
            p = FilenameParser::parse(rest);
        }
        QString title = FilenameParser::normalized(p.title);
        if (n < 0) {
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
    QHash<QString, int> out;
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
    QStringList folders;
    QSet<QString> walked;
    QList<std::pair<QString, int>> links;

    bool isRoot(const QString &dir) const { return QDir::cleanPath(dir) == rootPath; }
    bool isTop(const QString &dir) const
    {
        return isRoot(dir) || !FilenameParser::kindOfFolder(QFileInfo(dir).fileName()).isEmpty();
    }

    QString kindFromFolders(const QString &dir) const
    {
        for (QString d = dir;; d = QFileInfo(d).absolutePath()) {
            const QString kind = FilenameParser::kindOfFolder(QFileInfo(d).fileName());
            if (!kind.isEmpty() || isRoot(d) || d == QFileInfo(d).absolutePath())
                return kind;
        }
    }

    bool isExcluded(const QString &path) const { return root.excluded.contains(QDir::cleanPath(path)); }

    void addMovie(const QFileInfo &fi, qint64 size, const QString &displayPath, int part = 0, bool alone = false,
                  const QString &named = QString())
    {
        ScanEntry e;
        e.kind = ScanEntry::Movie;
        e.path = displayPath;
        e.size = size;
        e.mtime = fi.lastModified().toSecsSinceEpoch();
        ParsedName p = FilenameParser::parse(named.isEmpty() ? fi.fileName() : named, part == 0);
        if (QString rest; part > 0 && letteredPart(fi.completeBaseName(), &rest) == part)
            p = FilenameParser::parse(rest);
        QString parentDir = fi.absolutePath();
        if (const auto cd = DiscInfo::cdFolder(QFileInfo(parentDir).fileName()); alone && cd.part > 0 && !isRoot(parentDir)) {
            const QString film = QFileInfo(parentDir).absolutePath();
            const QString filmName = !cd.title.isEmpty() ? cd.title : isTop(film) ? QString() : QFileInfo(film).fileName();
            if (!filmName.isEmpty() && FilenameParser::seasonFromFolder(filmName) < 0) {
                p = FilenameParser::parse(filmName);
                p.part = cd.part;
                parentDir = film;
            }
        }
        const bool unnamedDisc = (fi.isDir() || fi.suffix().compare(QLatin1String("iso"), Qt::CaseInsensitive) == 0)
            && DiscInfo::isGenericName(fi.isDir() ? fi.fileName() : fi.completeBaseName());
        if (unnamedDisc && !isRoot(parentDir))
            p.part = FilenameParser::parse(QStringLiteral("x ") + fi.fileName()).part;
        if (!isRoot(parentDir) && (!fi.isDir() || unnamedDisc)) {
            const ParsedName folder = FilenameParser::parse(QFileInfo(parentDir).fileName());
            // Folder names are usually cleaner.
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
        e.size = fi.isDir() ? 0 : fi.size();
        e.mtime = fi.lastModified().toSecsSinceEpoch();
        e.part = p.episodePart;
        e.episode = p.episode;
        e.episodeEnd = p.episodeEnd;
        e.season = p.season >= 0 ? p.season : (folderSeason >= 0 ? folderSeason : 1);

        QDir dir(fi.absolutePath());
        QString showDir;
        QString packTitle;
        while (!isTop(dir.absolutePath())) {
            const QString name = dir.dirName();
            const int s = FilenameParser::seasonFromFolder(name);
            const int pack = s < 0 ? seasonPackNumber(name) : -1;
            const auto cd = DiscInfo::cdFolder(name);
            if (s < 0 && pack < 0 && (cd.part == 0 || !cd.title.isEmpty())) {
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
        // Release junk follows SxxEyy; "001_The.Pink.Phink.avi" has a real title.
        e.title = title;
        out.append(e);
    }

    void walk(const QString &dirPath, int depth)
    {
        if (depth > kMaxDepth)
            return;
        QDir dir(dirPath);
        // A link may lead back up, or into the library.
        const QString real = dir.canonicalPath();
        if (walked.contains(real))
            return;
        walked.insert(real);
        folders.append(dirPath);

        // "Not media", as phones read it. The user chose the library folder itself.
        if (!isRoot(dirPath) && dir.exists(".nomedia"))
            return;

        if (!isRoot(dirPath) && (dir.exists("VIDEO_TS") || dir.exists("BDMV"))) {
            const QFileInfo disc(dirPath);
            const ParsedName p = FilenameParser::parse(disc.fileName());
            const int season = isRoot(disc.absolutePath()) ? -1 : FilenameParser::seasonFromFolder(disc.dir().dirName());
            if (root.kind != "movies" && p.isEpisode() && (p.season >= 0 || season >= 0))
                addEpisode(disc, p, season);
            else if (root.kind != "tv")
                addMovie(QFileInfo(dirPath), 0, dir.absolutePath());
            return;
        }

        // The folder decides only where the name doesn't.
        const QString hint = root.kind == "movies" || root.kind == "tv" ? root.kind : kindFromFolders(dirPath);
        const int folderSeason = isRoot(dirPath) ? -1 : FilenameParser::seasonFromFolder(dir.dirName());
        QFileInfoList videos;
        QStringList videoNames; // a removed movie's trailer must not take its place
        for (const QFileInfo &fi : dir.entryInfoList(QDir::Files | QDir::Readable, QDir::Name))
            if (FilenameParser::isVideoFile(fi.fileName()) && !isSample(fi)) {
                videos.append(fi);
                videoNames.append(fi.fileName());
            }
        QFileInfoList files;
        for (const QFileInfo &fi : std::as_const(videos))
            if (!isExcluded(fi.absoluteFilePath()) && !FilenameParser::isBonusClip(fi.fileName(), videoNames, !isTop(dirPath)))
                files.append(fi);

        QStringList names;
        for (const QFileInfo &fi : files)
            names << fi.fileName();
        if (!isRoot(dirPath) && root.kind != "tv" && DiscInfo::isLooseDvd(names)
            && dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot).isEmpty()) {
            addMovie(QFileInfo(dirPath), 0, dir.absolutePath());
            return;
        }

        const QHash<QString, int> parts
            = hint == "tv" || isRoot(dirPath) ? QHash<QString, int>() : movieParts(files, dir.dirName());
        QHash<QString, int> numbered
            = isTop(dirPath) ? QHash<QString, int>() : numberedCollection(files, folderSeason >= 0 ? 2 : 3);
        const bool asMovies = root.kind == "movies" || (hint == "movies" && folderSeason < 0);
        const bool filmOrder = asMovies && isFilmOrder(numbered);
        QHash<QString, int> own = isTop(dirPath) ? QHash<QString, int>() : ownNumbers(files);
        dropSeasonDigit(numbered, folderSeason);
        dropSeasonDigit(own, folderSeason);

        for (const QFileInfo &fi : files) {
            const ParsedName p = FilenameParser::parse(fi.fileName());
            // A year is a film's ("Firefly/Serenity.2005.mkv").
            const bool inShow = hint == "tv" && !isTop(dirPath) && p.year <= 0;
            if (root.kind != "tv" && ((p.part > 0 && !inShow) || parts.contains(fi.fileName()))) {
                addMovie(fi, fi.size(), fi.absoluteFilePath(), parts.value(fi.fileName()), files.size() == 1);
                continue;
            }
            const QString rest = fi.completeBaseName().remove(numberPrefixRe());
            if (asMovies && p.season < 0) {
                addMovie(fi, fi.size(), fi.absoluteFilePath(), 0, files.size() == 1,
                         filmOrder && numbered.contains(fi.fileName()) ? rest : QString());
                continue;
            }
            bool episode = false;
            if (root.kind == "tv")
                episode = true;
            else if (root.kind == "auto" || root.kind == "other")
                episode = (p.isEpisode() && (p.season >= 0 || !isRoot(dirPath))) || folderSeason >= 0 || inShow;
            const int number = numbered.value(fi.fileName(), episode ? own.value(fi.fileName(), -1) : -1);
            if (root.kind != "movies" && number >= 0 && !p.isEpisode()) {
                ParsedName np = p;
                np.episode = number;
                addEpisode(fi, np, folderSeason, rest.isEmpty() ? QString() : FilenameParser::parse(rest).title);
                continue;
            }
            if (episode)
                addEpisode(fi, p, folderSeason);
            else
                addMovie(fi, fi.size(), fi.absoluteFilePath(), 0, files.size() == 1);
        }

        const auto dirs = dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable, QDir::Name);
        for (const QFileInfo &di : dirs) {
            if (di.fileName().startsWith('.') || FilenameParser::isExtrasFolder(di.fileName())
                || isIgnoredFolder(di.fileName(), isTop(dirPath)) || isExcluded(di.absoluteFilePath()))
                continue;
            if (di.isSymLink())
                links.append({di.absoluteFilePath(), depth + 1});
            else
                walk(di.absoluteFilePath(), depth + 1);
        }
    }
};

} // namespace

namespace Scanner {

QList<ScanEntry> scanRoot(const LibraryRoot &root, QStringList *folders)
{
    Walker w;
    w.root = root;
    w.rootPath = QDir::cleanPath(QFileInfo(root.path).absoluteFilePath());
    if (QFileInfo(w.rootPath).isDir())
        w.walk(w.rootPath, 0);
    // Links last, so a title keeps its real path.
    while (!w.links.isEmpty()) {
        const auto [path, depth] = w.links.takeFirst();
        w.walk(path, depth);
    }
    if (folders)
        *folders += w.folders;

    // "S01E00" is a real number.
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

QList<ScanEntry> scan(const QList<LibraryRoot> &roots, QStringList *folders)
{
    QList<ScanEntry> all;
    for (const LibraryRoot &r : roots)
        all += scanRoot(r, folders);
    return all;
}

} // namespace Scanner
