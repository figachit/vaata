#pragma once

#include <QString>

struct NfoData {
    bool valid = false;
    QString title;
    int year = 0;
    QString plot;
    int runtime = 0;
    int tmdbId = 0;
    QString imdbId;
    double rating = 0;
    QString genres;
};

namespace NfoReader {

NfoData read(const QString &nfoPath);

QString findMovieNfo(const QString &videoPath);
QString findShowNfo(const QString &showDir);
QString findEpisodeNfo(const QString &videoPath);

QString findPoster(const QString &videoPathOrDir, bool isDir);
QString findFanart(const QString &videoPathOrDir, bool isDir);
QString findThumb(const QString &videoPath);

} // namespace NfoReader
