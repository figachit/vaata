#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCall>
#include <QDBusPendingReply>
#include <QSignalSpy>
#include <QTest>

#include "MediaControls.h"

// The desktop's side: a connection of its own, as calls to one's own name don't cross the bus.
class Desktop : public QObject {
    Q_OBJECT
public:
    Desktop()
        : bus(QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("desktop")))
    {
        bus.connect(kName, kPath, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), this,
                    SLOT(onChanged(QString, QVariantMap, QStringList)));
        bus.connect(kName, kPath, kPlayer, QStringLiteral("Seeked"), this, SLOT(onSeeked(qlonglong)));
    }
    ~Desktop() override { QDBusConnection::disconnectFromBus(QStringLiteral("desktop")); }

    QDBusMessage call(const QString &interface, const QString &method, const QVariantList &args = {}) const
    {
        QDBusMessage m = QDBusMessage::createMethodCall(kName, kPath, interface, method);
        m.setArguments(args);
        const QDBusPendingCall pending = bus.asyncCall(m);
        (void)QTest::qWaitFor([&pending]() { return pending.isFinished(); });
        return pending.reply();
    }
    QDBusMessage player(const QString &method, const QVariantList &args = {}) const { return call(kPlayer, method, args); }
    QVariant get(const QString &name, const QString &interface = kPlayer) const
    {
        const QDBusMessage r = call(QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"), {interface, name});
        return r.type() == QDBusMessage::ReplyMessage ? r.arguments().value(0).value<QDBusVariant>().variant() : QVariant();
    }
    QVariantMap metadata() const { return qdbus_cast<QVariantMap>(get(QStringLiteral("Metadata"))); }

    static inline const QString kName = QStringLiteral("org.mpris.MediaPlayer2.io.github.figachit.Vaata");
    static inline const QString kPath = QStringLiteral("/org/mpris/MediaPlayer2");
    static inline const QString kPlayer = QStringLiteral("org.mpris.MediaPlayer2.Player");
    QDBusConnection bus;
    QList<QVariantMap> changes;
    QList<qlonglong> seeks;

private slots:
    void onChanged(const QString &, const QVariantMap &changed, const QStringList &) { changes.append(changed); }
    void onSeeked(qlonglong position) { seeks.append(position); }
};

class TstMediaControls : public QObject {
    Q_OBJECT

    static QVariantMap episode(const QVariantMap &extra = {})
    {
        QVariantMap now{{"id", 7},         {"title", "S1 E2 · Two"}, {"from", "Dark"}, {"cover", "file:///c/a%20b.jpg"},
                        {"duration", 100}, {"paused", false},        {"speed", 1.0},   {"volume", 0.5},
                        {"next", true},    {"previous", true}};
        now.insert(extra);
        return now;
    }

private slots:
    void initTestCase() { QVERIFY2(QDBusConnection::sessionBus().isConnected(), "needs dbus-run-session or a session bus"); }

    void onlyWhilePlaying()
    {
        const Desktop desktop;
        MediaControls controls;
        QVERIFY(!desktop.get("PlaybackStatus").isValid());
        controls.setNow(episode());
        QCOMPARE(desktop.get("PlaybackStatus").toString(), "Playing");
        controls.setNow({});
        QVERIFY(!desktop.bus.interface()->isServiceRegistered(Desktop::kName));
        QVERIFY(!desktop.get("PlaybackStatus").isValid());
        controls.setNow(episode({{"paused", true}}));
        QCOMPARE(desktop.get("PlaybackStatus").toString(), "Paused");
    }

    void saysWhatPlays()
    {
        const Desktop desktop;
        MediaControls controls;
        controls.setNow(episode());
        controls.setPosition(12.5);
        const QVariantMap m = desktop.metadata();
        QCOMPARE(m.value("xesam:title").toString(), "S1 E2 · Two");
        QCOMPARE(m.value("xesam:artist").toStringList(), QStringList{"Dark"});
        QCOMPARE(m.value("mpris:length").toLongLong(), 100'000'000);
        QCOMPARE(m.value("mpris:artUrl").toString(), "file:///c/a%20b.jpg");
        QCOMPARE(desktop.get("Position").toLongLong(), 12'500'000);
        QCOMPARE(desktop.get("Volume").toDouble(), 0.5);
        QCOMPARE(desktop.get("Identity", "org.mpris.MediaPlayer2").toString(), "Vaata");
        controls.setNow({{"id", 1}, {"title", "Heat"}});
        const QVariantMap film = desktop.metadata();
        QVERIFY(!film.contains("xesam:artist") && !film.contains("mpris:artUrl") && !film.contains("mpris:length"));
        QCOMPARE(desktop.get("CanSeek").toBool(), false);
        QCOMPARE(desktop.get("CanGoNext").toBool(), false);
    }

    void tellsOnlyWhatChanged()
    {
        Desktop desktop;
        MediaControls controls;
        controls.setNow(episode());
        QTRY_COMPARE(desktop.changes.size(), 1);
        controls.setNow(episode({{"paused", true}}));
        QTRY_COMPARE(desktop.changes.size(), 2);
        QCOMPARE(desktop.changes[1], (QVariantMap{{"PlaybackStatus", "Paused"}}));
    }

    void buttonsAsk_data()
    {
        QTest::addColumn<QString>("method");
        QTest::addColumn<QVariantList>("args");
        QTest::addColumn<QString>("asked");
        QTest::addColumn<double>("value");
        const QVariant here = QVariant::fromValue(QDBusObjectPath("/io/github/figachit/Vaata/video/7"));
        const QVariant other = QVariant::fromValue(QDBusObjectPath("/io/github/figachit/Vaata/video/8"));
        for (const char *m : {"Play", "Pause", "PlayPause", "Stop", "Next", "Previous"}) {
            QString asked = QString::fromLatin1(m);
            asked[0] = asked[0].toLower();
            QTest::newRow(m) << QString::fromLatin1(m) << QVariantList{} << asked << 0.0;
        }
        QTest::newRow("back") << "Seek" << QVariantList{-10'000'000LL} << "seek" << -10.0;
        QTest::newRow("to") << "SetPosition" << QVariantList{here, 42'000'000LL} << "position" << 42.0;
        QTest::newRow("to, late") << "SetPosition" << QVariantList{other, 42'000'000LL} << "" << 0.0;
        QTest::newRow("past the end") << "SetPosition" << QVariantList{here, 101'000'000LL} << "" << 0.0;
        QTest::newRow("before the start") << "SetPosition" << QVariantList{here, -1LL} << "" << 0.0;
    }
    void buttonsAsk()
    {
        QFETCH(QString, method);
        QFETCH(QVariantList, args);
        QFETCH(QString, asked);
        QFETCH(double, value);
        const Desktop desktop;
        MediaControls controls;
        controls.setNow(episode());
        QSignalSpy spy(&controls, &MediaControls::asked);
        QCOMPARE(desktop.player(method, args).type(), QDBusMessage::ReplyMessage);
        QCOMPARE(spy.size(), asked.isEmpty() ? 0 : 1);
        if (!asked.isEmpty())
            QCOMPARE(spy[0], (QVariantList{asked, value}));
    }

    void nothingToSeekOrFollow()
    {
        const Desktop desktop;
        MediaControls controls;
        controls.setNow({{"id", 7}, {"title", "Heat"}});
        QSignalSpy spy(&controls, &MediaControls::asked);
        desktop.player("Seek", {5'000'000LL});
        desktop.player("Next");
        desktop.player("Previous");
        QCOMPARE(spy.size(), 0);
    }

    void volumeAsks()
    {
        const Desktop desktop;
        MediaControls controls;
        controls.setNow(episode());
        QSignalSpy spy(&controls, &MediaControls::asked);
        desktop.call("org.freedesktop.DBus.Properties", "Set",
                     {Desktop::kPlayer, "Volume", QVariant::fromValue(QDBusVariant(0.8))});
        QCOMPARE(spy.size(), 1);
        QCOMPARE(spy[0], (QVariantList{"volume", 0.8}));
        desktop.call("org.freedesktop.DBus.Properties", "Set",
                     {Desktop::kPlayer, "Volume", QVariant::fromValue(QDBusVariant(qQNaN()))});
        QCOMPARE(spy.size(), 1);
    }

    void aJumpIsTold()
    {
        Desktop desktop;
        MediaControls controls;
        controls.setNow(episode());
        controls.setPosition(0.2);
        controls.setPosition(0.4);
        controls.setPosition(60);
        QTRY_COMPARE(desktop.seeks, QList<qlonglong>{60'000'000});
        controls.setNow(episode({{"paused", true}}));
        QTest::qWait(1200);
        controls.setPosition(60);
        QCOMPARE(desktop.get("Position").toLongLong(), 60'000'000);
        QCOMPARE(desktop.seeks.size(), 1);
    }

    void theNextVideoStartsAtZero()
    {
        const Desktop desktop;
        MediaControls controls;
        controls.setNow(episode());
        controls.setPosition(60);
        controls.setNow(episode({{"paused", true}}));
        QCOMPARE(desktop.get("Position").toLongLong(), 60'000'000);
        controls.setNow(episode({{"id", 8}}));
        QCOMPARE(desktop.get("Position").toLongLong(), 0);
        controls.setPosition(60);
        controls.setNow({});
        controls.setNow(episode());
        QCOMPARE(desktop.get("Position").toLongLong(), 0);
    }

    void worksWithoutABus()
    {
        MediaControls controls(QDBusConnection(QStringLiteral("no such bus")));
        controls.setNow(episode());
        controls.setPosition(60);
        QCOMPARE(controls.position(), 60.0);
    }
};

QTEST_GUILESS_MAIN(TstMediaControls)
#include "tst_mediacontrols.moc"
