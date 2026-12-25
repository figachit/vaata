#include <QElapsedTimer>
#include <QJsonDocument>
#include <QTest>
#include <QUrlQuery>

#include "FakeNetwork.h"
#include "core/TmdbClient.h"

// The TMDB client against a fake network: the requests it builds (key or
// token, language, extras), what it makes of the answers, and its queue.
class TstTmdb : public QObject {
    Q_OBJECT

    FakeNam m_nam;
    TmdbClient m_tmdb{&m_nam};

    static QUrlQuery queryOf(const QNetworkRequest &r) { return QUrlQuery(r.url()); }
    // Blocks until the callback ran; returns what it was given.
    struct Answer {
        bool done = false, ok = false;
        QJsonObject json;
    };
    TmdbClient::Callback into(Answer &a)
    {
        return [&a](bool ok, const QJsonObject &j) {
            a.done = true;
            a.ok = ok;
            a.json = j;
        };
    }

private slots:
    void init()
    {
        m_nam.requests.clear();
        m_nam.hold = false;
        m_nam.handler = [](const QNetworkRequest &) { return FakeResponse{200, R"({"id": 1})"}; };
        m_tmdb.setApiKey(QStringLiteral("0123456789abcdef0123456789abcdef")); // 32 characters: a v3 key
        m_tmdb.setLanguage(QStringLiteral("en-US"));
    }

    void imageUrl()
    {
        QCOMPARE(TmdbClient::imageUrl("/abc.jpg", "w342"), QStringLiteral("https://image.tmdb.org/t/p/w342/abc.jpg"));
        QVERIFY(TmdbClient::imageUrl("", "w342").isEmpty());
    }

    void notConfiguredAnswersAtOnce()
    {
        m_tmdb.setApiKey("  ");
        QVERIFY(!m_tmdb.isConfigured());
        Answer a;
        m_tmdb.searchMovie("Heat", 0, into(a));
        QVERIFY(a.done && !a.ok); // no waiting, no request
        QVERIFY(m_nam.requests.isEmpty());
    }

    void v3KeyGoesInTheQuery()
    {
        Answer a;
        m_tmdb.searchMovie("Heat", 1995, into(a));
        QTRY_VERIFY(a.done);
        QVERIFY(a.ok);
        QCOMPARE(a.json.value("id").toInt(), 1);
        const QNetworkRequest r = m_nam.requests.constFirst();
        QCOMPARE(r.url().path(), QStringLiteral("/3/search/movie"));
        const QUrlQuery q = queryOf(r);
        QCOMPARE(q.queryItemValue("api_key"), QStringLiteral("0123456789abcdef0123456789abcdef"));
        QCOMPARE(q.queryItemValue("query"), QStringLiteral("Heat"));
        QCOMPARE(q.queryItemValue("year"), QStringLiteral("1995"));
        QCOMPARE(q.queryItemValue("language"), QStringLiteral("en-US"));
        QVERIFY(!r.hasRawHeader("Authorization"));
    }

    // A server reads "+" in a query as a space: "Romeo + Juliet" must arrive as typed, "&" and "#" too.
    void searchTitleArrivesAsTyped()
    {
        const QString title = QStringLiteral("Romeo + Juliet & Co #1 100%");
        Answer a;
        m_tmdb.searchMovie(title, 0, into(a));
        QTRY_VERIFY(a.done);
        QString raw;
        for (const QString &pair : m_nam.requests.constFirst().url().query(QUrl::FullyEncoded).split(u'&'))
            if (pair.startsWith(QLatin1String("query=")))
                raw = pair.mid(6);
        // As a server decodes a form value.
        QCOMPARE(QUrl::fromPercentEncoding(raw.replace(u'+', u' ').toUtf8()), title);
    }

    void v4TokenGoesInTheHeader()
    {
        const QString token = QString(60, QLatin1Char('x')); // longer than 40: a v4 read access token
        m_tmdb.setApiKey(token);
        Answer a;
        m_tmdb.tv(7, into(a));
        QTRY_VERIFY(a.done);
        const QNetworkRequest r = m_nam.requests.constFirst();
        QCOMPARE(r.rawHeader("Authorization"), "Bearer " + token.toUtf8());
        QVERIFY(!queryOf(r).hasQueryItem("api_key"));
    }

    void searchYearOnlyWhenKnown()
    {
        Answer a, b;
        m_tmdb.searchMovie("Heat", 0, into(a));
        m_tmdb.searchTv("Lost", 2004, into(b));
        QTRY_VERIFY(a.done && b.done);
        QVERIFY(!queryOf(m_nam.requests.at(0)).hasQueryItem("year"));
        QCOMPARE(m_nam.requests.at(1).url().path(), QStringLiteral("/3/search/tv"));
        QCOMPARE(queryOf(m_nam.requests.at(1)).queryItemValue("first_air_date_year"), QStringLiteral("2004"));
    }

    void detailsAskForExtras()
    {
        Answer a, b, c;
        m_tmdb.movie(603, into(a));
        m_tmdb.tv(1396, into(b));
        m_tmdb.season(1396, 2, into(c));
        QTRY_VERIFY(a.done && b.done && c.done);
        const QUrlQuery movie = queryOf(m_nam.requests.at(0));
        QCOMPARE(m_nam.requests.at(0).url().path(), QStringLiteral("/3/movie/603"));
        QCOMPARE(movie.queryItemValue("append_to_response"), QStringLiteral("images,videos,credits")); // credits: the director
        QCOMPARE(movie.queryItemValue("include_image_language"), QStringLiteral("en,null"));
        QCOMPARE(queryOf(m_nam.requests.at(1)).queryItemValue("append_to_response"), QStringLiteral("images,videos"));
        QCOMPARE(m_nam.requests.at(2).url().path(), QStringLiteral("/3/tv/1396/season/2"));
    }

    void imageLanguagesFollowTheMetadataLanguage()
    {
        m_tmdb.setLanguage("de-DE");
        Answer a, b, c;
        m_tmdb.movie(1, into(a));
        m_tmdb.images(true, 5, into(b));
        m_tmdb.episodeImages(5, 1, 2, into(c));
        QTRY_VERIFY(a.done && b.done && c.done);
        const QUrlQuery q = queryOf(m_nam.requests.at(0));
        QCOMPARE(q.queryItemValue("language"), QStringLiteral("de-DE"));
        QCOMPARE(q.queryItemValue("include_image_language"), QStringLiteral("de,en,null")); // then English, then textless
        QCOMPARE(q.queryItemValue("include_video_language"), QStringLiteral("de,en,null"));
        QCOMPARE(m_nam.requests.at(1).url().path(), QStringLiteral("/3/tv/5/images"));
        QCOMPARE(queryOf(m_nam.requests.at(1)).queryItemValue("include_image_language"), QStringLiteral("de,en,null"));
        // An episode's stills, which mostly have no language at all.
        QCOMPARE(m_nam.requests.at(2).url().path(), QStringLiteral("/3/tv/5/season/1/episode/2/images"));
        QCOMPARE(queryOf(m_nam.requests.at(2)).queryItemValue("include_image_language"), QStringLiteral("de,en,null"));
    }

    void failuresAreNotOk()
    {
        m_nam.handler = [](const QNetworkRequest &) { return FakeResponse{200, "{}"}; }; // nothing in it
        Answer empty;
        m_tmdb.movie(1, into(empty));
        QTRY_VERIFY(empty.done);
        QVERIFY(!empty.ok);

        m_nam.handler = [](const QNetworkRequest &) {
            return FakeResponse{404, R"({"status_message": "not found"})", QNetworkReply::ContentNotFoundError};
        };
        Answer missing;
        m_tmdb.movie(2, into(missing));
        QTRY_VERIFY(missing.done);
        QVERIFY(!missing.ok);
    }

    void tooManyRequestsAreRetried()
    {
        int calls = 0;
        m_nam.handler = [&calls](const QNetworkRequest &) {
            return ++calls == 1 ? FakeResponse{429, {}, QNetworkReply::UnknownContentError} : FakeResponse{200, R"({"id": 9})"};
        };
        Answer a;
        m_tmdb.movie(9, into(a));
        QTRY_VERIFY_WITH_TIMEOUT(a.done, 5000); // it waits about 1.5 s
        QVERIFY(a.ok);
        QCOMPARE(a.json.value("id").toInt(), 9);
        QCOMPARE(calls, 2);
    }

    // Rate limited with a wait: the retry goes after it, not before.
    void rateLimitWaitsAsTold()
    {
        int calls = 0;
        m_nam.handler = [&calls](const QNetworkRequest &) {
            return ++calls == 1 ? FakeResponse{429, {}, QNetworkReply::UnknownContentError} : FakeResponse{200, R"({"id": 9})"};
        };
        m_nam.retryAfter = "2";
        QElapsedTimer t;
        t.start();
        Answer a;
        m_tmdb.movie(9, into(a));
        QTRY_VERIFY_WITH_TIMEOUT(a.done, 6000);
        QVERIFY(a.ok);
        m_nam.retryAfter.clear();
        QVERIFY2(t.elapsed() >= 2000, QByteArray::number(t.elapsed()));
    }

    void fourRequestsAtATime()
    {
        m_nam.hold = true;
        Answer a[6];
        for (int i = 0; i < 6; ++i)
            m_tmdb.movie(i, into(a[i]));
        QCOMPARE(m_nam.pending(), 4);
        m_nam.release(); // four answered: the other two go out
        QTRY_COMPARE(m_nam.pending(), 2);
        m_nam.release();
        QTRY_VERIFY(a[5].done);
        for (const Answer &x : a)
            QVERIFY(x.ok);
    }

    // A search the user waits for goes out at once, past the background queue (hundreds of titles on a first run) and
    // past the four in flight, which may each wait 15 s on a dead server.
    void urgentRequestsGoOutAtOnce()
    {
        m_nam.hold = true;
        Answer a[6], search;
        for (int i = 0; i < 6; ++i)
            m_tmdb.movie(i, into(a[i]));
        m_tmdb.searchMovie(QStringLiteral("Heat"), 0, into(search), true);
        QCOMPARE(m_nam.pending(), 5);
        QCOMPARE(m_nam.requests.at(4).url().path(), QStringLiteral("/3/search/movie"));
        m_nam.release();
        QTRY_VERIFY(search.done);
        QTRY_COMPARE(m_nam.pending(), 2); // the other two background ones
        m_nam.release();
        QTRY_VERIFY(a[5].done);
    }

    void verifyReportsTheStatus()
    {
        int status = -1;
        m_nam.handler = [](const QNetworkRequest &) { return FakeResponse{401, {}, QNetworkReply::AuthenticationRequiredError}; };
        m_tmdb.verify("short-key", [&status](int s) { status = s; });
        QTRY_COMPARE(status, 401);
        QCOMPARE(m_nam.requests.constLast().url().path(), QStringLiteral("/3/authentication"));
        QCOMPARE(queryOf(m_nam.requests.constLast()).queryItemValue("api_key"), QStringLiteral("short-key"));

        status = -1;
        m_nam.handler = [](const QNetworkRequest &) { return FakeResponse{0, {}, QNetworkReply::HostNotFoundError}; };
        m_tmdb.verify(QString(60, QLatin1Char('t')), [&status](int s) { status = s; });
        QTRY_COMPARE(status, 0); // no network
        QVERIFY(m_nam.requests.constLast().hasRawHeader("Authorization"));
    }

    // A test hook: the run-through of the first-run setup points the client at a fake server.
    void baseCanBeOverridden()
    {
        qputenv("VAATA_TMDB_BASE", "http://127.0.0.1:1/3");
        TmdbClient tmdb(&m_nam); // the base is read when the client is made
        int status = -1;
        tmdb.verify("short-key", [&status](int s) { status = s; });
        qunsetenv("VAATA_TMDB_BASE");
        QTRY_VERIFY(status != -1);
        QCOMPARE(m_nam.requests.constLast().url().toString(QUrl::RemoveQuery),
                 QStringLiteral("http://127.0.0.1:1/3/authentication"));
    }
};

QTEST_GUILESS_MAIN(TstTmdb)
#include "tst_tmdb.moc"
