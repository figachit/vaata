#include "TrailerResolver.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>
#include <QTimer>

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
            (f.value("vcodec").toString() == QLatin1String("none") ? s.audio : s.video) = f.value("url").toString();
        }
    } else {
        s.video = info.value("url").toString();
    }
    s.userAgent = info.value("http_headers").toObject().value("User-Agent").toString();
    return s;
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
    // Up to 1080p; AV1 last, the Steam Deck can't decode it in hardware.
    p->start(exe,
             {"--no-playlist", "--no-warnings", "-j", "-f", "bv*[height<=1080][vcodec!^=av01]+ba/b[height<=1080]/bv*+ba/b",
              "https://www.youtube.com/watch?v=" + key});
}
