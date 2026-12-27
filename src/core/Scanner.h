#pragma once

#include <QList>
#include <QString>
#include <QStringList>

struct LibraryRoot {
    QString path;
    QString kind = "auto";
    QStringList excluded;
};

struct ScanEntry {
    enum Kind { Movie, Episode };
    Kind kind = Movie;
    QString path;
    qint64 size = 0;
    qint64 mtime = 0;
    QString hash;
    QString title;
    int year = 0;
    int part = 0; // 1, 2, ...; 0 = whole
    QString showKey;
    QString showTitle;
    int showYear = 0;
    QString showDir;
    int season = 1;
    int episode = 0;
    int episodeEnd = -1;
};

namespace Scanner {
QList<ScanEntry> scan(const QList<LibraryRoot> &roots, QStringList *folders = nullptr);
QList<ScanEntry> scanRoot(const LibraryRoot &root, QStringList *folders = nullptr);
} // namespace Scanner
