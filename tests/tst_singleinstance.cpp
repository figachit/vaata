#include <QDBusConnection>
#include <QSignalSpy>
#include <QTest>
#include <QtConcurrent>
#include <memory>

#include "SingleInstance.h"

// The second app on the same library ends and brings the first to the front. Needs a session bus (CMakeLists.txt starts one
// when it can; the CI image has none).
class TstSingleInstance : public QObject {
    Q_OBJECT

    static bool second(const QString &dir, const QString &token, int timeoutMs)
    {
        const QString name = QStringLiteral("second");
        const bool alone
            = SingleInstance(dir, QDBusConnection::connectToBus(QDBusConnection::SessionBus, name)).claim(token, timeoutMs);
        QDBusConnection::disconnectFromBus(name);
        return alone;
    }

private slots:
    void initTestCase()
    {
        if (!QDBusConnection::sessionBus().isConnected())
            QSKIP("no session bus");
    }

    void theSecondHandsOver()
    {
        SingleInstance first("/tmp/a");
        QSignalSpy activated(&first, &SingleInstance::activated);
        QVERIFY(first.claim());
        const QFuture<bool> same = QtConcurrent::run(&second, "/tmp/a/", "token", 5000);
        QTRY_VERIFY(same.isFinished());
        QVERIFY(!same.result());
        QCOMPARE(activated.size(), 1);
        QCOMPARE(activated[0][0].toString(), "token");
        // Another library is another app.
        const QFuture<bool> other = QtConcurrent::run(&second, "/tmp/b", "", 5000);
        QTRY_VERIFY(other.isFinished());
        QVERIFY(other.result());
    }

    // Opened again right after quitting: the first no longer answers, then it is gone.
    void theFirstWasClosing()
    {
        const QString name = QStringLiteral("closing");
        auto first = std::make_unique<SingleInstance>("/tmp/c", QDBusConnection::connectToBus(QDBusConnection::SessionBus, name));
        QVERIFY(first->claim());
        const QFuture<bool> next = QtConcurrent::run(&second, "/tmp/c", "", 5000);
        QThread::msleep(300); // nobody answers while this thread sleeps
        QVERIFY(!next.isFinished());
        first.reset(); // (it holds the connection too)
        QDBusConnection::disconnectFromBus(name);
        QTRY_VERIFY(next.isFinished());
        QVERIFY(next.result());
    }

    // It hangs: still one app only, and the second does not wait for ever.
    void theFirstHangs()
    {
        SingleInstance first("/tmp/d");
        QVERIFY(first.claim());
        QFuture<bool> next = QtConcurrent::run(&second, "/tmp/d", "", 200);
        next.waitForFinished();
        QVERIFY(!next.result());
    }
};

QTEST_GUILESS_MAIN(TstSingleInstance)
#include "tst_singleinstance.moc"
