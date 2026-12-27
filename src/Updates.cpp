#include "Updates.h"
#include "core/AppSettings.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDebug>
#include <QFile>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QVersionNumber>

namespace {
constexpr char service[] = "org.freedesktop.portal.Flatpak";
constexpr char monitorInterface[] = "org.freedesktop.portal.Flatpak.UpdateMonitor";
} // namespace

Updates::Updates(AppSettings *settings, const QString &url, const QString &current, QNetworkAccessManager *nam, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
    , m_url(url)
    , m_current(current)
    , m_nam(nam)
{
}

void Updates::setState(const QString &state)
{
    m_state = state;
    emit changed();
}

void Updates::check()
{
    if (!supported() || m_state == "checking" || m_state == "asking" || m_state == "installing" || m_state == "installed")
        return;
    setState("checking");
    QNetworkRequest request(QUrl(m_url + "/version"));
    request.setTransferTimeout(15000);
    QNetworkReply *reply = m_nam->get(request);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        if (m_state != "checking")
            return;
        static const QRegularExpression valid(QStringLiteral(R"(\A\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?\s*\z)"));
        const QString found = QString::fromLatin1(reply->read(64));
        const bool ok = reply->error() == QNetworkReply::NoError && reply->atEnd() && valid.match(found).hasMatch();
        m_version = ok && newer(found.trimmed(), m_current) ? found.trimmed() : QString();
        setState(!ok ? "unreachable" : m_version.isEmpty() ? "current" : "available");
    });
}

bool Updates::newer(const QString &a, const QString &b)
{
    qsizetype endA = 0, endB = 0;
    const QVersionNumber numberA = QVersionNumber::fromString(a, &endA), numberB = QVersionNumber::fromString(b, &endB);
    if (numberA != numberB)
        return numberA > numberB;
    const QString preA = a.mid(endA + 1), preB = b.mid(endB + 1);
    if (preA.isEmpty() || preB.isEmpty())
        return preA.isEmpty() && !preB.isEmpty();
    const QStringList partsA = preA.split('.'), partsB = preB.split('.');
    for (qsizetype i = 0; i < qMin(partsA.size(), partsB.size()); ++i) {
        if (partsA[i] == partsB[i])
            continue;
        bool isNumberA = false, isNumberB = false;
        const int nA = partsA[i].toInt(&isNumberA), nB = partsB[i].toInt(&isNumberB);
        if (isNumberA && isNumberB)
            return nA > nB;
        return isNumberA != isNumberB ? isNumberB : partsA[i] > partsB[i];
    }
    return partsA.size() > partsB.size();
}

void Updates::install()
{
    if (!supported() || m_state == "asking" || m_state == "installing" || m_state == "installed")
        return;
    m_before = m_state == "checking" ? QString() : m_state;
    m_progress = 0;
    setState("asking");
    if (!m_monitor.isEmpty()) {
        startUpdate();
        return;
    }
    QDBusMessage msg = QDBusMessage::createMethodCall(service, "/org/freedesktop/portal/Flatpak", service, "CreateUpdateMonitor");
    msg << QVariantMap();
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QDBusObjectPath> reply = *w;
        if (reply.isError()) {
            qWarning() << "No update monitor:" << reply.error().message();
            end("failed");
            return;
        }
        m_monitor = reply.value().path();
        QDBusConnection::sessionBus().connect(service, m_monitor, monitorInterface, "Progress", this,
                                              SLOT(onProgress(QVariantMap)));
        startUpdate();
    });
}

void Updates::startUpdate()
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, m_monitor, monitorInterface, "Update");
    msg << QString() << QVariantMap();
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        if (!w->isError())
            return;
        qWarning() << "Update failed:" << w->error().message();
        end("failed");
    });
} // NOLINT(clang-analyzer-cplusplus.NewDeleteLeaks): the watcher is the object's child and deletes itself when done

void Updates::onProgress(const QVariantMap &info)
{
    if (m_state != "asking" && m_state != "installing")
        return;
    enum Status { Running, Empty, Done, Failed };
    const uint status = info.value("status").toUInt();
    if (status == Failed) {
        const QString error = info.value("error").toString();
        qWarning() << "Update failed:" << error << info.value("error_message").toString();
        if (error.endsWith("AccessDenied")) {
            m_settings->setUpdatesAllowed("no");
            end("denied");
        } else {
            end(error.endsWith("NotSupported") ? "refused" : "failed");
        }
        return;
    }
    m_settings->setUpdatesAllowed("yes"); // Flatpak only gets here once allowed
    if (status == Running) {
        const int steps = qMax(1, info.value("n_ops").toInt());
        m_progress = (info.value("op").toInt() * 100 + info.value("progress").toInt()) / steps;
        setState("installing");
    } else {
        end(status == Done ? "installed" : "nothing");
    }
}

void Updates::end(const QString &outcome)
{
    // Flatpak leaves this file when another program, such as Discover, has updated the app.
    const QString result = outcome == "nothing" && QFile::exists("/app/.updated") ? QStringLiteral("installed") : outcome;
    setState(result == "installed" ? result : m_before);
    emit finished(result);
}
