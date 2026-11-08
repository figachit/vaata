#include "ScreenInhibitor.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDebug>

namespace {
QDBusMessage screenSaverCall(const QString &method)
{
    return QDBusMessage::createMethodCall("org.freedesktop.ScreenSaver", "/org/freedesktop/ScreenSaver",
                                          "org.freedesktop.ScreenSaver", method);
}
} // namespace

ScreenInhibitor::~ScreenInhibitor()
{
    if (m_held) { // no reply needed: the app is going away
        QDBusMessage msg = screenSaverCall("UnInhibit");
        msg << m_cookie;
        QDBusConnection::sessionBus().send(msg);
    }
}

void ScreenInhibitor::setActive(bool on)
{
    if (on == m_wanted)
        return;
    m_wanted = on;
    emit activeChanged();
    sync();
}

// Brings the held cookie in line with what is wanted, one call at a time, so
// a quick pause / play / pause never leaks a cookie.
void ScreenInhibitor::sync()
{
    if (m_pending)
        return; // sync() runs again when the reply arrives
    if (m_wanted && !m_held) {
        QDBusMessage msg = screenSaverCall("Inhibit");
        msg << QStringLiteral("Kinazala") << QStringLiteral("Playing video");
        m_pending = true;
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
            w->deleteLater();
            m_pending = false;
            const QDBusPendingReply<uint> reply = *w;
            if (reply.isError()) {
                qWarning() << "Screen saver inhibit failed:" << reply.error().message();
                return; // no retry: the service is missing or refused
            }
            m_held = true;
            m_cookie = reply.value();
            sync(); // perhaps no longer wanted
        });
    } else if (!m_wanted && m_held) {
        QDBusMessage msg = screenSaverCall("UnInhibit");
        msg << m_cookie;
        QDBusConnection::sessionBus().asyncCall(msg);
        m_held = false;
    }
}
