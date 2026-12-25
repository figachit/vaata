#pragma once

#include <QString>

// Release-style file and folder names to a clean title, year and season and episode numbers. A subset of guessit/PTN.
struct ParsedName {
    QString title;
    int year = 0;
    int season = -1; // -1 = not an episode
    int episode = -1;
    int episodeEnd = -1; // for S01E01-E02 style multi-episode files
    int episodePart = 0; // "S01E01a", "S01E01b": one episode split over files (1, 2, ...)
    int part = 0; // "CD2", "Disc 2", "Part 2", "Pt.2", "Часть 2": a part of a movie, not an episode
    bool release = false; // release tags (1080p, BluRay, x264, …): named like a film or episode, not a home video
    bool isEpisode() const { return episode >= 0; }
};

namespace FilenameParser {

// Parse a single file or folder name (extension is stripped if present). `movie`: known to be one, so a number that would
// be an episode's stays in the title ("Toy Story - 3").
ParsedName parse(const QString &name, bool movie = false);

// Returns the season number when the folder name looks like "Season 2",
// "S02", "Staffel 2" or "Specials" (0); -1 otherwise.
int seasonFromFolder(const QString &folderName);

// "movies" for a folder called "Movies" or "Фильмы", "tv" for "TV Shows" or "Сериалы"; empty for any other name.
QString kindOfFolder(const QString &folderName);

// Other titles hidden in a name, e.g. the bracketed one in
// "Noroi [Проклятие (демона)] (2005)" -> {"Проклятие"}.
QStringList alternateTitles(const QString &name);

// Latin transliteration back to Cyrillic ("Na pososhok" -> "На посошок"),
// for releases named in transliterated Russian/Ukrainian. Empty when the
// text isn't plain Latin letters.
QString toCyrillic(const QString &latin);

// The cut of a film a file name tells ("Extended", "Director's Cut", Plex's "{edition-...}" as written), else its folder's.
// Only from what follows the title: "Uncut Gems" is one. Several are joined. Empty: none.
QString edition(const QString &fileName, const QString &folderName);

// Normalise a title for grouping/comparison ("The Office (US)" -> "the office us").
QString normalized(const QString &title);

bool isVideoFile(const QString &fileName);

// Folders that hold bonus material rather than the main feature.
bool isExtrasFolder(const QString &folderName);

// "Heat (1995)-trailer.mkv", "Heat-behindthescenes.mkv": a clip that belongs to another of the videos beside it.
// `ownFolder`: the folder holds one title, so a plain "trailer.mkv" is that title's.
bool isBonusClip(const QString &fileName, const QStringList &videosBeside, bool ownFolder);

} // namespace FilenameParser
