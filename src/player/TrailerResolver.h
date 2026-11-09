#pragma once

#include <QJsonObject>
#include <QObject>
#include <QPointer>
#include <QProcess>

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
    };
    static Streams streamsFrom(const QJsonObject &info);

signals:
    // On success video is set (audio when separate); otherwise error is.
    void resolved(const QString &key, const QString &video, const QString &audio, const QString &userAgent, const QString &error);

private:
    QPointer<QProcess> m_proc;
};
