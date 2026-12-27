#pragma once

#include <QHash>
#include <QNetworkAccessManager>
#include <QObject>
#include <QQueue>
#include <QThreadPool>
#include <functional>

class ImageCache : public QObject {
    Q_OBJECT
public:
    using Callback = std::function<void(const QString &localPath)>;

    ImageCache(QNetworkAccessManager *nam, const QString &dir, QObject *parent = nullptr);

    void fetch(const QString &url, Callback cb, bool urgent = false);
    QString localPathFor(const QString &url) const;
    void dropQueued();

private:
    void pump();
    void done(const QString &url, const QString &local);

    QNetworkAccessManager *m_nam;
    QString m_dir;
    QQueue<QString> m_queue;
    QHash<QString, QList<Callback>> m_waiting;
    int m_inFlight = 0;
    QThreadPool m_saving;
};
