#include <QTest>

#include "subs/OpenSubtitlesClient.h"

// The OpenSubtitles parts that need no network.
class TstOpenSubtitles : public QObject {
    Q_OBJECT
private slots:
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
