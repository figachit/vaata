#pragma once

#include <QJsonObject>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QVariantList>

// Turns a YouTube video key into stream URLs mpv can play, with yt-dlp
// (mpv here is built without Lua, so its own yt-dlp hook isn't available).
// Exposed to QML as `trailers`.
class TrailerResolver : public QObject {
    Q_OBJECT
public:
    explicit TrailerResolver(QObject *parent = nullptr);

    // Answers with resolved(); a newer call cancels the one before.
    Q_INVOKABLE void resolve(const QString &youtubeKey);
    Q_INVOKABLE void cancel();

    // The stream URLs in yt-dlp's -j output: separate video and audio when it
    // picked two formats, else one URL with both.
    struct Streams {
        QString video, audio, userAgent;
        int height = 0; // of the video picked, 0 when unknown
    };
    static Streams streamsFrom(const QJsonObject &info);
    // The captions YouTube has for the video, as [{lang (unique), code (the language, for its name), url, auto}]: every manual track, and the automatic one in the
    // video's own language (not the machine translations, which are too many to pick from).
    static QVariantList captionsFrom(const QJsonObject &info);
    // The picture sizes to choose from, as [{height, url}] from 1080 down, one video-only stream each (no AV1, the Steam
    // Deck can't decode it in hardware). Empty when the video came as one file with its sound, as nothing can be swapped.
    static QVariantList qualitiesFrom(const QJsonObject &info);

signals:
    // Sent just before resolved() on success: what the Subtitles and Quality buttons offer.
    void detailsResolved(const QString &key, const QVariantList &captions, const QVariantList &qualities, int height);
    // On success video is set (audio when separate); otherwise error is.
    void resolved(const QString &key, const QString &video, const QString &audio, const QString &userAgent, const QString &error);

private:
    QPointer<QProcess> m_proc;
};
