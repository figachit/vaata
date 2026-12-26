#pragma once

#include <QString>

struct ParsedName {
    QString title;
    int year = 0;
    int season = -1; // -1 = not an episode
    int episode = -1;
    int episodeEnd = -1;
    int episodePart = 0; // "S01E01a", "S01E01b": 1, 2
    int part = 0;
    bool release = false;
    bool isEpisode() const { return episode >= 0; }
};

namespace FilenameParser {

// movie: a number stays in the title ("Toy Story - 3").
ParsedName parse(const QString &name, bool movie = false);

// 0 = specials, -1 = not a season folder
int seasonFromFolder(const QString &folderName);

QString kindOfFolder(const QString &folderName);

QStringList alternateTitles(const QString &name);

QString toCyrillic(const QString &latin);

// Only after the title: "Uncut Gems" is one.
QString edition(const QString &fileName, const QString &folderName);

QString normalized(const QString &title);

bool isVideoFile(const QString &fileName);

bool isExtrasFolder(const QString &folderName);

bool isBonusClip(const QString &fileName, const QStringList &videosBeside, bool ownFolder);

} // namespace FilenameParser
