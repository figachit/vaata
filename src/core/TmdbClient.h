#pragma once

#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QObject>
#include <QQueue>
#include <QUrlQuery>
#include <functional>

// Minimal TMDB v3 client with a small request queue. Accepts either a v3 API
// key or a v4 read access token (sent as a Bearer header).
class TmdbClient : public QObject {
    Q_OBJECT
public:
    using Callback = std::function<void(bool ok, const QJsonObject &json)>;

    explicit TmdbClient(QNetworkAccessManager *nam, QObject *parent = nullptr);

    void setApiKey(const QString &key) { m_key = key.trimmed(); }
    void setLanguage(const QString &lang) { m_lang = lang; }
    bool isConfigured() const { return !m_key.isEmpty(); }

    void get(const QString &path, QUrlQuery query, Callback cb);

    void searchMovie(const QString &title, int year, Callback cb);
    void searchTv(const QString &title, int year, Callback cb);
    void movie(int id, Callback cb);
    void tv(int id, Callback cb);
    void season(int tvId, int season, Callback cb);

    static QString imageUrl(const QString &path, const QString &size);

private:
    struct Pending {
        QString path;
        QUrlQuery query;
        Callback cb;
    };
    void pump();

    QNetworkAccessManager *m_nam;
    QString m_key;
    QString m_lang = "en-US";
    QQueue<Pending> m_queue;
    int m_inFlight = 0;
};
