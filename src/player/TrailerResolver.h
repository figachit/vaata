#pragma once

#include <QJsonObject>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QVariantList>

// mpv is built without Lua, so it has no yt-dlp hook of its own.
class TrailerResolver : public QObject {
    Q_OBJECT
public:
    explicit TrailerResolver(QObject *parent = nullptr);

    // A YouTube key, or "vimeo:<id>".
    Q_INVOKABLE void resolve(const QString &key);
    Q_INVOKABLE void cancel();

    struct Streams {
        QString video, audio, userAgent;
        int height = 0;
    };
    static Streams streamsFrom(const QJsonObject &info);
    // Without the machine translations: too many to pick from.
    static QVariantList captionsFrom(const QJsonObject &info);
    static QVariantList qualitiesFrom(const QJsonObject &info);
    static QString errorFrom(const QString &ytDlpOutput);

signals:
    void detailsResolved(const QString &key, const QVariantList &captions, const QVariantList &qualities, int height);
    void resolved(const QString &key, const QString &video, const QString &audio, const QString &userAgent, const QString &error);

private:
    QPointer<QProcess> m_proc;
};
