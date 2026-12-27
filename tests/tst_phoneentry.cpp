#include <QEventLoop>
#include <QSignalSpy>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTest>
#include <QTimer>
#include <QUrl>

#include "core/PhoneEntry.h"

class TstPhoneEntry : public QObject {
    Q_OBJECT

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
        QVERIFY(e.listening());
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

    void oneKeyOfTwoIsEnough()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QSignalSpy spy(&e, &PhoneEntry::received);
        QVERIFY(post(e, "tmdb=&os=abc").startsWith("HTTP/1.1 200"));
        QCOMPARE(spy.count(), 1);
        QVERIFY(spy.first().at(0).toString().isEmpty());
        QCOMPARE(spy.first().at(1).toString(), QStringLiteral("abc"));
    }

    void emptyFormIsAskedAgain()
    {
        PhoneEntry e;
        e.setWants(QStringLiteral("tmdb"));
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QSignalSpy spy(&e, &PhoneEntry::received);
        QVERIFY(!get(e, QUrl(e.url()).path()).contains("Paste the key first"));
        for (const QByteArray &body : {QByteArray("tmdb="), QByteArray("tmdb=+%20"), QByteArray()}) {
            const QByteArray r = post(e, body);
            QVERIFY(r.startsWith("HTTP/1.1 200"));
            QVERIFY(r.contains("Paste the key first"));
            QVERIFY(r.contains("name=\"tmdb\""));
            QCOMPARE(spy.count(), 0);
            QVERIFY(e.listening());
        }
        QVERIFY(post(e, "tmdb=abc").contains("<h1>Sent</h1>"));
        QCOMPARE(spy.count(), 1);
    }

    void pagesNameTheAppAndLinkToTheKey()
    {
        const QHash<QString, QByteArray> links{{QStringLiteral("tmdb"), "https://www.themoviedb.org/settings/api"},
                                               {QStringLiteral("os"), "https://www.opensubtitles.com/consumers"}};
        for (auto it = links.cbegin(); it != links.cend(); ++it) {
            PhoneEntry e;
            e.setWants(it.key());
            QVERIFY(e.startOn(QHostAddress::LocalHost));
            const QByteArray form = get(e, QUrl(e.url()).path());
            QVERIFY(form.contains("<title>Vaata</title>"));
            QVERIFY(form.contains("key to Vaata</h1>"));
            // A tab of its own keeps the form open, and the site is not told this address.
            QVERIFY(form.contains("<a href=\"" + it.value() + "\" target=\"_blank\" rel=\"noreferrer\">"));
            QCOMPARE(form.count("<a "), 1);
            // Signed out, TMDB answers this address with "Invalid Permissions".
            QCOMPARE(form.contains("Sign in there first"), it.key() == QLatin1String("tmdb"));
            const QByteArray sent = post(e, it.key().toLatin1() + "=abc");
            QVERIFY(sent.contains("<title>Vaata</title>"));
            QVERIFY(sent.contains("see if the key works"));
        }
    }

    void openPageGetsTimeToFetchAKey()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost, 1000));
        get(e, QUrl(e.url()).path());
        QVERIFY(e.opened());
        QTest::qWait(1300);
        QVERIFY(e.listening());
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
        e.stop();
        QCOMPARE(spy.count(), 1);
    }

    void startAgainGivesANewToken()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        const QString first = QUrl(e.url()).path();
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QVERIFY(QUrl(e.url()).path() != first);
    }

    void portStaysTheSame()
    {
        // An address of its own: other tests use the port at the same time.
        const QHostAddress here(QStringLiteral("127.0.0.2"));
        PhoneEntry e;
        QVERIFY(e.startOn(here));
        QCOMPARE(QUrl(e.url()).port(), int(PhoneEntry::kPort));
        QVERIFY(e.startOn(here));
        QCOMPARE(QUrl(e.url()).port(), int(PhoneEntry::kPort));
        QCOMPARE(e.port(), int(PhoneEntry::kPort));
        e.stop();
        QCOMPARE(e.port(), 0);
    }

    void takenPortsAreSkipped()
    {
        const QHostAddress here(QStringLiteral("127.0.0.3"));
        QTcpServer other[PhoneEntry::kPorts];
        for (int i = 0; i < PhoneEntry::kPorts; ++i) {
            PhoneEntry e;
            QVERIFY(e.startOn(here));
            QCOMPARE(e.port(), PhoneEntry::kPort + i);
            e.stop();
            QVERIFY(other[i].listen(here, PhoneEntry::kPort + i));
        }
        PhoneEntry e;
        QVERIFY(e.startOn(here));
        QVERIFY(e.port() > 0);
    }

    void knowsWhenThePhoneOpenedThePage()
    {
        PhoneEntry e;
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QSignalSpy spy(&e, &PhoneEntry::openedChanged);
        get(e, "/wrong");
        QVERIFY(!e.opened());
        get(e, QUrl(e.url()).path());
        QVERIFY(e.opened());
        QCOMPARE(spy.count(), 1);
        QVERIFY(e.startOn(QHostAddress::LocalHost));
        QVERIFY(!e.opened());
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
