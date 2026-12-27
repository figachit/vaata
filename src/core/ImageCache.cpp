#include "ImageCache.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QNetworkReply>
#include <QSaveFile>
#include <QUrl>
#include <QtConcurrentRun>
#include <utility>

namespace {
constexpr int kMaxInFlight = 4;

QString save(const QString &path, const QByteArray &data)
{
    QSaveFile f(path);
    return f.open(QIODevice::WriteOnly) && f.write(data) == data.size() && f.commit() ? path : QString();
}
} // namespace

ImageCache::ImageCache(QNetworkAccessManager *nam, const QString &dir, QObject *parent)
    : QObject(parent)
    , m_nam(nam)
    , m_dir(dir)
{
    QDir().mkpath(m_dir);
    m_saving.setMaxThreadCount(kMaxInFlight);
}

QString ImageCache::localPathFor(const QString &url) const
{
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
    } else if (urgent && m_queue.removeOne(url)) {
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
            if (reply->error() == QNetworkReply::NoError) {
                // QSaveFile waits for the disk: here, each picture made the page stutter.
                QtConcurrent::run(&m_saving, save, localPathFor(url), reply->readAll())
                    .then(this, [this, url](const QString &local) { done(url, local); });
            } else {
                done(url, {});
            }
            pump();
        });
    }
}

void ImageCache::done(const QString &url, const QString &local)
{
    const auto callbacks = m_waiting.take(url);
    for (const auto &cb : callbacks)
        cb(local);
}
