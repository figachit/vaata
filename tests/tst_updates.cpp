#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QSettings>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

#include "FakeNetwork.h"
#include "Updates.h"
#include "core/AppSettings.h"

namespace {
const QString monitorPath = QStringLiteral("/org/freedesktop/portal/Flatpak/update_monitor/1");

class FakeMonitor : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.portal.Flatpak.UpdateMonitor")
public:
    using QObject::QObject;
    QList<QVariantMap> answers;
    int updates = 0;
    static void send(const QVariantMap &info)
    {
        QDBusMessage m = QDBusMessage::createSignal(monitorPath, "org.freedesktop.portal.Flatpak.UpdateMonitor", "Progress");
        m << info;
        QDBusConnection(QStringLiteral("portal")).send(m);
    }
public slots:
    void Update(const QString &, const QVariantMap &)
    {
        ++updates;
        for (const QVariantMap &a : std::as_const(answers))
            send(a);
    }
};

class FakePortal : public QObject, protected QDBusContext {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.portal.Flatpak")
public:
    using QObject::QObject;
    bool refuse = false;
    int monitors = 0;
public slots:
    QDBusObjectPath CreateUpdateMonitor(const QVariantMap &)
    {
        if (refuse)
            sendErrorReply(QDBusError::Failed, "no");
        ++monitors;
        return QDBusObjectPath(monitorPath);
    }
};

QVariantMap running(uint op, uint ops, uint progress)
{
    return {{"op", op}, {"n_ops", ops}, {"progress", progress}, {"status", 0U}};
}
QVariantMap ended(uint status)
{
    return {{"status", status}};
}
QVariantMap failed(const QString &name)
{
    return {{"status", 3U}, {"error", name}, {"error_message", "text"}};
}
} // namespace

class TstUpdates : public QObject {
    Q_OBJECT
    QTemporaryDir m_config;
    FakePortal m_portal;
    FakeMonitor m_monitor;
    FakeNam m_nam;

    void offer(const QByteArray &version)
    {
        m_nam.handler = [version](const QNetworkRequest &) { return FakeResponse{200, version}; };
    }

private slots:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);
        QCoreApplication::setOrganizationName(QStringLiteral("vaata-tests"));
        QSettings::setPath(QSettings::NativeFormat, QSettings::UserScope, m_config.path());
        QVERIFY2(QDBusConnection::sessionBus().isConnected(), "needs dbus-run-session");
        QDBusConnection bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "portal");
        QVERIFY2(bus.registerService("org.freedesktop.portal.Flatpak"), "needs a bus of its own");
        QVERIFY(bus.registerObject("/org/freedesktop/portal/Flatpak", &m_portal, QDBusConnection::ExportAllSlots));
        QVERIFY(bus.registerObject(monitorPath, &m_monitor, QDBusConnection::ExportAllSlots));
    }
    void init()
    {
        QSettings().clear();
        m_portal.refuse = false;
        m_portal.monitors = m_monitor.updates = 0;
        m_monitor.answers.clear();
        m_nam.requests.clear();
        offer("1.0.0-alpha.2\n");
    }

    void newerFollowsSemanticVersioning_data()
    {
        QTest::addColumn<QString>("a");
        QTest::addColumn<QString>("b");
        QTest::addColumn<bool>("newer");
        const auto row = [](const char *a, const char *b, bool newer) { QTest::addRow("%s > %s", a, b) << a << b << newer; };
        row("1.0.0-alpha.2", "1.0.0-alpha.1", true);
        row("1.0.0-alpha.10", "1.0.0-alpha.9", true);
        row("1.0.0-alpha.9", "1.0.0-alpha.10", false);
        row("1.0.0", "1.0.0-alpha.9", true);
        row("1.0.0-alpha.9", "1.0.0", false);
        row("1.0.0", "1.0.0", false);
        row("1.0.0-beta.1", "1.0.0-alpha.7", true);
        row("1.0.0-alpha.1", "1.0.0-alpha", true);
        row("1.10.0", "1.9.9", true);
        row("1.0.1", "1.1.0-alpha.1", false);
    }
    void newerFollowsSemanticVersioning()
    {
        QFETCH(QString, a);
        QFETCH(QString, b);
        QTEST(Updates::newer(a, b), "newer");
    }

    void checkFindsANewVersion_data()
    {
        QTest::addColumn<int>("status");
        QTest::addColumn<QByteArray>("body");
        QTest::addColumn<QString>("state");
        QTest::addColumn<QString>("version");
        QTest::newRow("newer") << 200 << QByteArray("1.0.0-alpha.2\n") << "available" << "1.0.0-alpha.2";
        QTest::newRow("same") << 200 << QByteArray("1.0.0-alpha.1") << "current" << "";
        QTest::newRow("older") << 200 << QByteArray("0.9.0") << "current" << "";
        QTest::newRow("a login page") << 200 << QByteArray("<html>Sign in to Wi-Fi</html>") << "unreachable" << "";
        QTest::newRow("huge") << 200 << QByteArray("9.0.0-").append(QByteArray(5000, 'a')) << "unreachable" << "";
        QTest::newRow("empty") << 200 << QByteArray() << "unreachable" << "";
        QTest::newRow("missing") << 404 << QByteArray("9.0.0") << "unreachable" << "";
    }
    void checkFindsANewVersion()
    {
        QFETCH(int, status);
        QFETCH(QByteArray, body);
        QFETCH(QString, version);
        m_nam.handler = [&](const QNetworkRequest &) {
            return FakeResponse{status, body, status == 200 ? QNetworkReply::NoError : QNetworkReply::ContentNotFoundError};
        };
        AppSettings settings;
        Updates u(&settings, "https://example.test/flatpak", "1.0.0-alpha.1", &m_nam);
        QVERIFY(u.supported());
        u.check();
        QCOMPARE(u.state(), "checking");
        u.check();
        QTRY_VERIFY(u.state() != "checking");
        QTEST(u.state(), "state");
        QCOMPARE(u.version(), version);
        QCOMPARE(m_nam.requests.size(), 1);
        QCOMPARE(m_nam.requests.first().url(), QUrl("https://example.test/flatpak/version"));
    }

    void aCopyWithNoUpdateAddressDoesNothing()
    {
        AppSettings settings;
        Updates u(&settings, "", "1.0.0-alpha.1", &m_nam);
        QVERIFY(!u.supported());
        u.check();
        u.install();
        QCOMPARE(u.state(), "");
        QTest::qWait(50);
        QVERIFY(m_nam.requests.isEmpty());
        QCOMPARE(m_portal.monitors, 0);
    }

    void installs()
    {
        m_monitor.answers = {running(0, 2, 0), running(0, 2, 50), running(1, 2, 50), ended(2)};
        AppSettings settings;
        Updates u(&settings, "https://example.test", "1.0.0-alpha.1", &m_nam);
        u.check();
        QTRY_COMPARE(u.state(), "available");
        QSignalSpy finished(&u, &Updates::finished);
        QList<int> seen;
        connect(&u, &Updates::changed, &u, [&]() {
            if (u.state() == "installing" && (seen.isEmpty() || seen.last() != u.progress()))
                seen.append(u.progress());
        });
        u.install();
        QCOMPARE(u.state(), "asking");
        u.install();
        QTRY_COMPARE(finished.size(), 1);
        QCOMPARE(finished[0][0].toString(), "installed");
        QCOMPARE(u.state(), "installed");
        QCOMPARE(seen, (QList<int>{0, 25, 75}));
        QCOMPARE(settings.updatesAllowed(), "yes");
        QCOMPARE(m_monitor.updates, 1);
        // Nothing left to look for or install until the app is opened again.
        u.check();
        u.install();
        QCOMPARE(u.state(), "installed");
        QCOMPARE(m_monitor.updates, 1);
    }

    void refusals_data()
    {
        QTest::addColumn<QVariantList>("answers");
        QTest::addColumn<QString>("allowedBefore");
        QTest::addColumn<QString>("result");
        QTest::addColumn<QString>("allowed");
        const QString dbus = QStringLiteral("org.freedesktop.DBus.Error.");
        QTest::newRow("nothing new") << QVariantList{ended(1)} << "" << "nothing" << "yes";
        QTest::newRow("denied") << QVariantList{failed(dbus + "AccessDenied")} << "" << "denied" << "no";
        QTest::newRow("can't ask") << QVariantList{failed(dbus + "NotSupported")} << "" << "refused" << "";
        QTest::newRow("needs new permissions") << QVariantList{failed(dbus + "NotSupported")} << "yes" << "refused" << "yes";
        QTest::newRow("download broke") << QVariantList{running(0, 1, 40), failed(dbus + "Failed")} << "" << "failed" << "yes";
    }
    void refusals()
    {
        QFETCH(QVariantList, answers);
        QFETCH(QString, allowedBefore);
        for (const QVariant &a : std::as_const(answers))
            m_monitor.answers.append(a.toMap());
        AppSettings settings;
        settings.setUpdatesAllowed(allowedBefore);
        Updates u(&settings, "https://example.test", "1.0.0-alpha.1", &m_nam);
        u.check();
        QTRY_COMPARE(u.state(), "available");
        QSignalSpy finished(&u, &Updates::finished);
        u.install();
        QTRY_COMPARE(finished.size(), 1);
        QTEST(finished[0][0].toString(), "result");
        QTEST(settings.updatesAllowed(), "allowed");
        QCOMPARE(u.state(), "available");
        m_monitor.answers = {running(0, 1, 0), ended(2)};
        u.install();
        QTRY_COMPARE(u.state(), "installed");
        QCOMPARE(m_portal.monitors, 1);
    }

    void noPortalIsAFailure()
    {
        m_portal.refuse = true;
        AppSettings settings;
        Updates u(&settings, "https://example.test", "1.0.0-alpha.1", &m_nam);
        QSignalSpy finished(&u, &Updates::finished);
        u.install();
        QTRY_COMPARE(finished.size(), 1);
        QCOMPARE(finished[0][0].toString(), "failed");
        QCOMPARE(u.state(), "");
        m_portal.refuse = false;
        m_monitor.answers = {ended(1)};
        u.install();
        QTRY_COMPARE(finished.size(), 2);
        QCOMPARE(finished[1][0].toString(), "nothing");
    }
};

QTEST_GUILESS_MAIN(TstUpdates)
#include "tst_updates.moc"
