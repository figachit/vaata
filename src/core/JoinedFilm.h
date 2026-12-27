#pragma once

#include <QList>
#include <QString>
#include <QStringList>
#include <QVariantList>

namespace JoinedFilm {

struct Part {
    QString path;
    double seconds = 0;
    QString title;
};

// A disc or a raw stream doesn't say how long it is.
bool canJoin(const QString &path);

// mpv finds such files itself only for a single video.
struct Subtitles {
    QString language, title;
    QStringList files;
};
QList<Subtitles> subtitles(const QStringList &parts);

QString url(const QList<Part> &parts, const QList<Subtitles> &subtitles = {}, const QString &blank = {});

// Joined, the first audio track of one file goes on as the first of the next, whatever its language.
bool tracksDiffer(const QVariantList &files);
QString sameTrack(const QVariantList &files, const QString &type, int from, int to, const QString &id);
QVariantList tracksOf(const QVariantList &tracks, const QVariantList &files, int at);

} // namespace JoinedFilm
