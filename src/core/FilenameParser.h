#pragma once

#include <QString>

// Turns release-style file and folder names into a clean title, year and
// season/episode numbers. Rules are a small subset of guessit/PTN.
struct ParsedName {
    QString title;
    int year = 0;
    int season = -1;   // -1 = not an episode
    int episode = -1;
    int episodeEnd = -1; // for S01E01-E02 style multi-episode files
    bool isEpisode() const { return episode >= 0; }
};

namespace FilenameParser {

// Parse a single file or folder name (extension is stripped if present).
ParsedName parse(const QString &name);

// Returns the season number when the folder name looks like "Season 2",
// "S02", "Staffel 2" or "Specials" (0); -1 otherwise.
int seasonFromFolder(const QString &folderName);

// Normalise a title for grouping/comparison ("The Office (US)" -> "the office us").
QString normalized(const QString &title);

bool isVideoFile(const QString &fileName);

// Folders that hold bonus material rather than the main feature.
bool isExtrasFolder(const QString &folderName);

}
