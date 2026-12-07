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
    QString language() const { return m_lang; }

    void get(const QString &path, const QUrlQuery &query, Callback cb);

    void searchMovie(const QString &title, int year, Callback cb);
    void searchTv(const QString &title, int year, Callback cb);
    // Details with images (logos, backdrops) and videos (trailers) appended.
    void movie(int id, Callback cb);
    void tv(int id, Callback cb);
    void season(int tvId, int season, Callback cb);
    // All posters and backdrops: textless ones, the metadata language and English.
    void images(bool tv, int id, Callback cb);
    // The genre list (id and name, in the metadata language) that search results refer to by number.
    void genres(bool tv, Callback cb);

    // Checks a key against /authentication; cb gets the HTTP status (0 = no network).
    void verify(const QString &key, const std::function<void(int status)> &cb);

    static QString imageUrl(const QString &path, const QString &size);

private:
    struct Pending {
        QString path;
        QUrlQuery query;
        Callback cb;
    };
    void pump();
    QUrlQuery withExtras() const;

    QNetworkAccessManager *m_nam;
    QString m_key;
    QString m_lang = "en-US";
    QString m_base;
    QQueue<Pending> m_queue;
    int m_inFlight = 0;
};
