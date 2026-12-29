#pragma once

#include <QDBusConnection>
#include <QElapsedTimer>
#include <QObject>
#include <QVariantMap>

class MediaPlayerAdaptor;

// Media keys, the desktop's panel and KDE Connect (MPRIS). On the bus only while something plays, or an idle Vaata
// would take the keys from a music player.
class MediaControls : public QObject {
    Q_OBJECT
    // id, title, from, cover, duration, paused, speed, volume (1 = 100%), next, previous
    Q_PROPERTY(QVariantMap now READ now WRITE setNow NOTIFY nowChanged)
    Q_PROPERTY(double position READ position WRITE setPosition NOTIFY positionChanged)
public:
    explicit MediaControls(const QDBusConnection &bus = QDBusConnection::sessionBus(), QObject *parent = nullptr);
    ~MediaControls() override;

    QVariantMap now() const { return m_now; }
    void setNow(const QVariantMap &now);
    double position() const { return m_position; }
    void setPosition(double seconds);

signals:
    void nowChanged();
    void positionChanged();
    // play, pause, playPause, stop, next, previous, seek (seconds from here), position (seconds), volume
    void asked(const QString &action, double value);

private:
    void announce();

    QDBusConnection m_bus;
    MediaPlayerAdaptor *m_player;
    QVariantMap m_now;
    QVariantMap m_sent;
    double m_position = 0;
    QElapsedTimer m_positionAge;
    bool m_shown = false;
};
