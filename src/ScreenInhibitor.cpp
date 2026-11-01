#include "ScreenInhibitor.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>

void ScreenInhibitor::setActive(bool on)
{
    if (on == active())
        return;
    QDBusInterface iface("org.freedesktop.ScreenSaver", "/org/freedesktop/ScreenSaver",
                         "org.freedesktop.ScreenSaver", QDBusConnection::sessionBus());
    if (!iface.isValid())
        return;
    if (on) {
        const QDBusReply<uint> reply = iface.call("Inhibit", "Kinazala", "Playing video");
        if (reply.isValid())
            m_cookie = reply.value();
    } else {
        iface.call("UnInhibit", m_cookie);
        m_cookie = 0;
    }
    emit activeChanged();
}
