#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QTest>
#include <algorithm>
#include <functional>

#include "core/AppSettings.h"
#include "core/FileHash.h"
#include "subs/OpenSubtitlesClient.h"

namespace {
// silent: the headers come, the content never does.
class FakeService : public QTcpServer {
public:
    QString fileName = QStringLiteral("a.srt");
    QByteArray content = "new";
    QByteArrayList requests;
    bool silent = false;
    // The status and body for a request; status 0 leaves it to the lines below.
    std::function<QPair<int, QByteArray>(const QByteArray &)> answer
        = [](const QByteArray &) { return qMakePair(0, QByteArray()); };

    FakeService()
    {
        connect(this, &QTcpServer::newConnection, this, [this]() {
            QTcpSocket *s = nextPendingConnection();
            connect(s, &QTcpSocket::readyRead, s, [this, s]() {
                const QByteArray asked = s->readAll();
                if (!asked.startsWith("GET") && !asked.startsWith("POST"))
                    return;
                requests.append(asked);
                if (const auto [status, body] = answer(asked); status > 0) {
                    s->write("HTTP/1.1 " + QByteArray::number(status) + " Answer\r\nConnection: close\r\nContent-Length: "
                             + QByteArray::number(body.size()) + "\r\n\r\n" + body);
                    s->disconnectFromHost();
                    return;
                }
                const bool file = asked.startsWith("GET");
                const QJsonObject link{{"link", base() + "/file"}, {"file_name", fileName}};
                const QByteArray body = file ? content : QJsonDocument(link).toJson();
                s->write("HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: " + QByteArray::number(body.size())
                         + "\r\n\r\n");
                if (file && silent)
                    return;
                s->write(body);
                s->disconnectFromHost();
            });
        });
        listen(QHostAddress::LocalHost);
        qputenv("VAATA_OS_BASE", base().toUtf8());
    }
    ~FakeService() override { qunsetenv("VAATA_OS_BASE"); }
    int asks(const QByteArray &path) const
    {
        return int(std::count_if(requests.cbegin(), requests.cend(), [&](const QByteArray &r) { return r.contains(path); }));
    }
    QString base() const { return QStringLiteral("http://127.0.0.1:%1").arg(serverPort()); }
};

QByteArray contentOf(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}
} // namespace

class TstOpenSubtitles : public QObject {
    Q_OBJECT

    static QString download(const QTemporaryDir &dir, const QString &language = QStringLiteral("en"), int timeoutMs = 10000)
    {
        AppSettings settings;
        OpenSubtitlesClient client(&settings);
        client.setDownloadTimeoutMs(timeoutMs);
        QSignalSpy saved(&client, &OpenSubtitlesClient::downloaded), failed(&client, &OpenSubtitlesClient::error);
        client.download(1, dir.filePath("Movie.mkv"), language);
        if (!QTest::qWaitFor([&]() { return !saved.isEmpty() || !failed.isEmpty(); }, 8000))
            return QStringLiteral("no answer");
        if (client.busy())
            return QStringLiteral("still busy");
        return saved.isEmpty() ? QStringLiteral("error") : QDir(dir.path()).relativeFilePath(saved.first().first().toString());
    }

    static void account(const QString &key, const QString &user, const QString &password)
    {
        AppSettings settings;
        settings.setOsApiKey(key);
        settings.setOsUser(user);
        settings.setOsPassword(password);
    }

private slots:
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }
    void init() { account({}, {}, {}); }
    void cleanupTestCase() { account({}, {}, {}); }

    void downloadNeverOverwrites()
    {
        FakeService service;
        QTemporaryDir dir;
        QCOMPARE(download(dir), QStringLiteral("Movie.en.srt"));
        QCOMPARE(download(dir), QStringLiteral("Movie.en.srt"));
        service.content = "other";
        QCOMPARE(download(dir), QStringLiteral("Movie.en.2.srt"));
        service.content = "third";
        QCOMPARE(download(dir), QStringLiteral("Movie.en.3.srt"));
        QCOMPARE(contentOf(dir.filePath("Movie.en.srt")), QByteArray("new"));
        QCOMPARE(contentOf(dir.filePath("Movie.en.2.srt")), QByteArray("other"));
        QCOMPARE(contentOf(dir.filePath("Movie.en.3.srt")), QByteArray("third"));
    }

    void busyUntilTheFileIsThere()
    {
        FakeService service;
        QTemporaryDir dir;
        AppSettings settings;
        OpenSubtitlesClient client(&settings);
        bool there = false;
        connect(&client, &OpenSubtitlesClient::busyChanged, this, [&]() {
            if (!client.busy())
                there = QFile::exists(dir.filePath("Movie.en.srt"));
        });
        client.download(1, dir.filePath("Movie.mkv"), "en");
        QTRY_VERIFY(!client.busy());
        QVERIFY(there);
    }

    void onlyTheServiceGetsTheKey()
    {
        FakeService service;
        QTemporaryDir dir;
        account("my-key", {}, {});
        const QString saved = download(dir);
        QCOMPARE(saved, QStringLiteral("Movie.en.srt"));
        QCOMPARE(service.requests.size(), 2);
        QVERIFY(service.requests.at(0).toLower().contains("api-key: my-key"));
        QVERIFY(!service.requests.at(1).contains("my-key"));
    }

    void searchNamesTheEpisode()
    {
        FakeService service;
        service.answer = [](const QByteArray &) {
            return qMakePair(200, QByteArray("{\"data\":[{\"attributes\":{\"files\":[{\"file_id\":7}]}}]}"));
        };
        account("my-key", {}, {});
        QTemporaryDir dir;
        QFile video(dir.filePath("Dark.mkv"));
        QVERIFY(video.open(QIODevice::WriteOnly));
        video.write(QByteArray(200000, 'v'));
        video.close();
        AppSettings settings;
        OpenSubtitlesClient client(&settings);
        QSignalSpy results(&client, &OpenSubtitlesClient::results);
        client.search(video.fileName(), "Left behind", 3, 4);
        client.search(video.fileName(), "Dark & Co", 1, 2);
        QVERIFY(client.busy());
        QTRY_COMPARE(results.size(), 1);
        QVERIFY(!client.busy());
        QCOMPARE(results.first().first().toList().first().toMap().value("fileId").toInt(), 7);
        QCOMPARE(service.requests.size(), 1);
        const QByteArray asked = service.requests.first().split(' ').value(1);
        QVERIFY2(asked.contains("query=Dark%20%26%20Co"), asked);
        QVERIFY2(asked.contains("season_number=1") && asked.contains("episode_number=2"), asked);
        QVERIFY2(asked.contains("languages=en"), asked);
        QVERIFY2(asked.contains("moviehash=" + FileHash::of(video.fileName()).toLatin1()), asked);
    }

    void failedSearchSaysSo()
    {
        FakeService service;
        service.answer = [](const QByteArray &) { return qMakePair(503, QByteArray()); };
        AppSettings settings;
        OpenSubtitlesClient client(&settings);
        QSignalSpy error(&client, &OpenSubtitlesClient::error);
        client.search("/none.mkv", "Dark", 0, 0);
        QCOMPARE(error.size(), 1);
        QVERIFY(!client.busy());
        QCOMPARE(service.requests.size(), 0);
        settings.setOsApiKey("my-key");
        client.search("/none.mkv", "Dark", 0, 0);
        QTRY_COMPARE(error.size(), 2);
        QVERIFY(!client.busy());
    }

    void keyAndLoginAreChecked_data()
    {
        QTest::addColumn<QString>("user");
        QTest::addColumn<int>("key");
        QTest::addColumn<int>("login");
        QTest::addColumn<QString>("status");
        QTest::newRow("key alone") << "" << 200 << 0 << "valid none";
        QTest::newRow("both") << "me" << 200 << 200 << "valid valid";
        QTest::newRow("wrong password") << "me" << 200 << 401 << "valid invalid";
        QTest::newRow("wrong key") << "me" << 401 << 200 << "invalid none";
        QTest::newRow("service down") << "me" << 503 << 200 << "error error";
    }
    void keyAndLoginAreChecked()
    {
        QFETCH(const QString, user);
        QFETCH(const int, key);
        QFETCH(const int, login);
        QFETCH(const QString, status);
        FakeService service;
        service.answer
            = [=](const QByteArray &asked) { return qMakePair(asked.contains("/login") ? login : key, QByteArray("{}")); };
        account("my-key", user, "secret");
        AppSettings settings;
        OpenSubtitlesClient client(&settings);
        client.verify();
        QCOMPARE(client.keyStatus(), QStringLiteral("checking"));
        QTRY_COMPARE(client.keyStatus() + ' ' + client.loginStatus(), status);
    }
    void noKeyIsNotChecked()
    {
        FakeService service;
        AppSettings settings;
        OpenSubtitlesClient client(&settings);
        client.verify();
        QCOMPARE(client.keyStatus() + ' ' + client.loginStatus(), QStringLiteral("none none"));
        QCOMPARE(service.requests.size(), 0);
    }

    void endedLoginIsRenewedOnce_data()
    {
        QTest::addColumn<QByteArray>("accepted");
        QTest::addColumn<QString>("saved");
        QTest::newRow("renewed") << QByteArray("bearer token-2") << "Movie.en.srt";
        QTest::newRow("refused again") << QByteArray("bearer nothing") << "error";
    }
    void endedLoginIsRenewedOnce()
    {
        QFETCH(const QByteArray, accepted);
        QFETCH(const QString, saved);
        FakeService service;
        service.answer = [&](const QByteArray &asked) {
            if (asked.contains("/login"))
                return qMakePair(200, "{\"token\":\"token-" + QByteArray::number(service.asks("/login")) + "\"}");
            if (asked.contains("/download") && !asked.toLower().contains(accepted))
                return qMakePair(401, QByteArray("{}"));
            return qMakePair(0, QByteArray());
        };
        account("my-key", "me", "secret");
        QTemporaryDir dir;
        QCOMPARE(download(dir), saved);
        QCOMPARE(service.asks("/login"), 2);
        QCOMPARE(service.asks("/download"), 2);
        QVERIFY(service.requests.first().contains("\"password\":\"secret\""));
    }

    void wrongLoginStillDownloads()
    {
        FakeService service;
        service.answer = [](const QByteArray &asked) { return qMakePair(asked.contains("/login") ? 401 : 0, QByteArray("{}")); };
        account("my-key", "me", "wrong");
        AppSettings settings;
        OpenSubtitlesClient client(&settings);
        QSignalSpy saved(&client, &OpenSubtitlesClient::downloaded), error(&client, &OpenSubtitlesClient::error);
        QTemporaryDir dir;
        client.download(1, dir.filePath("Movie.mkv"), "en");
        QTRY_COMPARE(saved.size(), 1);
        QCOMPARE(error.size(), 1);
        QVERIFY(QFile::exists(dir.filePath("Movie.en.srt")));
    }

    void downloadIsAlwaysASubtitleFile()
    {
        FakeService service;
        QTemporaryDir dir;
        service.fileName = "a.ASS";
        QCOMPARE(download(dir), QStringLiteral("Movie.en.ass"));
        service.fileName = "a.desktop";
        QCOMPARE(download(dir), QStringLiteral("Movie.en.srt"));
        QCOMPARE(download(dir, "../x"), QStringLiteral("Movie.sub.srt"));
        QCOMPARE(download(dir, "pt-br"), QStringLiteral("Movie.pt-br.srt"));
    }

    void stalledDownloadEnds()
    {
        FakeService service;
        service.silent = true;
        QTemporaryDir dir;
        QCOMPARE(download(dir, "en", 300), QStringLiteral("error"));
        QVERIFY(QDir(dir.path()).isEmpty());
    }

    void hugeDownloadEnds()
    {
        FakeService service;
        service.content = QByteArray(11 * 1024 * 1024, 'x');
        QTemporaryDir dir;
        QCOMPARE(download(dir), QStringLiteral("error"));
        QVERIFY(QDir(dir.path()).isEmpty());
    }

    void status()
    {
        QCOMPARE(OpenSubtitlesClient::statusOf(200), QStringLiteral("valid"));
        QCOMPARE(OpenSubtitlesClient::statusOf(401), QStringLiteral("invalid"));
        QCOMPARE(OpenSubtitlesClient::statusOf(403), QStringLiteral("invalid"));
        QCOMPARE(OpenSubtitlesClient::statusOf(429), QStringLiteral("error"));
        QCOMPARE(OpenSubtitlesClient::statusOf(503), QStringLiteral("error"));
        QCOMPARE(OpenSubtitlesClient::statusOf(0), QStringLiteral("offline"));
    }

    void languages()
    {
        QCOMPARE(OpenSubtitlesClient::languagesFor("en,eng,de"), QStringLiteral("de,en"));
        QCOMPARE(OpenSubtitlesClient::languagesFor(" UKR , fr "), QStringLiteral("fr,uk"));
        QCOMPARE(OpenSubtitlesClient::languagesFor("xyz,"), QStringLiteral("en"));
        QCOMPARE(OpenSubtitlesClient::languagesFor(""), QStringLiteral("en"));
    }

    void resultsOrder()
    {
        const QVariantList r = OpenSubtitlesClient::parseResults(R"({"data": [
            {"attributes": {"release": "Popular", "language": "en", "download_count": 900,
                            "files": [{"file_id": 1, "file_name": "a.srt"}]}},
            {"attributes": {"release": "", "language": "en", "download_count": 5, "moviehash_match": true,
                            "hearing_impaired": true, "files": [{"file_id": 2, "file_name": "exact.srt"}]}},
            {"attributes": {"release": "No files", "files": []}},
            {"attributes": {"release": "Less popular", "language": "de", "download_count": 10,
                            "files": [{"file_id": 3, "file_name": "c.srt"}]}}]})");
        QCOMPARE(r.size(), 3);
        QCOMPARE(r.at(0).toMap().value("fileId").toInt(), 2);
        QCOMPARE(r.at(0).toMap().value("name").toString(), QStringLiteral("exact.srt"));
        QVERIFY(r.at(0).toMap().value("hearingImpaired").toBool());
        QCOMPARE(r.at(1).toMap().value("fileId").toInt(), 1);
        QCOMPARE(r.at(2).toMap().value("language").toString(), QStringLiteral("de"));
        QVERIFY(OpenSubtitlesClient::parseResults("not json").isEmpty());
    }
};

QTEST_GUILESS_MAIN(TstOpenSubtitles)
#include "tst_opensubtitles.moc"
