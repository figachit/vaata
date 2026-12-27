#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <QtEnvironmentVariables>
#include <functional>

class QNetworkReply;

class AppSettings;

class OpenSubtitlesClient : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool configured READ configured NOTIFY configuredChanged)
    Q_PROPERTY(QString keyStatus READ keyStatus NOTIFY statusChanged)
    Q_PROPERTY(QString loginStatus READ loginStatus NOTIFY statusChanged)

public:
    explicit OpenSubtitlesClient(AppSettings *settings, QObject *parent = nullptr);

    bool busy() const { return m_busy; }
    bool configured() const;
    QString keyStatus() const { return m_keyStatus; }
    QString loginStatus() const { return m_loginStatus; }

    Q_INVOKABLE void verify();

    Q_INVOKABLE void search(const QString &videoPath, const QString &title, int season, int episode);
    Q_INVOKABLE void download(int fileId, const QString &videoPath, const QString &language);

    void setDownloadTimeoutMs(int ms) { m_downloadTimeoutMs = ms; }

    static QString fileHash(const QString &path);

    static QString statusOf(int httpStatus);
    static QString languagesFor(const QString &setting);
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
    void login(const std::function<void(QNetworkReply *)> &done);
    void withToken(const std::function<void()> &next);
    void doDownload(int fileId, const QString &videoPath, const QString &language, bool retry = true);
    void searchWithHash(const QString &hash, const QString &title, int season, int episode, int serial);
    void setBusy(bool b);
    QString languages() const;

    AppSettings *m_settings;
    QNetworkAccessManager m_nam;
    QString m_token;
    // Set only for tests. A login's base_url still replaces it.
    QString m_baseUrl = qEnvironmentVariable("VAATA_OS_BASE", QStringLiteral("https://api.opensubtitles.com/api/v1"));
    bool m_busy = false;
    int m_downloadTimeoutMs = 20000;
    QString m_keyStatus = "none";
    QString m_loginStatus = "none";
    int m_verifySerial = 0;
    int m_searchSerial = 0;
    QTimer m_verifyTimer;
};
