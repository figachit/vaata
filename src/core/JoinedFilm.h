#pragma once

#include <QList>
#include <QString>
#include <QStringList>
#include <QVariantList>

// A film split over files, played as one video: mpv joins the files into one timeline (its EDL format), with a chapter for
// each part.
namespace JoinedFilm {

struct Part {
    QString path;
    double seconds = 0; // its length
    QString title; // its chapter's name
};

// Whether a file can be joined, by its name. A disc (an image or a folder) and a raw stream can't: they don't say how long
// they are.
bool canJoin(const QString &path);

// Subtitle files beside the parts that belong together ("CD1.en.srt" and "CD2.en.srt"): one per part, empty where a part
// has none. mpv finds such files itself only for a single video.
struct Subtitles {
    QString language, title;
    QStringList files;
};
QList<Subtitles> subtitles(const QStringList &parts); // reads the folders: blocking

// What mpv opens. `blank`: a subtitle file with nothing to show, for the parts without one.
QString url(const QList<Part> &parts, const QList<Subtitles> &subtitles = {}, const QString &blank = {});

// The files' own tracks (MediaProbe::tracks of each). Joined, the first audio track of one file goes on as the first of the
// next, whatever its language; these put that right when the files differ.
bool tracksDiffer(const QVariantList &files);
// mpv's number, in file `to`, of the track that is `id` in file `from`: by language and title, else by language. Empty: it has
// none. "no", "auto" and a track that isn't the files' own (a subtitle file) stay as they are.
QString sameTrack(const QVariantList &files, const QString &type, int from, int to, const QString &id);
// mpv's track list, naming what file `at` has.
QVariantList tracksOf(const QVariantList &tracks, const QVariantList &files, int at);

} // namespace JoinedFilm
