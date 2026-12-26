#include "OpenSubtitlesClient.h"

#include "core/AppSettings.h"
#include "core/FileHash.h"
#include "core/UrlQuery.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrlQuery>
#include <QtConcurrent>

namespace {
constexpr char kUserAgent[] = "Vaata v" VAATA_VERSION;
constexpr qint64 kMaxFile = 10 * 1024 * 1024; // the largest styled subtitles are a few MB

// "Movie.en.srt" for a downloaded file. Language and ending come from outside: one that isn't a language or a kind of
// subtitles is not used.
QString subtitleName(const QString &videoPath, const QString &language, const QString &serverName)
{
    static const QRegularExpression code(QStringLiteral("^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$"));
    static const QStringList kinds{"srt", "ass", "ssa", "vtt", "sub"};
    const QString kind = QFileInfo(serverName).suffix().toLower();
    return QStringLiteral("%1.%2.%3")
        .arg(QFileInfo(videoPath).completeBaseName(), code.match(language).hasMatch() ? language : QStringLiteral("sub"),
             kinds.contains(kind) ? kind : QStringLiteral("srt"));
}

// Saves next to what is there, never over it: "Movie.en.srt", then "Movie.en.2.srt". The file that has it; empty when it
// can't be saved here.
QString saveBeside(const QDir &dir, const QString &name, const QByteArray &data)
{
    const QFileInfo wanted(name);
    QString path = dir.filePath(name);
    for (int n = 2; QFileInfo::exists(path); ++n) {
        QFile there(path);
        if (there.size() == data.size() && there.open(QIODevice::ReadOnly) && there.readAll() == data)
            return path; // downloaded before
        path = dir.filePath(QStringLiteral("%1.%2.%3").arg(wanted.completeBaseName()).arg(n).arg(wanted.suffix()));
    }
    QSaveFile out(path);
    return out.open(QIODevice::WriteOnly) && out.write(data) == data.size() && out.commit() ? path : QString();
}
} // namespace

OpenSubtitlesClient::OpenSubtitlesClient(AppSettings *settings, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
{
    m_verifyTimer.setSingleShot(true);
    m_verifyTimer.setInterval(300);
    connect(&m_verifyTimer, &QTimer::timeout, this, &OpenSubtitlesClient::verify);
    connect(settings, &AppSettings::osApiKeyChanged, this, &OpenSubtitlesClient::configuredChanged);
    connect(settings, &AppSettings::osApiKeyChanged, &m_verifyTimer, qOverload<>(&QTimer::start));
    connect(settings, &AppSettings::osUserChanged, this, [this]() {
        m_token.clear();
        m_verifyTimer.start();
    });
    connect(settings, &AppSettings::osPasswordChanged, this, [this]() {
        m_token.clear();
        m_verifyTimer.start();
    });
}

void OpenSubtitlesClient::verify()
{
    const int serial = ++m_verifySerial;
    auto classify = [](QNetworkReply *r) { return statusOf(r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt()); };
    if (!configured()) {
        m_keyStatus = "none";
        m_loginStatus = "none";
        emit statusChanged();
        return;
    }
    m_keyStatus = "checking";
    m_loginStatus = m_settings->osUser().trimmed().isEmpty() ? "none" : "checking";
    emit statusChanged();

    // A search the server must check the key for. /infos/formats answers 200 to any key, and a repeated search is served from a
    // cache without the check; a fresh, unused IMDb id is checked, finds nothing, and comes back small.
    const quint32 probeId = QRandomGenerator::global()->bounded(50000000U, 99999999U);
    QNetworkReply *keyReply = m_nam.get(request(QStringLiteral("/subtitles?imdb_id=%1").arg(probeId)));
    connect(keyReply, &QNetworkReply::finished, this, [this, keyReply, serial, classify]() {
        keyReply->deleteLater();
        if (serial != m_verifySerial)
            return;
        m_keyStatus = classify(keyReply);
        if (m_keyStatus != "valid" && m_loginStatus == "checking")
            m_loginStatus = m_keyStatus == "invalid" ? "none" : m_keyStatus; // can't log in without a key
        emit statusChanged();
        if (m_keyStatus != "valid" || m_loginStatus != "checking")
            return;
        // Then the account, by logging in (the token is kept for downloads).
        login([this, serial, classify](QNetworkReply *reply) {
            if (serial != m_verifySerial)
                return;
            m_loginStatus = classify(reply);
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
    return languagesFor(m_settings->subtitleLanguages());
}

QString OpenSubtitlesClient::statusOf(int httpStatus)
{
    if (httpStatus >= 200 && httpStatus < 300)
        return QStringLiteral("valid");
    if (httpStatus == 401 || httpStatus == 403)
        return QStringLiteral("invalid");
    // An answer that isn't yes or no (too many requests, a server fault)
    // says nothing about the key; no answer at all means no connection.
    return httpStatus > 0 ? QStringLiteral("error") : QStringLiteral("offline");
}

QString OpenSubtitlesClient::languagesFor(const QString &setting)
{
    // API wants ISO 639-1 codes: "en,eng,de" -> "de,en"
    QStringList out;
    for (QString l : setting.split(',', Qt::SkipEmptyParts)) {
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
    return FileHash::of(path);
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
        emit error(tr("Subtitle search needs an OpenSubtitles API key. Add one in Settings."));
        return;
    }
    setBusy(true);
    const int serial = ++m_searchSerial;
    // The hash reads 128 KiB of the video: from a sleeping drive that can take
    // seconds, so it is worked out in a worker thread.
    auto *watcher = new QFutureWatcher<QString>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [=, this]() {
        watcher->deleteLater();
        if (serial == m_searchSerial)
            searchWithHash(watcher->result(), title, season, episode, serial);
    });
    watcher->setFuture(
        QtConcurrent::run([videoPath]() { return QFileInfo(videoPath).isFile() ? FileHash::of(videoPath) : QString(); }));
}

void OpenSubtitlesClient::searchWithHash(const QString &hash, const QString &title, int season, int episode, int serial)
{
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
    setExactQuery(url, q);
    req.setUrl(url);

    QNetworkReply *reply = m_nam.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply, serial]() {
        reply->deleteLater();
        if (serial != m_searchSerial)
            return; // a newer search is under way
        setBusy(false);
        if (reply->error() != QNetworkReply::NoError) {
            emit error(tr("Couldn't find subtitles. Check your connection, then try again."));
            return;
        }
        emit results(parseResults(reply->readAll()));
    });
}

QVariantList OpenSubtitlesClient::parseResults(const QByteArray &json)
{
    QVariantList out;
    const QJsonArray data = QJsonDocument::fromJson(json).object().value("data").toArray();
    for (const auto &v : data) {
        const QJsonObject a = v.toObject().value("attributes").toObject();
        const QJsonArray files = a.value("files").toArray();
        if (files.isEmpty())
            continue;
        const QJsonObject file = files.first().toObject();
        out.append(QVariantMap{
            {"fileId", file.value("file_id").toInt()},
            {"name",
             a.value("release").toString().isEmpty() ? file.value("file_name").toString() : a.value("release").toString()},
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
    return out;
}

void OpenSubtitlesClient::login(const std::function<void(QNetworkReply *)> &done)
{
    const QJsonObject body{{"username", m_settings->osUser().trimmed()}, {"password", m_settings->osPassword()}};
    QNetworkReply *reply = m_nam.post(request("/login"), QJsonDocument(body).toJson(QJsonDocument::Compact));
    // The slot object belongs to the connection, not a leak.
    // NOLINTNEXTLINE(clang-analyzer-cplusplus.NewDeleteLeaks)
    connect(reply, &QNetworkReply::finished, this, [this, reply, done]() {
        reply->deleteLater();
        const QJsonObject o = QJsonDocument::fromJson(reply->peek(reply->bytesAvailable())).object();
        m_token = o.value("token").toString();
        const QString base = o.value("base_url").toString();
        if (!base.isEmpty())
            m_baseUrl = QStringLiteral("https://%1/api/v1").arg(base);
        done(reply);
    });
}

void OpenSubtitlesClient::withToken(const std::function<void()> &next)
{
    if (!m_token.isEmpty() || m_settings->osUser().trimmed().isEmpty()) {
        next();
        return;
    }
    login([this, next](QNetworkReply *reply) {
        if (m_token.isEmpty()) {
            // No answer at all (offline, timeout) is not a wrong password.
            const bool noAnswer = reply->error() != QNetworkReply::NoError && reply->bytesAvailable() == 0;
            emit error(
                noAnswer ? tr("Couldn't sign in to OpenSubtitles. Searching without an account.")
                         : tr("Couldn't sign in to OpenSubtitles. Check your login in Settings. Searching without an account."));
        }
        next();
    });
}

void OpenSubtitlesClient::download(int fileId, const QString &videoPath, const QString &language)
{
    setBusy(true);
    withToken([this, fileId, videoPath, language]() { doDownload(fileId, videoPath, language); });
}

void OpenSubtitlesClient::doDownload(int fileId, const QString &videoPath, const QString &language, bool retry)
{
    const QJsonObject body{{"file_id", fileId}};
    QNetworkReply *reply = m_nam.post(request("/download"), QJsonDocument(body).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply, fileId, videoPath, language, retry]() {
        reply->deleteLater();
        // The login token expires after a while: log in again, once.
        if (retry && !m_token.isEmpty() && reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() == 401) {
            m_token.clear();
            withToken([this, fileId, videoPath, language]() { doDownload(fileId, videoPath, language, false); });
            return;
        }
        const bool netError = reply->error() != QNetworkReply::NoError;
        const QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
        const QString link = o.value("link").toString();
        if (link.isEmpty()) {
            setBusy(false);
            // The server's own message (e.g. the daily limit) is the most
            // useful; else the network error; else a generic one.
            QString msg = o.value("message").toString();
            if (msg.isEmpty() && netError)
                msg = tr("Couldn't download the subtitles. Check your connection, then try again.");
            emit error(msg.isEmpty() ? tr("Couldn't download the subtitles. Try again in a moment.") : msg);
            return;
        }
        const QString name = subtitleName(videoPath, language, o.value("file_name").toString());

        QNetworkRequest req{QUrl(link)};
        req.setRawHeader("User-Agent", kUserAgent);
        req.setTransferTimeout(m_downloadTimeoutMs);
        QNetworkReply *file = m_nam.get(req);
        connect(file, &QNetworkReply::downloadProgress, file, [file](qint64 received, qint64 total) {
            if (qMax(received, total) > kMaxFile)
                file->abort(); // finished() reports it as a failure
        });
        connect(file, &QNetworkReply::finished, this, [this, file, videoPath, name]() {
            file->deleteLater();
            setBusy(false);
            // (A fast download may end before its progress is told.)
            if (file->error() != QNetworkReply::NoError || file->bytesAvailable() > kMaxFile) {
                emit error(tr("Couldn't download the subtitles. Check your connection, then try again."));
                return;
            }
            const QByteArray data = file->readAll();
            // Prefer next to the video; fall back to our cache for read-only media.
            const QString cache = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + "/subtitles";
            QDir().mkpath(cache);
            for (const QDir &dir : {QFileInfo(videoPath).absoluteDir(), QDir(cache)}) {
                const QString saved = saveBeside(dir, name, data);
                if (!saved.isEmpty()) {
                    emit downloaded(saved);
                    return;
                }
            }
            emit error(tr("Couldn't save the subtitles. The drive may be full."));
        });
    });
}
