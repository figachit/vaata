#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <QtEnvironmentVariables>
#include <functional>

class QNetworkReply;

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

    // How long the file's download may go without receiving anything.
    void setDownloadTimeoutMs(int ms) { m_downloadTimeoutMs = ms; }

    // OpenSubtitles "moviehash": size + 64-bit sums of the first and last 64 KiB.
    static QString fileHash(const QString &path);

    // The parts that need no network, for the tests:
    // A verify() status from an HTTP status (0: no answer).
    static QString statusOf(int httpStatus);
    // The API's languages parameter from the setting ("en,eng,de" -> "de,en").
    static QString languagesFor(const QString &setting);
    // Search results from a /subtitles reply, file-hash matches first, then
    // by downloads.
    static QVariantList parseResults(const QByteArray &json);

signals:
    void busyChanged();
    void statusChanged();
    void configuredChanged();
    void results(const QVariantList &items);
    void downloaded(const QString &path);
    void error(const QString &message);

private:
    QNetworkRequest request(const QString &path) const;
    // Logs in with the saved account, keeping the token; done(reply) runs
    // before the reply is freed.
    void login(const std::function<void(QNetworkReply *)> &done);
    void withToken(const std::function<void()> &next);
    void doDownload(int fileId, const QString &videoPath, const QString &language, bool retry = true);
    void searchWithHash(const QString &hash, const QString &title, int season, int episode, int serial);
    void setBusy(bool b);
    QString languages() const;

    AppSettings *m_settings;
    QNetworkAccessManager m_nam;
    QString m_token;
    // $VAATA_OS_BASE points the client at a fake server (stress tests); nothing else sets it. A login's base_url
    // still replaces it, as with the real service.
    QString m_baseUrl = qEnvironmentVariable("VAATA_OS_BASE", QStringLiteral("https://api.opensubtitles.com/api/v1"));
    bool m_busy = false;
    int m_downloadTimeoutMs = 20000;
    QString m_keyStatus = "none";
    QString m_loginStatus = "none";
    int m_verifySerial = 0;
    int m_searchSerial = 0; // only the latest search reports results
    QTimer m_verifyTimer; // coalesces edits of key/user/password
};
