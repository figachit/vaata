#include <QEventLoop>
#include <QSignalSpy>
#include <QTcpSocket>
#include <QTest>
#include <QTimer>
#include <QUrl>

#include "core/PhoneEntry.h"

// The phone page: a one-time address on the local network that takes a TMDB and an OpenSubtitles key.
class TstPhoneEntry : public QObject {
    Q_OBJECT

    // One request over a real socket to loopback; the answer is what the server sent before it closed the connection.
    static QByteArray exchange(quint16 port, const QByteArray &request, int timeoutMs = 3000)
    {
        QTcpSocket s;
        QByteArray got;
        QEventLoop loop;
        QTimer limit;
        limit.setSingleShot(true);
        QObject::connect(&limit, &QTimer::timeout, &loop, &QEventLoop::quit);
        QObject::connect(&s, &QTcpSocket::readyRead, &s, [&]() { got += s.readAll(); });
        QObject::connect(&s, &QTcpSocket::disconnected, &loop, &QEventLoop::quit);
        QObject::connect(&s, &QTcpSocket::errorOccurred, &loop, &QEventLoop::quit);
        s.connectToHost(QHostAddress::LocalHost, port);
        if (!s.waitForConnected(1000))
            return "refused";
        s.write(request);
        limit.start(timeoutMs);
        loop.exec();
        got += s.readAll();
        return got;
    }
    static QByteArray get(const PhoneEntry &e, const QString &path)
    {
        return exchange(QUrl(e.url()).port(), "GET " + path.toUtf8() + " HTTP/1.1\r\nHost: x\r\n\r\n");
    }
    static QByteArray post(const PhoneEntry &e, const QByteArray &body, const QByteArray &len = {})
    {
        return exchange(QUrl(e.url()).port(),
                        "POST " + QUrl(e.url()).path().toUtf8() + " HTTP/1.1\r\nHost: x\r\nContent-Length: "
                            + (len.isEmpty() ? QByteArray::number(body.size()) : len) + "\r\n\r\n" + body);
    }

private slots:
    void getFormWithToken()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QVERIFY(e.listening());
        const QByteArray r = get(e, QUrl(e.url()).path());
        QVERIFY(r.startsWith("HTTP/1.1 200"));
        QVERIFY(r.contains("name=\"tmdb\""));
        QVERIFY(r.contains("name=\"os\""));
    }

    // A screen that asks for one key gets a form with that field alone.
    void formAsksForWhatTheScreenWants()
    {
        for (const QString &wants : {QStringLiteral("tmdb"), QStringLiteral("os")}) {
            PhoneEntry e;
            e.setWants(wants);
            QVERIFY(e.startOn(QHostAddress::LocalHost));
            const QByteArray r = get(e, QUrl(e.url()).path());
            QCOMPARE(r.contains("name=\"tmdb\""), wants == QLatin1String("tmdb"));
            QCOMPARE(r.contains("name=\"os\""), wants == QLatin1String("os"));
        }
    }

    // A length that is not a number is a bad request, not an empty form: the page stays open.
    void badContentLengthIs400()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QSignalSpy got(&e, &PhoneEntry::received);
        QVERIFY(post(e, "tmdb=x", "abc").startsWith("HTTP/1.1 400"));
        QCOMPARE(got.size(), 0);
        QVERIFY(e.listening());
    }

    void wrongTokenIs404()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QVERIFY(get(e, "/nope").startsWith("HTTP/1.1 404"));
        QVERIFY(get(e, "/").startsWith("HTTP/1.1 404"));
        QVERIFY(e.listening()); // a stranger does not stop it
    }

    void postEmitsAndStops()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        const quint16 port = QUrl(e.url()).port();
        QSignalSpy spy(&e, &PhoneEntry::received);
        const QByteArray r = post(e, "tmdb=+abc123+&os=XYZ%20k");
        QVERIFY(r.startsWith("HTTP/1.1 200"));
        QCOMPARE(spy.count(), 1);
        QCOMPARE(spy.first().at(0).toString(), QStringLiteral("abc123"));
        QCOMPARE(spy.first().at(1).toString(), QStringLiteral("XYZ k"));
        QVERIFY(!e.listening());
        QVERIFY(e.url().isEmpty());
        QCOMPARE(exchange(port, "GET / HTTP/1.1\r\n\r\n"), QByteArray("refused"));
    }

    void emptyFieldsAreEmptyStrings()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QSignalSpy spy(&e, &PhoneEntry::received);
        QVERIFY(post(e, "tmdb=&os=%20").startsWith("HTTP/1.1 200"));
        QCOMPARE(spy.count(), 1);
        QVERIFY(spy.first().at(0).toString().isEmpty());
        QVERIFY(spy.first().at(1).toString().isEmpty());
    }

    void oversizedBodyIs413AndServerSurvives()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QVERIFY(post(e, "tmdb=x", "1000000").startsWith("HTTP/1.1 413"));
        QVERIFY(e.listening());
        QVERIFY(get(e, QUrl(e.url()).path()).startsWith("HTTP/1.1 200"));
    }

    void garbageRequestIs400AndServerSurvives()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QVERIFY(exchange(QUrl(e.url()).port(), "garbage\r\n\r\n").startsWith("HTTP/1.1 400"));
        QVERIFY(exchange(QUrl(e.url()).port(), "DELETE " + QUrl(e.url()).path().toUtf8() + " HTTP/1.1\r\n\r\n")
                    .startsWith("HTTP/1.1 400"));
        QVERIFY(get(e, QUrl(e.url()).path()).startsWith("HTTP/1.1 200"));
    }

    void slowClientIsDropped()
    {
        PhoneEntry e;
        e.setReadTimeoutMs(100);
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        // Half a request line and then silence: the server closes it, and says nothing.
        QVERIFY(exchange(QUrl(e.url()).port(), "GET /abc", 2000).isEmpty());
        QVERIFY(e.listening());
    }

    void timeoutStops()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost, 100));
        QTRY_VERIFY(!e.listening());
        QVERIFY(e.url().isEmpty());
    }

    void stopOnDemand()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QSignalSpy spy(&e, &PhoneEntry::urlChanged);
        e.stop();
        QVERIFY(!e.listening());
        QCOMPARE(spy.count(), 1);
        e.stop(); // twice is fine, and silent
        QCOMPARE(spy.count(), 1);
    }

    void startAgainGivesANewToken()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        const QString first = e.url();
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QVERIFY(e.url() != first);
    }

    void lanAddressIsPrivateAndNotLoopback()
    {
        const QHostAddress a = PhoneEntry::lanAddress();
        if (a.isNull())
            QSKIP("no private IPv4 address on this machine");
        QVERIFY(!a.isLoopback());
        const quint32 v = a.toIPv4Address();
        QVERIFY((v >> 24) == 10 || (v >> 20) == 0xAC1 || (v >> 16) == 0xC0A8);
    }

    void startWithoutLanAddressFails()
    {
        if (!PhoneEntry::lanAddress().isNull())
            QSKIP("this machine has a LAN address");
        PhoneEntry e;
        QVERIFY(!e.start());
        QVERIFY(!e.listening());
    }
};

QTEST_GUILESS_MAIN(TstPhoneEntry)
#include "tst_phoneentry.moc"
