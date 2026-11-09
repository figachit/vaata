#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QTimer>
#include <QVariantList>

class AppSettings;

// OpenSubtitles.com REST API: search by file hash (then by title) and
// download next to the video. Exposed to QML as `opensubs`.
class OpenSubtitlesClient : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool configured READ configured NOTIFY configuredChanged)
    // Results of verify(): "none", "checking", "valid", "invalid", "offline"
    // (no answer) or "error" (the service answered with a fault).
    Q_PROPERTY(QString keyStatus READ keyStatus NOTIFY statusChanged)
    Q_PROPERTY(QString loginStatus READ loginStatus NOTIFY statusChanged)

public:
    explicit OpenSubtitlesClient(AppSettings *settings, QObject *parent = nullptr);

    bool busy() const { return m_busy; }
    bool configured() const;
    QString keyStatus() const { return m_keyStatus; }
    QString loginStatus() const { return m_loginStatus; }

    // Checks the API key and, when a username is set, the login.
    Q_INVOKABLE void verify();

    Q_INVOKABLE void search(const QString &videoPath, const QString &title, int season, int episode);
    Q_INVOKABLE void download(int fileId, const QString &videoPath, const QString &language);

    // OpenSubtitles "moviehash": size + 64-bit sums of the first and last 64 KiB.
    static QString fileHash(const QString &path);

signals:
    void busyChanged();
    void statusChanged();
    void configuredChanged();
    void results(const QVariantList &items);
    void downloaded(const QString &path);
    void error(const QString &message);

private:
    QNetworkRequest request(const QString &path) const;
    void withToken(const std::function<void()> &next);
    void doDownload(int fileId, const QString &videoPath, const QString &language, bool retry = true);
    void searchWithHash(const QString &hash, const QString &title, int season, int episode, int serial);
    void setBusy(bool b);
    QString languages() const;

    AppSettings *m_settings;
    QNetworkAccessManager m_nam;
    QString m_token;
    QString m_baseUrl = "https://api.opensubtitles.com/api/v1";
    bool m_busy = false;
    QString m_keyStatus = "none";
    QString m_loginStatus = "none";
    int m_verifySerial = 0;
    int m_searchSerial = 0; // only the latest search reports results
    QTimer m_verifyTimer; // coalesces edits of key/user/password
};
