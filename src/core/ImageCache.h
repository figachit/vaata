#pragma once

#include <QHash>
#include <QNetworkAccessManager>
#include <QObject>
#include <QQueue>
#include <functional>

// Downloads remote artwork once and keeps it on disk.
class ImageCache : public QObject {
    Q_OBJECT
public:
    using Callback = std::function<void(const QString &localPath)>;

    ImageCache(QNetworkAccessManager *nam, const QString &dir, QObject *parent = nullptr);

    // Calls back with the local path (empty on failure). Immediate if cached.
    void fetch(const QString &url, Callback cb);
    QString localPathFor(const QString &url) const;
    // Forgets downloads that haven't started (their callbacks get an empty
    // path); those already running finish and stay cached.
    void dropQueued();

private:
    void pump();

    QNetworkAccessManager *m_nam;
    QString m_dir;
    QQueue<QString> m_queue;
    QHash<QString, QList<Callback>> m_waiting;
    int m_inFlight = 0;
};
