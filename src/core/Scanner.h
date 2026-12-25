#pragma once

#include <QList>
#include <QString>
#include <QStringList>

struct LibraryRoot {
    QString path;
    QString kind = "auto"; // "auto", "movies", "tv" or "other" (scanned like auto)
    QStringList excluded; // files/folders removed from the library; skipped
};

struct ScanEntry {
    enum Kind { Movie, Episode };
    Kind kind = Movie;
    QString path; // file (or disc folder) to play
    qint64 size = 0;
    qint64 mtime = 0; // seconds since epoch
    QString hash; // FileHash, filled by Library only when it may help match a moved file
    QString title; // movie title, or episode title guess
    int year = 0;
    int part = 0; // a movie or an episode split over files: its part number (1, 2, …), else 0
    // Episodes only
    QString showKey; // stable grouping key (show folder path or root#title)
    QString showTitle;
    int showYear = 0;
    QString showDir; // empty when episodes sit loose in the root
    int season = 1;
    int episode = 0; // Scanner gives files without a number the next free one
    int episodeEnd = -1;
};

// Walks library roots on a worker thread. Pure filesystem logic, no DB.
namespace Scanner {
// `folders` collects the folders looked in, for the caller to watch.
QList<ScanEntry> scan(const QList<LibraryRoot> &roots, QStringList *folders = nullptr);
QList<ScanEntry> scanRoot(const LibraryRoot &root, QStringList *folders = nullptr);
} // namespace Scanner
