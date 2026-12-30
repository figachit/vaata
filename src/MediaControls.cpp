#include "MediaControls.h"
#include "core/AppInfo.h"

#include <QDBusAbstractAdaptor>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QGuiApplication>
#include <cmath>

namespace {
constexpr QLatin1StringView kPath("/org/mpris/MediaPlayer2");
constexpr QLatin1StringView kPlayer("org.mpris.MediaPlayer2.Player");
// The one name a Flatpak may own without a permission.
constexpr QLatin1StringView kService("org.mpris.MediaPlayer2.io.github.figachit.Vaata");

qlonglong micros(double seconds)
{
    return qRound64(seconds * 1e6);
}
} // namespace

// clazy:excludeall=qproperty-without-notify  D-Bus has its own signal for changes, sent by announce().
class MediaRootAdaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
    Q_PROPERTY(QString Identity READ identity CONSTANT)
    Q_PROPERTY(QString DesktopEntry READ desktopEntry CONSTANT)
    Q_PROPERTY(bool CanQuit READ no CONSTANT)
    Q_PROPERTY(bool CanRaise READ no CONSTANT)
    Q_PROPERTY(bool HasTrackList READ no CONSTANT)
    Q_PROPERTY(QStringList SupportedUriSchemes READ none CONSTANT)
    Q_PROPERTY(QStringList SupportedMimeTypes READ none CONSTANT)
public:
    explicit MediaRootAdaptor(QObject *parent)
        : QDBusAbstractAdaptor(parent)
    {
    }
    QString identity() const { return QString::fromLatin1(kAppName); }
    QString desktopEntry() const { return QGuiApplication::desktopFileName(); }
    bool no() const { return false; }
    QStringList none() const { return {}; }
public slots:
    void Raise() { }
    void Quit() { }
};

class MediaPlayerAdaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
    Q_PROPERTY(QString PlaybackStatus READ status)
    Q_PROPERTY(QVariantMap Metadata READ metadata)
    Q_PROPERTY(qlonglong Position READ position)
    Q_PROPERTY(double Rate READ rate)
    Q_PROPERTY(double MinimumRate READ rate)
    Q_PROPERTY(double MaximumRate READ rate)
    Q_PROPERTY(double Volume READ volume WRITE setVolume)
    Q_PROPERTY(bool CanGoNext READ canGoNext)
    Q_PROPERTY(bool CanGoPrevious READ canGoPrevious)
    Q_PROPERTY(bool CanPlay READ yes)
    Q_PROPERTY(bool CanPause READ yes)
    Q_PROPERTY(bool CanSeek READ canSeek)
    Q_PROPERTY(bool CanControl READ yes)
public:
    explicit MediaPlayerAdaptor(MediaControls *controls)
        : QDBusAbstractAdaptor(controls)
        , m_controls(controls)
    {
    }

    QString status() const
    {
        const QVariantMap now = m_controls->now();
        return now.isEmpty()               ? QStringLiteral("Stopped")
            : now.value("paused").toBool() ? QStringLiteral("Paused")
                                           : QStringLiteral("Playing");
    }
    QDBusObjectPath track() const
    {
        return QDBusObjectPath(QStringLiteral("/io/github/figachit/Vaata/video/") + m_controls->now().value("id", 0).toString());
    }
    QVariantMap metadata() const
    {
        const QVariantMap now = m_controls->now();
        if (now.isEmpty())
            return {};
        QVariantMap m{{"mpris:trackid", QVariant::fromValue(track())}, {"xesam:title", now.value("title").toString()}};
        if (canSeek())
            m["mpris:length"] = micros(duration());
        if (const QString from = now.value("from").toString(); !from.isEmpty())
            m["xesam:artist"] = QStringList{from};
        if (const QString cover = now.value("cover").toString(); !cover.isEmpty())
            m["mpris:artUrl"] = cover;
        return m;
    }
    double duration() const { return m_controls->now().value("duration").toDouble(); }
    qlonglong position() const { return micros(m_controls->position()); }
    double rate() const { return m_controls->now().value("speed", 1.0).toDouble(); }
    double volume() const { return m_controls->now().value("volume", 1.0).toDouble(); }
    void setVolume(double volume)
    {
        if (std::isfinite(volume))
            emit m_controls->asked(QStringLiteral("volume"), volume);
    }
    bool canGoNext() const { return m_controls->now().value("next").toBool(); }
    bool canGoPrevious() const { return m_controls->now().value("previous").toBool(); }
    bool canSeek() const { return duration() > 0; }
    bool yes() const { return true; }

public slots:
    void Play() { emit m_controls->asked(QStringLiteral("play"), 0); }
    void Pause() { emit m_controls->asked(QStringLiteral("pause"), 0); }
    void PlayPause() { emit m_controls->asked(QStringLiteral("playPause"), 0); }
    void Stop() { emit m_controls->asked(QStringLiteral("stop"), 0); }
    void Next()
    {
        if (canGoNext())
            emit m_controls->asked(QStringLiteral("next"), 0);
    }
    void Previous()
    {
        if (canGoPrevious())
            emit m_controls->asked(QStringLiteral("previous"), 0);
    }
    void Seek(qlonglong offset)
    {
        if (canSeek())
            emit m_controls->asked(QStringLiteral("seek"), double(offset) / 1e6);
    }
    // The track is named, so a late call can't move the next video.
    void SetPosition(const QDBusObjectPath &id, qlonglong position)
    {
        if (id == track() && canSeek() && position >= 0 && position <= micros(duration()))
            emit m_controls->asked(QStringLiteral("position"), double(position) / 1e6);
    }
    void OpenUri(const QString &) { }

signals:
    void Seeked(qlonglong position);

private:
    MediaControls *m_controls;
};

MediaControls::MediaControls(const QDBusConnection &bus, QObject *parent)
    : QObject(parent)
    , m_bus(bus)
    , m_player(new MediaPlayerAdaptor(this))
{
    new MediaRootAdaptor(this);
}

MediaControls::~MediaControls()
{
    setNow({});
}

void MediaControls::setNow(const QVariantMap &now)
{
    if (now == m_now)
        return;
    if (now.value("id") != m_now.value("id")) {
        m_position = 0;
        m_positionAge.invalidate();
    }
    m_now = now;
    emit nowChanged();
    if (m_now.isEmpty() && m_shown) {
        m_shown = false;
        m_sent.clear();
        m_bus.unregisterService(kService);
        m_bus.unregisterObject(kPath);
    } else if (!m_now.isEmpty() && !m_shown && m_bus.isConnected()) {
        m_shown = m_bus.registerObject(kPath, this) && m_bus.registerService(kService);
        if (!m_shown)
            m_bus.unregisterObject(kPath);
    }
    if (m_shown)
        announce();
}

void MediaControls::announce()
{
    QVariantMap changed;
    for (const char *name : {"PlaybackStatus", "Metadata", "Rate", "MinimumRate", "MaximumRate", "Volume", "CanGoNext",
                             "CanGoPrevious", "CanSeek"}) {
        const QVariant value = m_player->property(name);
        if (m_sent.value(QLatin1String(name)) != value)
            changed.insert(QLatin1String(name), value);
    }
    if (changed.isEmpty())
        return;
    m_sent.insert(changed);
    QDBusMessage signal = QDBusMessage::createSignal(kPath, QStringLiteral("org.freedesktop.DBus.Properties"),
                                                     QStringLiteral("PropertiesChanged"));
    signal << QString(kPlayer) << changed << QStringList();
    m_bus.send(signal);
}

// The desktop counts on by itself, so it is told only when the video isn't where that would be.
void MediaControls::setPosition(double seconds)
{
    const double passed = m_positionAge.isValid() && !m_now.value("paused").toBool()
        ? double(m_positionAge.elapsed()) / 1000 * m_player->rate()
        : 0;
    const bool jumped = std::abs(seconds - m_position - passed) > 1;
    m_position = seconds;
    m_positionAge.start();
    emit positionChanged();
    if (jumped && m_shown)
        emit m_player->Seeked(micros(seconds));
}

#include "MediaControls.moc"
