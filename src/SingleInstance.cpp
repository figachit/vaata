#include "SingleInstance.h"

#include <QCryptographicHash>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDeadlineTimer>
#include <QDir>
#include <QThread>

namespace {
constexpr QLatin1StringView kPath("/Vaata");
constexpr QLatin1StringView kInterface("io.github.figachit.Vaata");
} // namespace

// A Flatpak may own names under its own ID. With the folder in it, a test build can run beside the app.
SingleInstance::SingleInstance(const QString &dataDir, const QDBusConnection &bus)
    : m_bus(bus)
    , m_name(kInterface + QStringLiteral(".Library_")
             + QString::fromLatin1(
                 QCryptographicHash::hash(QDir::cleanPath(dataDir).toUtf8(), QCryptographicHash::Sha256).toHex().left(16)))
{
}

bool SingleInstance::claim(const QString &token, int timeoutMs)
{
    if (!m_bus.isConnected())
        return true;
    // Before the name, so whoever finds the name finds this too.
    m_bus.registerObject(kPath, this, QDBusConnection::ExportScriptableSlots);
    if (m_bus.registerService(m_name))
        return true;
    if (!m_bus.interface()->isServiceRegistered(m_name)) {
        qWarning() << "Cannot tell whether the app is open already:" << m_bus.lastError().message();
        return true;
    }
    const QDeadlineTimer deadline(timeoutMs);
    QDBusMessage call = QDBusMessage::createMethodCall(m_name, kPath, kInterface, QStringLiteral("activate"));
    call.setArguments({token});
    if (m_bus.call(call, QDBus::Block, timeoutMs).type() == QDBusMessage::ReplyMessage)
        return false;
    // One that is closing no longer answers, but keeps the name a moment longer.
    while (!m_bus.registerService(m_name)) {
        if (deadline.hasExpired())
            return false;
        QThread::msleep(20);
    }
    return true;
}
