#pragma once

#include <QFutureWatcher>
#include <QImage>
#include <QObject>
#include <QThreadPool>
#include <QTimer>
#include <memory>
#include <optional>

// Pictures of a film while seeking: one at a time, always for the newest wish.
class SeekFrames : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString source READ source NOTIFY sourceChanged)

public:
    explicit SeekFrames(QObject *parent = nullptr, int restMs = 10000);

    Q_INVOKABLE void want(const QString &path, double seconds, int width);
    Q_INVOKABLE void clear();
    Q_INVOKABLE void close();
    QString source() const;
    QImage image() const { return m_image; }

signals:
    void sourceChanged();

private:
    struct Wish {
        QString path;
        double seconds = 0;
        int width = 0;
        bool operator==(const Wish &) const = default;
    };
    struct Film;
    void next();
    void finished();
    void letGo();

    std::shared_ptr<Film> m_film; // only touched on the pool's one thread
    QFutureWatcher<QImage> m_watcher;
    std::optional<Wish> m_last;
    std::optional<Wish> m_next;
    QTimer m_gap;
    QTimer m_rest;
    QImage m_image;
    int m_number = 0;
    bool m_busy = false;
    bool m_late = false;
    QThreadPool m_pool;
};
