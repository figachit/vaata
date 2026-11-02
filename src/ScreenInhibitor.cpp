#include "ScreenInhibitor.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QDebug>

void ScreenInhibitor::setActive(bool on)
{
    if (on == active())
        return;
    QDBusInterface iface("org.freedesktop.ScreenSaver", "/org/freedesktop/ScreenSaver",
                         "org.freedesktop.ScreenSaver", QDBusConnection::sessionBus());
    if (!iface.isValid()) {
        if (!on) {   // the service went away: nothing left to undo
            m_cookie = 0;
            emit activeChanged();
        }
        return;
    }
    if (on) {
        const QDBusReply<uint> reply = iface.call("Inhibit", "Kinazala", "Playing video");
        if (!reply.isValid()) {
            qWarning() << "Screen saver inhibit failed:" << reply.error().message();
            return;   // still inactive: nothing changed
        }
        m_cookie = reply.value();
    } else {
        iface.call("UnInhibit", m_cookie);
        m_cookie = 0;
    }
    emit activeChanged();
}
