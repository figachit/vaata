#include "TmdbClient.h"
#include "UrlQuery.h"

#include <QJsonDocument>
#include <QNetworkReply>
#include <QTimer>
#include <algorithm>

namespace {
constexpr int kMaxInFlight = 4;
constexpr int kRetryMargin = 250; // ms after the wait TMDB asks for
constexpr int kRetryDefault = 1500; // ms, when it gives none
} // namespace

TmdbClient::TmdbClient(QNetworkAccessManager *nam, QObject *parent)
    : QObject(parent)
    , m_nam(nam)
    // $VAATA_TMDB_BASE points the client at a fake server (scripts/setup-shots.sh); nothing else sets it. Read once here,
    // not per request.
    , m_base(qEnvironmentVariable("VAATA_TMDB_BASE", QStringLiteral("https://api.themoviedb.org/3")))
{
}

QString TmdbClient::imageUrl(const QString &path, const QString &size)
{
    if (path.isEmpty())
        return {};
    // $VAATA_TMDB_IMAGE_BASE: the fake server's images (scripts/fake-tmdb.py), for timing tests. Read once.
    static const QString base = qEnvironmentVariable("VAATA_TMDB_IMAGE_BASE", QStringLiteral("https://image.tmdb.org/t/p"));
    return QStringLiteral("%1/%2%3").arg(base, size, path);
}

void TmdbClient::get(const QString &path, const QUrlQuery &query, Callback cb, bool urgent)
{
    if (!isConfigured()) {
        cb(false, {});
        return;
    }
    if (urgent)
        m_queue.prepend({path, query, std::move(cb), true});
    else
        m_queue.enqueue({path, query, std::move(cb)});
    pump();
}

void TmdbClient::images(bool tv, int id, Callback cb, bool urgent)
{
    const QString lang = m_lang.section('-', 0, 0);
    QUrlQuery q;
    q.addQueryItem("include_image_language", lang == "en" ? "en,null" : lang + ",en,null");
    get(QStringLiteral("/%1/%2/images").arg(tv ? "tv" : "movie").arg(id), q, std::move(cb), urgent);
}

void TmdbClient::episodeImages(int tvId, int season, int episode, Callback cb, bool urgent)
{
    // Most stills have no language: without "null" here, the language every request carries would filter them all out.
    const QString lang = m_lang.section('-', 0, 0);
    QUrlQuery q;
    q.addQueryItem("include_image_language", lang == "en" ? "en,null" : lang + ",en,null");
    get(QStringLiteral("/tv/%1/season/%2/episode/%3/images").arg(tvId).arg(season).arg(episode), q, std::move(cb), urgent);
}

void TmdbClient::genres(bool tv, Callback cb, bool urgent)
{
    get(QStringLiteral("/genre/%1/list").arg(tv ? "tv" : "movie"), {}, std::move(cb), urgent);
}

void TmdbClient::verify(const QString &rawKey, const std::function<void(int)> &cb)
{
    const QString key = rawKey.trimmed();
    const bool bearer = key.size() > 40;
    QUrl url(m_base + "/authentication");
    if (!bearer)
        url.setQuery(QUrlQuery{{"api_key", key}});
    QNetworkRequest req(url);
    req.setRawHeader("Accept", "application/json");
    if (bearer)
        req.setRawHeader("Authorization", "Bearer " + key.toUtf8());
    req.setTransferTimeout(10000);
    QNetworkReply *reply = m_nam->get(req);
    connect(reply, &QNetworkReply::finished, this, [reply, cb]() {
        reply->deleteLater();
        cb(reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt());
    });
}

void TmdbClient::pump()
{
    while (!m_queue.isEmpty() && (m_inFlight < kMaxInFlight || m_queue.head().urgent)) {
        Pending p = m_queue.dequeue();
        QUrlQuery q = p.query;
        const bool bearer = m_key.size() > 40; // v4 tokens are long JWTs
        if (!bearer)
            q.addQueryItem("api_key", m_key);
        if (!q.hasQueryItem("language"))
            q.addQueryItem("language", m_lang);
        QUrl url(m_base + p.path);
        setExactQuery(url, q);

        QNetworkRequest req(url);
        req.setRawHeader("Accept", "application/json");
        if (bearer)
            req.setRawHeader("Authorization", "Bearer " + m_key.toUtf8());
        req.setTransferTimeout(15000);

        ++m_inFlight;
        QNetworkReply *reply = m_nam->get(req);
        connect(reply, &QNetworkReply::finished, this, [this, reply, p]() {
            reply->deleteLater();
            --m_inFlight;
            const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            if (status == 429) {
                // Rate limited: retry after the wait TMDB gives (in seconds) and a little more, at most a minute; without
                // one, shortly.
                bool told = false;
                const int wait = reply->rawHeader("Retry-After").trimmed().toInt(&told);
                const int delay = told ? std::clamp(wait, 0, 60) * 1000 + kRetryMargin : kRetryDefault;
                QTimer::singleShot(delay, this, [this, p]() {
                    m_queue.prepend(p);
                    pump();
                });
            } else {
                // A request cut off (the time limit) has no body, and reading its closed reply only logs a warning.
                const bool cut
                    = reply->error() == QNetworkReply::OperationCanceledError || reply->error() == QNetworkReply::TimeoutError;
                const QJsonObject json = cut ? QJsonObject() : QJsonDocument::fromJson(reply->readAll()).object();
                const bool ok = reply->error() == QNetworkReply::NoError && !json.isEmpty();
                p.cb(ok, json);
            }
            pump();
        });
    }
}

void TmdbClient::searchMovie(const QString &title, int year, Callback cb, bool urgent)
{
    QUrlQuery q;
    q.addQueryItem("query", title);
    if (year > 0)
        q.addQueryItem("year", QString::number(year));
    get("/search/movie", q, std::move(cb), urgent);
}

void TmdbClient::searchTv(const QString &title, int year, Callback cb, bool urgent)
{
    QUrlQuery q;
    q.addQueryItem("query", title);
    if (year > 0)
        q.addQueryItem("first_air_date_year", QString::number(year));
    get("/search/tv", q, std::move(cb), urgent);
}

QUrlQuery TmdbClient::withExtras() const
{
    // Logos, backdrops and trailers in the metadata language, English and
    // without text, in the same request.
    const QString lang = m_lang.section('-', 0, 0);
    const QString langs = lang == "en" ? QStringLiteral("en,null") : lang + ",en,null";
    QUrlQuery q;
    q.addQueryItem("append_to_response", "images,videos");
    q.addQueryItem("include_image_language", langs);
    q.addQueryItem("include_video_language", langs);
    return q;
}

void TmdbClient::movie(int id, Callback cb, bool urgent)
{
    // Credits too, for the director (watching stats).
    QUrlQuery q = withExtras();
    q.removeAllQueryItems("append_to_response");
    q.addQueryItem("append_to_response", "images,videos,credits");
    get(QStringLiteral("/movie/%1").arg(id), q, std::move(cb), urgent);
}

void TmdbClient::tv(int id, Callback cb, bool urgent)
{
    get(QStringLiteral("/tv/%1").arg(id), withExtras(), std::move(cb), urgent);
}

void TmdbClient::season(int tvId, int season, Callback cb, bool urgent)
{
    get(QStringLiteral("/tv/%1/season/%2").arg(tvId).arg(season), {}, std::move(cb), urgent);
}
