#pragma once

#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QObject>
#include <QQueue>
#include <QUrlQuery>
#include <functional>

class TmdbClient : public QObject {
    Q_OBJECT
public:
    using Callback = std::function<void(bool ok, const QJsonObject &json)>;

    explicit TmdbClient(QNetworkAccessManager *nam, QObject *parent = nullptr);

    void setApiKey(const QString &key) { m_key = key.trimmed(); }
    void setLanguage(const QString &lang) { m_lang = lang; }
    bool isConfigured() const { return !m_key.isEmpty(); }
    QString language() const { return m_lang; }

    void get(const QString &path, const QUrlQuery &query, Callback cb, bool urgent = false);

    void searchMovie(const QString &title, int year, Callback cb, bool urgent = false);
    void searchTv(const QString &title, int year, Callback cb, bool urgent = false);
    void movie(int id, Callback cb, bool urgent = false);
    void tv(int id, Callback cb, bool urgent = false);
    void season(int tvId, int season, Callback cb, bool urgent = false);
    void images(bool tv, int id, Callback cb, bool urgent = false);
    void episodeImages(int tvId, int season, int episode, Callback cb, bool urgent = false);
    void genres(bool tv, Callback cb, bool urgent = false);

    void verify(const QString &key, const std::function<void(int status)> &cb);

    static QString imageUrl(const QString &path, const QString &size);

private:
    struct Pending {
        QString path;
        QUrlQuery query;
        Callback cb;
        bool urgent = false;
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
