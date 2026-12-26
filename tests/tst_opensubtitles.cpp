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

#include "core/AppSettings.h"
#include "subs/OpenSubtitlesClient.h"

namespace {
// The service: names a file when asked for one, then serves it. `silent`: the file's headers come, its content never does.
class FakeService : public QTcpServer {
public:
    QString fileName = QStringLiteral("a.srt");
    QByteArray content = "new";
    bool silent = false;

    FakeService()
    {
        connect(this, &QTcpServer::newConnection, this, [this]() {
            QTcpSocket *s = nextPendingConnection();
            connect(s, &QTcpSocket::readyRead, s, [this, s]() {
                const QByteArray asked = s->readAll();
                if (!asked.startsWith("GET") && !asked.startsWith("POST"))
                    return; // the rest of a request that was answered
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
    QString base() const { return QStringLiteral("http://127.0.0.1:%1").arg(serverPort()); }
};

QByteArray contentOf(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}
} // namespace

// The OpenSubtitles client: what it reads from the answers, and what a download leaves on the drive.
class TstOpenSubtitles : public QObject {
    Q_OBJECT

    // Downloads for Movie.mkv in `dir`: the saved file's name, or "error".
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

private slots:
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }

    void downloadNeverOverwrites()
    {
        FakeService service;
        QTemporaryDir dir;
        QCOMPARE(download(dir), QStringLiteral("Movie.en.srt"));
        QCOMPARE(download(dir), QStringLiteral("Movie.en.srt")); // the same file again is not a second one
        service.content = "other";
        QCOMPARE(download(dir), QStringLiteral("Movie.en.2.srt"));
        service.content = "third";
        QCOMPARE(download(dir), QStringLiteral("Movie.en.3.srt"));
        QCOMPARE(contentOf(dir.filePath("Movie.en.srt")), QByteArray("new"));
        QCOMPARE(contentOf(dir.filePath("Movie.en.2.srt")), QByteArray("other"));
        QCOMPARE(contentOf(dir.filePath("Movie.en.3.srt")), QByteArray("third"));
    }

    // The name comes from outside: it decides only between the kinds of subtitles there are.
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
        QCOMPARE(OpenSubtitlesClient::languagesFor("xyz,"), QStringLiteral("en")); // nothing usable: English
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
        QCOMPARE(r.size(), 3); // the one without files is left out
        // The file's own hash match first, then by downloads.
        QCOMPARE(r.at(0).toMap().value("fileId").toInt(), 2);
        QCOMPARE(r.at(0).toMap().value("name").toString(), QStringLiteral("exact.srt")); // no release name: file name
        QVERIFY(r.at(0).toMap().value("hearingImpaired").toBool());
        QCOMPARE(r.at(1).toMap().value("fileId").toInt(), 1);
        QCOMPARE(r.at(2).toMap().value("language").toString(), QStringLiteral("de"));
        QVERIFY(OpenSubtitlesClient::parseResults("not json").isEmpty());
    }
};

QTEST_GUILESS_MAIN(TstOpenSubtitles)
#include "tst_opensubtitles.moc"
