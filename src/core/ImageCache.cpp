#include "ImageCache.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QNetworkReply>
#include <QSaveFile>
#include <QUrl>
#include <utility>

namespace {
constexpr int kMaxInFlight = 4;
}

ImageCache::ImageCache(QNetworkAccessManager *nam, const QString &dir, QObject *parent)
    : QObject(parent)
    , m_nam(nam)
    , m_dir(dir)
{
    QDir().mkpath(m_dir);
}

QString ImageCache::localPathFor(const QString &url) const
{
    // "https://image.tmdb.org/t/p/w342/abc.jpg" -> "<dir>/w342_abc.jpg"
    const QUrl u(url);
    const QStringList parts = u.path().split('/', Qt::SkipEmptyParts);
    QString name;
    if (parts.size() >= 2)
        name = parts[parts.size() - 2] + "_" + parts.last();
    else
        name = QString::fromLatin1(QCryptographicHash::hash(url.toUtf8(), QCryptographicHash::Sha1).toHex()) + ".img";
    return QDir(m_dir).filePath(name);
}

void ImageCache::fetch(const QString &url, Callback cb, bool urgent)
{
    if (url.isEmpty()) {
        cb({});
        return;
    }
    const QString local = localPathFor(url);
    if (QFileInfo(local).size() > 0) {
        cb(local);
        return;
    }
    auto &waiters = m_waiting[url];
    waiters.append(std::move(cb));
    if (waiters.size() == 1) {
        if (urgent)
            m_queue.prepend(url);
        else
            m_queue.enqueue(url);
        pump();
    } else if (urgent && m_queue.removeOne(url)) { // still waiting, not running
        m_queue.prepend(url);
    }
}

void ImageCache::dropQueued()
{
    const QList<QString> urls = std::exchange(m_queue, {});
    for (const QString &url : urls) {
        const auto callbacks = m_waiting.take(url);
        for (const auto &cb : callbacks)
            cb({});
    }
}

void ImageCache::pump()
{
    while (m_inFlight < kMaxInFlight && !m_queue.isEmpty()) {
        const QString url = m_queue.dequeue();
        QNetworkRequest req{QUrl(url)};
        req.setTransferTimeout(20000);
        ++m_inFlight;
        QNetworkReply *reply = m_nam->get(req);
        connect(reply, &QNetworkReply::finished, this, [this, reply, url]() {
            reply->deleteLater();
            --m_inFlight;
            QString result;
            if (reply->error() == QNetworkReply::NoError) {
                const QString local = localPathFor(url);
                QSaveFile f(local);
                if (f.open(QIODevice::WriteOnly)) {
                    f.write(reply->readAll());
                    if (f.commit())
                        result = local;
                }
            }
            const auto callbacks = m_waiting.take(url);
            for (const auto &cb : callbacks)
                cb(result);
            pump();
        });
    }
}
