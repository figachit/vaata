#pragma once

#include <QString>

// Subset of Kodi-style .nfo files and sidecar artwork.
struct NfoData {
    bool valid = false;
    QString title;
    int year = 0;
    QString plot;
    int runtime = 0; // minutes
    int tmdbId = 0;
    QString imdbId;
    double rating = 0;
    QString genres; // comma separated
};

namespace NfoReader {

NfoData read(const QString &nfoPath);

// Movie: "<name>.nfo" next to the file, then "movie.nfo" in its folder.
QString findMovieNfo(const QString &videoPath);
QString findShowNfo(const QString &showDir);
QString findEpisodeNfo(const QString &videoPath);

// Sidecar artwork: <name>-poster.jpg, poster.jpg, folder.jpg, cover.jpg...
QString findPoster(const QString &videoPathOrDir, bool isDir);
QString findFanart(const QString &videoPathOrDir, bool isDir);
QString findThumb(const QString &videoPath); // episode "<name>-thumb.jpg"

} // namespace NfoReader
