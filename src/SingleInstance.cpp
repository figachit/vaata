#include "SingleInstance.h"

#include <QCryptographicHash>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDir>

namespace {
constexpr QLatin1StringView kPath("/Vaata");
constexpr QLatin1StringView kInterface("io.github.figachit.Vaata");
} // namespace

// A Flatpak may own names under its own ID without asking for it. The folder is part of the name, so a test or a development
// build with a library of its own still starts beside the installed app.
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
    QDBusMessage call = QDBusMessage::createMethodCall(m_name, kPath, kInterface, QStringLiteral("activate"));
    call.setArguments({token});
    if (m_bus.call(call, QDBus::Block, timeoutMs).type() == QDBusMessage::ReplyMessage)
        return false;
    // No answer: it was closing (opened again right after quitting) and may be gone now.
    return m_bus.registerService(m_name);
}
