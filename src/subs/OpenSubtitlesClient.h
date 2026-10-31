#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QVariantList>

class AppSettings;

// OpenSubtitles.com REST API: search by file hash (then by title) and
// download next to the video. Exposed to QML as `opensubs`.
class OpenSubtitlesClient : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool configured READ configured NOTIFY configuredChanged)

public:
    explicit OpenSubtitlesClient(AppSettings *settings, QObject *parent = nullptr);

    bool busy() const { return m_busy; }
    bool configured() const;

    Q_INVOKABLE void search(const QString &videoPath, const QString &title, int season, int episode);
    Q_INVOKABLE void download(int fileId, const QString &videoPath, const QString &language);

    // OpenSubtitles "moviehash": size + 64-bit sums of the first and last 64 KiB.
    static QString fileHash(const QString &path);

signals:
    void busyChanged();
    void configuredChanged();
    void results(const QVariantList &items);
    void downloaded(const QString &path);
    void error(const QString &message);

private:
    QNetworkRequest request(const QString &path) const;
    void withToken(std::function<void()> next);
    void doDownload(int fileId, const QString &videoPath, const QString &language);
    void setBusy(bool b);
    QString languages() const;

    AppSettings *m_settings;
    QNetworkAccessManager m_nam;
    QString m_token;
    QString m_baseUrl = "https://api.opensubtitles.com/api/v1";
    bool m_busy = false;
};
