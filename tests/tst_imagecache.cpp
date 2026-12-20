#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

#include "FakeNetwork.h"
#include "core/ImageCache.h"

// The artwork cache against a fake network: file names, one download per URL,
// failures, and the queue.
class TstImageCache : public QObject {
    Q_OBJECT

    QTemporaryDir m_dir;
    FakeNam m_nam;
    ImageCache m_cache{&m_nam, m_dir.filePath("images")};

    static QByteArray read(const QString &path)
    {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    }

private slots:
    void init()
    {
        QDir(m_dir.filePath("images")).removeRecursively();
        QDir().mkpath(m_dir.filePath("images"));
        m_nam.requests.clear();
        m_nam.hold = false;
        m_nam.handler = [](const QNetworkRequest &) { return FakeResponse{200, "IMAGE"}; };
    }

    void fileNames()
    {
        // The size and the file name of the TMDB path, so one picture at two sizes is two files.
        QCOMPARE(m_cache.localPathFor("https://image.tmdb.org/t/p/w342/abc.jpg"), m_dir.filePath("images/w342_abc.jpg"));
        // A URL without a size folder: a hash of it.
        const QString odd = m_cache.localPathFor("https://example.com/cover");
        QVERIFY(odd.endsWith(QLatin1String(".img")));
        QCOMPARE(m_cache.localPathFor("https://example.com/cover"), odd);
        QVERIFY(m_cache.localPathFor("https://example.com/other") != odd);
    }

    void downloadsOnceThenServesFromDisk()
    {
        const QString url = "https://image.tmdb.org/t/p/w342/abc.jpg";
        QString got;
        m_cache.fetch(url, [&got](const QString &p) { got = p; });
        QTRY_VERIFY(!got.isEmpty());
        QCOMPARE(got, m_cache.localPathFor(url));
        QCOMPARE(read(got), QByteArray("IMAGE"));

        QString again;
        m_cache.fetch(url, [&again](const QString &p) { again = p; });
        QCOMPARE(again, got); // at once, before fetch() returned
        QCOMPARE(m_nam.requests.size(), 1);
    }

    void sameUrlInFlightIsOneRequest()
    {
        m_nam.hold = true;
        const QString url = "https://image.tmdb.org/t/p/w342/same.jpg";
        QStringList got;
        m_cache.fetch(url, [&got](const QString &p) { got << p; });
        m_cache.fetch(url, [&got](const QString &p) { got << p; });
        QCOMPARE(m_nam.pending(), 1);
        m_nam.release();
        QTRY_COMPARE(got.size(), 2);
        QCOMPARE(got.at(0), got.at(1));
    }

    void failureGivesAnEmptyPathAndIsNotCached()
    {
        const QString url = "https://image.tmdb.org/t/p/w342/bad.jpg";
        m_nam.handler = [](const QNetworkRequest &) { return FakeResponse{404, {}, QNetworkReply::ContentNotFoundError}; };
        bool done = false;
        QString got = "unset";
        m_cache.fetch(url, [&](const QString &p) {
            done = true;
            got = p;
        });
        QTRY_VERIFY(done);
        QVERIFY(got.isEmpty());
        QVERIFY(!QFile::exists(m_cache.localPathFor(url)));

        m_nam.handler = [](const QNetworkRequest &) { return FakeResponse{200, "IMAGE"}; }; // back online
        done = false;
        m_cache.fetch(url, [&](const QString &p) {
            done = true;
            got = p;
        });
        QTRY_VERIFY(done);
        QVERIFY(!got.isEmpty()); // tried again
    }

    void emptyUrlAnswersAtOnce()
    {
        QString got = "unset";
        m_cache.fetch("", [&got](const QString &p) { got = p; });
        QVERIFY(got.isEmpty());
        QVERIFY(m_nam.requests.isEmpty());
    }

    void dropQueuedKeepsWhatIsRunning()
    {
        m_nam.hold = true;
        QStringList got(6);
        for (int i = 0; i < 6; ++i)
            m_cache.fetch(QStringLiteral("https://image.tmdb.org/t/p/w342/%1.jpg").arg(i),
                          [&got, i](const QString &p) { got[i] = p.isEmpty() ? "-" : p; });
        QCOMPARE(m_nam.pending(), 4); // four at a time
        m_cache.dropQueued();
        QCOMPARE(got.at(4), QStringLiteral("-")); // the two waiting ones are told at once
        QCOMPARE(got.at(5), QStringLiteral("-"));
        m_nam.release();
        QTRY_VERIFY(!got.at(3).isEmpty());
        for (int i = 0; i < 4; ++i)
            QVERIFY(got.at(i).endsWith(QStringLiteral("%1.jpg").arg(i)));
    }

    void urgentGoesFirst()
    {
        // What the screen waits for jumps the queue: it is requested as soon as one of the four running ends.
        m_nam.hold = true;
        auto url = [](int i) { return QStringLiteral("https://image.tmdb.org/t/p/w342/%1.jpg").arg(i); };
        for (int i = 0; i < 6; ++i)
            m_cache.fetch(url(i), [](const QString &) { });
        m_cache.fetch(url(9), [](const QString &) { }, true);
        // Already queued, then wanted now: it moves up, and is not requested twice.
        m_cache.fetch(url(5), [](const QString &) { }, true);
        QCOMPARE(m_nam.requests.size(), 4);
        m_nam.release();
        QTRY_COMPARE(m_nam.requests.size(), 7);
        QCOMPARE(m_nam.requests.at(4).url().toString(), url(5));
        QCOMPARE(m_nam.requests.at(5).url().toString(), url(9));
        QCOMPARE(m_nam.requests.at(6).url().toString(), url(4));
        m_nam.release();
    }
};

QTEST_GUILESS_MAIN(TstImageCache)
#include "tst_imagecache.moc"
