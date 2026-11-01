#include "OpenSubtitlesClient.h"

#include "core/AppSettings.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrlQuery>
#include <QtEndian>

namespace {
const QByteArray kUserAgent = "Kinazala v0.1.0";
constexpr qint64 kChunk = 64 * 1024;
}

OpenSubtitlesClient::OpenSubtitlesClient(AppSettings *settings, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
{
    m_verifyTimer.setSingleShot(true);
    m_verifyTimer.setInterval(300);
    connect(&m_verifyTimer, &QTimer::timeout, this, &OpenSubtitlesClient::verify);
    connect(settings, &AppSettings::osApiKeyChanged, this, &OpenSubtitlesClient::configuredChanged);
    connect(settings, &AppSettings::osApiKeyChanged, &m_verifyTimer, qOverload<>(&QTimer::start));
    connect(settings, &AppSettings::osUserChanged, this, [this]() { m_token.clear(); m_verifyTimer.start(); });
    connect(settings, &AppSettings::osPasswordChanged, this, [this]() { m_token.clear(); m_verifyTimer.start(); });
}

void OpenSubtitlesClient::verify()
{
    const int serial = ++m_verifySerial;
    auto classify = [](QNetworkReply *r) -> QString {
        const int status = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status >= 200 && status < 300) return "valid";
        if (status == 401 || status == 403) return "invalid";
        return "offline";
    };
    if (!configured()) {
        m_keyStatus = "none";
        m_loginStatus = "none";
        emit statusChanged();
        return;
    }
    m_keyStatus = "checking";
    m_loginStatus = m_settings->osUser().trimmed().isEmpty() ? "none" : "checking";
    emit statusChanged();

    // A cheap authenticated request checks the key.
    QNetworkReply *keyReply = m_nam.get(request("/infos/formats"));
    connect(keyReply, &QNetworkReply::finished, this, [this, keyReply, serial, classify]() {
        keyReply->deleteLater();
        if (serial != m_verifySerial) return;
        m_keyStatus = classify(keyReply);
        emit statusChanged();
        if (m_keyStatus != "valid" || m_loginStatus != "checking")
            return;
        // Then the account, by logging in (the token is kept for downloads).
        const QJsonObject body{{"username", m_settings->osUser().trimmed()}, {"password", m_settings->osPassword()}};
        QNetworkReply *login = m_nam.post(request("/login"), QJsonDocument(body).toJson(QJsonDocument::Compact));
        connect(login, &QNetworkReply::finished, this, [this, login, serial, classify]() {
            login->deleteLater();
            if (serial != m_verifySerial) return;
            m_loginStatus = classify(login);
            const QJsonObject o = QJsonDocument::fromJson(login->readAll()).object();
            if (m_loginStatus == "valid") {
                m_token = o.value("token").toString();
                const QString base = o.value("base_url").toString();
                if (!base.isEmpty())
                    m_baseUrl = QStringLiteral("https://%1/api/v1").arg(base);
            }
            emit statusChanged();
        });
    });
}

bool OpenSubtitlesClient::configured() const
{
    return !m_settings->osApiKey().trimmed().isEmpty();
}

void OpenSubtitlesClient::setBusy(bool b)
{
    if (m_busy != b) {
        m_busy = b;
        emit busyChanged();
    }
}

QString OpenSubtitlesClient::languages() const
{
    // API wants ISO 639-1 codes: "en,eng,de" -> "de,en"
    QStringList out;
    for (QString l : m_settings->subtitleLanguages().split(',', Qt::SkipEmptyParts)) {
        l = l.trimmed().toLower();
        if (l.size() == 3) {
            const QLocale::Language lang = QLocale::codeToLanguage(l, QLocale::ISO639Part2);
            if (lang != QLocale::AnyLanguage)
                l = QLocale::languageToCode(lang, QLocale::ISO639Part1);
        }
        if (l.size() == 2 && !out.contains(l))
            out << l;
    }
    if (out.isEmpty())
        out << "en";
    out.sort();
    return out.join(',');
}

QString OpenSubtitlesClient::fileHash(const QString &path)
{
    QFile f(path);
    const qint64 size = f.size();
    if (size < kChunk || !f.open(QIODevice::ReadOnly))
        return {};
    quint64 hash = quint64(size);
    auto sum = [&hash](const QByteArray &buf) {
        for (qsizetype i = 0; i + 8 <= buf.size(); i += 8)
            hash += qFromLittleEndian<quint64>(buf.constData() + i);
    };
    sum(f.read(kChunk));
    f.seek(size - kChunk);
    sum(f.read(kChunk));
    return QStringLiteral("%1").arg(hash, 16, 16, QLatin1Char('0'));
}

QNetworkRequest OpenSubtitlesClient::request(const QString &path) const
{
    QNetworkRequest req(QUrl(m_baseUrl + path));
    req.setRawHeader("Api-Key", m_settings->osApiKey().trimmed().toUtf8());
    req.setRawHeader("User-Agent", kUserAgent);
    req.setRawHeader("Accept", "application/json");
    req.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");
    if (!m_token.isEmpty())
        req.setRawHeader("Authorization", "Bearer " + m_token.toUtf8());
    req.setTransferTimeout(20000);
    return req;
}

void OpenSubtitlesClient::search(const QString &videoPath, const QString &title, int season, int episode)
{
    if (!configured()) {
        emit error(tr("Add an OpenSubtitles API key in Settings"));
        return;
    }
    setBusy(true);
    const QString hash = QFileInfo(videoPath).isFile() ? fileHash(videoPath) : QString();

    QUrlQuery q;
    q.addQueryItem("languages", languages());
    if (!hash.isEmpty())
        q.addQueryItem("moviehash", hash);
    q.addQueryItem("query", title);
    if (season > 0 && episode > 0) {
        q.addQueryItem("season_number", QString::number(season));
        q.addQueryItem("episode_number", QString::number(episode));
    }
    QNetworkRequest req = request("/subtitles");
    QUrl url = req.url();
    url.setQuery(q);
    req.setUrl(url);

    QNetworkReply *reply = m_nam.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        setBusy(false);
        if (reply->error() != QNetworkReply::NoError) {
            emit error(tr("Search failed: %1").arg(reply->errorString()));
            return;
        }
        QVariantList out;
        const QJsonArray data = QJsonDocument::fromJson(reply->readAll()).object().value("data").toArray();
        for (const auto &v : data) {
            const QJsonObject a = v.toObject().value("attributes").toObject();
            const QJsonArray files = a.value("files").toArray();
            if (files.isEmpty())
                continue;
            const QJsonObject file = files.first().toObject();
            out.append(QVariantMap{
                {"fileId", file.value("file_id").toInt()},
                {"name", a.value("release").toString().isEmpty() ? file.value("file_name").toString() : a.value("release").toString()},
                {"language", a.value("language").toString()},
                {"downloads", a.value("download_count").toInt()},
                {"hearingImpaired", a.value("hearing_impaired").toBool()},
                {"hashMatch", a.value("moviehash_match").toBool()},
            });
        }
        std::stable_sort(out.begin(), out.end(), [](const QVariant &x, const QVariant &y) {
            const QVariantMap a = x.toMap(), b = y.toMap();
            if (a.value("hashMatch") != b.value("hashMatch"))
                return a.value("hashMatch").toBool();
            return a.value("downloads").toInt() > b.value("downloads").toInt();
        });
        emit results(out);
    });
}

void OpenSubtitlesClient::withToken(std::function<void()> next)
{
    const QString user = m_settings->osUser().trimmed();
    if (!m_token.isEmpty() || user.isEmpty()) {
        next();
        return;
    }
    const QJsonObject body{{"username", user}, {"password", m_settings->osPassword()}};
    QNetworkReply *reply = m_nam.post(request("/login"), QJsonDocument(body).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply, next]() {
        reply->deleteLater();
        const QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
        m_token = o.value("token").toString();
        const QString base = o.value("base_url").toString();
        if (!base.isEmpty())
            m_baseUrl = QStringLiteral("https://%1/api/v1").arg(base);
        if (m_token.isEmpty())
            emit error(tr("OpenSubtitles login failed, trying anonymously"));
        next();
    });
}

void OpenSubtitlesClient::download(int fileId, const QString &videoPath, const QString &language)
{
    setBusy(true);
    withToken([this, fileId, videoPath, language]() { doDownload(fileId, videoPath, language); });
}

void OpenSubtitlesClient::doDownload(int fileId, const QString &videoPath, const QString &language)
{
    const QJsonObject body{{"file_id", fileId}};
    QNetworkReply *reply = m_nam.post(request("/download"), QJsonDocument(body).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply, videoPath, language]() {
        reply->deleteLater();
        const QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
        const QString link = o.value("link").toString();
        if (link.isEmpty()) {
            setBusy(false);
            const QString msg = o.value("message").toString();
            emit error(msg.isEmpty() ? tr("Download failed") : msg);
            return;
        }
        QString ext = QFileInfo(o.value("file_name").toString()).suffix().toLower();
        if (ext.isEmpty())
            ext = "srt";

        QNetworkRequest req{QUrl(link)};
        req.setRawHeader("User-Agent", kUserAgent);
        QNetworkReply *file = m_nam.get(req);
        connect(file, &QNetworkReply::finished, this, [this, file, videoPath, language, ext]() {
            file->deleteLater();
            setBusy(false);
            if (file->error() != QNetworkReply::NoError) {
                emit error(tr("Download failed: %1").arg(file->errorString()));
                return;
            }
            const QByteArray data = file->readAll();
            const QFileInfo vi(videoPath);
            const QString name = QStringLiteral("%1.%2.%3").arg(vi.completeBaseName(), language.isEmpty() ? "sub" : language, ext);
            // Prefer next to the video; fall back to our cache for read-only media.
            QStringList targets{vi.absoluteDir().filePath(name)};
            const QString cache = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + "/subtitles";
            QDir().mkpath(cache);
            targets << QDir(cache).filePath(name);
            for (const QString &t : targets) {
                QSaveFile out(t);
                if (out.open(QIODevice::WriteOnly) && out.write(data) == data.size() && out.commit()) {
                    emit downloaded(t);
                    return;
                }
            }
            emit error(tr("Could not save subtitle file"));
        });
    });
}
