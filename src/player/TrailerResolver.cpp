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
        emit resolved(key, {}, {}, {}, tr("yt-dlp is not installed"));
        return;
    }
    auto *p = new QProcess(this);
    m_proc = p;
    connect(p, &QProcess::finished, this, [this, p, key](int code, QProcess::ExitStatus status) {
        p->deleteLater();
        const QJsonObject info = QJsonDocument::fromJson(p->readAllStandardOutput()).object();
        if (status != QProcess::NormalExit || code != 0 || info.isEmpty()) {
            const QString err = QString::fromUtf8(p->readAllStandardError()).trimmed().section('\n', -1);
            emit resolved(key, {}, {}, {}, err.isEmpty() ? tr("Trailer couldn't load") : err);
            return;
        }
        const Streams s = streamsFrom(info);
        emit resolved(key, s.video, s.audio, s.userAgent, s.video.isEmpty() ? tr("Trailer couldn't load") : QString());
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, key](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart)
            return;
        p->deleteLater();
        emit resolved(key, {}, {}, {}, tr("yt-dlp could not start"));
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
