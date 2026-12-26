#include "TrailerResolver.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QStandardPaths>
#include <QTimer>
#include <QVariantMap>

namespace {
QString ytDlp()
{
    QString bundled = QCoreApplication::applicationDirPath() + "/yt-dlp";
    if (QFileInfo::exists(bundled))
        return bundled;
    return QStandardPaths::findExecutable("yt-dlp");
}
} // namespace

TrailerResolver::TrailerResolver(QObject *parent)
    : QObject(parent)
{
}

TrailerResolver::Streams TrailerResolver::streamsFrom(const QJsonObject &info)
{
    Streams s;
    const QJsonArray parts = info.value("requested_formats").toArray();
    if (parts.size() >= 2) {
        for (const auto &v : parts) {
            const QJsonObject f = v.toObject();
            const bool audioOnly = f.value("vcodec").toString() == QLatin1String("none");
            (audioOnly ? s.audio : s.video) = f.value("url").toString();
            if (!audioOnly)
                s.height = f.value("height").toInt();
        }
    } else {
        s.video = info.value("url").toString();
    }
    if (parts.size() < 2)
        s.height = info.value("height").toInt();
    s.userAgent = info.value("http_headers").toObject().value("User-Agent").toString();
    return s;
}

QVariantList TrailerResolver::captionsFrom(const QJsonObject &info)
{
    // Of a track's files, WebVTT is what mpv reads without help.
    const auto pick = [](const QJsonArray &files) {
        QString url;
        for (const auto &v : files) {
            const QJsonObject f = v.toObject();
            if (f.value("ext").toString() == QLatin1String("vtt"))
                return f.value("url").toString();
            if (url.isEmpty())
                url = f.value("url").toString();
        }
        return url;
    };
    QVariantList out;
    QStringList seen;
    const QJsonObject manual = info.value("subtitles").toObject();
    for (auto it = manual.begin(); it != manual.end(); ++it) {
        const QString url = pick(it.value().toArray());
        if (!url.isEmpty()) {
            // The key can carry a region or a track id ("en-US", "en-US-eEY6OEpapPo"): the first part is the language.
            out.push_back(QVariantMap{{"lang", it.key()}, {"code", it.key().section('-', 0, 0)}, {"url", url}, {"auto", false}});
            seen << it.key().section('-', 0, 0);
        }
    }
    // The automatic track is named "<lang>-orig" when YouTube knows the spoken language, else the video's language tag.
    const QJsonObject autos = info.value("automatic_captions").toObject();
    QString key;
    for (auto it = autos.begin(); it != autos.end() && key.isEmpty(); ++it)
        if (it.key().endsWith(QLatin1String("-orig")))
            key = it.key();
    if (key.isEmpty()) {
        const QString lang = info.value("language").toString().section('-', 0, 0);
        if (autos.contains(lang))
            key = lang;
    }
    if (!key.isEmpty()) {
        const QString lang = key.section('-', 0, 0);
        const QString url = pick(autos.value(key).toArray());
        if (!url.isEmpty() && !seen.contains(lang))
            out.push_back(QVariantMap{{"lang", lang + QStringLiteral("-auto")}, {"code", lang}, {"url", url}, {"auto", true}});
    }
    return out;
}

QVariantList TrailerResolver::qualitiesFrom(const QJsonObject &info)
{
    if (info.value("requested_formats").toArray().size() < 2)
        return {};
    QMap<int, QJsonObject> best; // height -> the stream with the most bitrate
    const QJsonArray formats = info.value("formats").toArray();
    for (const auto &v : formats) {
        const QJsonObject f = v.toObject();
        const int h = f.value("height").toInt();
        const QString vc = f.value("vcodec").toString();
        if (h <= 0 || h > 1080 || vc == QLatin1String("none") || vc.startsWith(QLatin1String("av01"))
            || f.value("acodec").toString() != QLatin1String("none")
            || !f.value("protocol").toString().startsWith(QLatin1String("http")) || f.value("url").toString().isEmpty())
            continue;
        if (!best.contains(h) || f.value("tbr").toDouble() > best.value(h).value("tbr").toDouble())
            best.insert(h, f);
    }
    QVariantList out;
    for (auto it = best.constEnd(); it != best.constBegin();) {
        --it;
        out.push_back(QVariantMap{{"height", it.key()}, {"url", it.value().value("url").toString()}});
    }
    return out;
}

void TrailerResolver::cancel()
{
    if (m_proc) {
        m_proc->disconnect(this);
        m_proc->kill();
        m_proc->deleteLater();
    }
}

void TrailerResolver::resolve(const QString &key)
{
    cancel();
    const QString exe = ytDlp();
    if (exe.isEmpty()) {
        emit resolved(key, {}, {}, {}, tr("Can't play trailers on this device."));
        return;
    }
    auto *p = new QProcess(this);
    m_proc = p;
    connect(p, &QProcess::finished, this, [this, p, key](int code, QProcess::ExitStatus status) {
        p->deleteLater();
        const QJsonObject info = QJsonDocument::fromJson(p->readAllStandardOutput()).object();
        if (status != QProcess::NormalExit || code != 0 || info.isEmpty()) {
            emit resolved(key, {}, {}, {}, tr("Couldn't load the trailer. Check your connection and try again."));
            return;
        }
        const Streams s = streamsFrom(info);
        emit detailsResolved(key, captionsFrom(info), qualitiesFrom(info), s.height);
        emit resolved(key, s.video, s.audio, s.userAgent,
                      s.video.isEmpty() ? tr("Couldn't load the trailer. Check your connection and try again.") : QString());
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, key](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart)
            return;
        p->deleteLater();
        emit resolved(key, {}, {}, {}, tr("Can't play trailers right now. Try again later."));
    });
    // A stalled network must not leave the page waiting forever.
    QTimer::singleShot(60000, p, [p]() {
        if (p->state() != QProcess::NotRunning)
            p->kill(); // finished() reports it as a failure
    });
    // The user's own yt-dlp settings and plugins are in reach (the home folder is open to the app) and not meant for it.
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("YTDLP_NO_PLUGINS"), QStringLiteral("1"));
    p->setProcessEnvironment(env);
    // Up to 1080p; AV1 last, the Steam Deck can't decode it in hardware.
    p->start(exe,
             {"--ignore-config", "--no-playlist", "--no-warnings", "-j", "-f",
              "bv*[height<=1080][vcodec!^=av01]+ba/b[height<=1080]/bv*+ba/b", "https://www.youtube.com/watch?v=" + key});
}
