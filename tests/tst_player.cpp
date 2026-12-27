#include <QFile>
#include <QJsonDocument>
#include <QSignalSpy>
#include <QTcpServer>
#include <QTemporaryDir>
#include <QTest>
#include <clocale>

#include "player/MpvNode.h"
#include "player/TrailerResolver.h"

class TstPlayer : public QObject {
    Q_OBJECT

    static QVariant roundTrip(const QVariant &v)
    {
        MpvNode::Builder b(v);
        return MpvNode::toVariant(b.node());
    }

private slots:
    void initTestCase() { std::setlocale(LC_NUMERIC, "C"); } // libmpv requires it

    void fakeFilmsContactNobody_data()
    {
        QTest::addColumn<QString>("name");
        QTest::addColumn<QByteArray>("content");
        const QByteArray hls = "#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\nhttp://HOST/a.ts\n#EXT-X-ENDLIST\n";
        const QByteArray edl = "# mpv EDL v0\nhttp://HOST/a.ts,0,4\n";
        QTest::newRow("stream list") << "Film.mkv" << hls;
        QTest::newRow("playlist") << "Film.mp4" << QByteArray("#EXTM3U\n#EXTINF:4,x\nhttp://HOST/a.ts\n");
        QTest::newRow("edit list") << "Film.mkv" << edl;
        QTest::newRow("edit list named as a disc") << "Film.iso" << edl;
    }
    void fakeFilmsContactNobody()
    {
        QFETCH(QString, name);
        QFETCH(QByteArray, content);
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        QTemporaryDir dir;
        QFile film(dir.filePath(name));
        QVERIFY(film.open(QIODevice::WriteOnly));
        film.write(content.replace("HOST", "127.0.0.1:" + QByteArray::number(server.serverPort())));
        film.close();

        mpv_handle *mpv = mpv_create();
        const auto end = qScopeGuard([mpv]() { mpv_terminate_destroy(mpv); });
        for (const char *off : {"vo", "ao"})
            mpv_set_option_string(mpv, off, "null");
        QVERIFY(mpv_initialize(mpv) >= 0);
        MpvNode::load(mpv, film.fileName(), 0);
        bool ended = false;
        const auto done = [&]() {
            ended |= mpv_wait_event(mpv, 0)->event_id == MPV_EVENT_END_FILE;
            return ended || server.hasPendingConnections();
        };
        QTRY_VERIFY(done());
        QTest::qWait(100);
        QVERIFY(!server.hasPendingConnections());
        QVERIFY(ended);
    }

    void trackNames()
    {
        QCOMPARE(MpvNode::languageName("eng"), QStringLiteral("English"));
        QCOMPARE(MpvNode::languageName("zh-Hans"), QStringLiteral("Chinese"));
        QCOMPARE(MpvNode::languageName("pt_BR"), QStringLiteral("Portuguese"));
        QCOMPARE(MpvNode::languageName("qqq"), QStringLiteral("qqq"));
        QCOMPARE(MpvNode::trackName("eng", "Commentary"), QStringLiteral("English \u2013 Commentary"));
        QCOMPARE(MpvNode::trackName("eng", "English"), QStringLiteral("English"));
        QCOMPARE(MpvNode::trackName("eng", " english "), QStringLiteral("English"));
        QCOMPARE(MpvNode::trackName("eng", "eng"), QStringLiteral("English"));
        QCOMPARE(MpvNode::trackName("jpn", "日本語字幕"), QStringLiteral("Japanese \u2013 日本語字幕"));
        QCOMPARE(MpvNode::trackName("", ""), QStringLiteral("Unknown"));
        QCOMPARE(MpvNode::trackName("", "Director"), QStringLiteral("Unknown \u2013 Director"));
    }

    void droppedVideo()
    {
        const auto track = [](const char *type, bool selected, bool image = false) {
            return QVariant(QVariantMap{{"type", QString::fromLatin1(type)}, {"selected", selected}, {"image", image}});
        };
        QVERIFY(MpvNode::videoDropped({track("video", false), track("audio", true)}));
        QVERIFY(!MpvNode::videoDropped({track("video", true), track("audio", true)}));
        QVERIFY(!MpvNode::videoDropped({track("video", false), track("video", true)}));
        QVERIFY(!MpvNode::videoDropped({track("audio", true)}));
        QVERIFY(!MpvNode::videoDropped({track("video", false, true), track("audio", true)}));
        QVERIFY(!MpvNode::videoDropped({}));
    }

    void scalars()
    {
        QCOMPARE(roundTrip(QStringLiteral("hevc")), QVariant(QStringLiteral("hevc")));
        QCOMPARE(roundTrip(true), QVariant(true));
        QCOMPARE(roundTrip(42), QVariant(qlonglong(42)));
        QCOMPARE(roundTrip(1.5), QVariant(1.5));
        QCOMPARE(roundTrip(3.0), QVariant(qlonglong(3)));
    }

    void nested()
    {
        const QVariantMap in{{"list", QVariantList{QStringLiteral("a"), 2, false}}, {"name", QStringLiteral("Ünïcode")}};
        const QVariantMap out = roundTrip(in).toMap();
        QCOMPARE(out.value("name").toString(), QStringLiteral("Ünïcode"));
        QCOMPARE(out.value("list").toList(), (QVariantList{QStringLiteral("a"), qlonglong(2), false}));
    }

    void trailerSeparateStreams()
    {
        const auto info = QJsonDocument::fromJson("{\"requested_formats\": ["
                                                  "{\"vcodec\": \"vp9\", \"url\": \"https://v\"},"
                                                  "{\"vcodec\": \"none\", \"url\": \"https://a\"}],"
                                                  "\"http_headers\": {\"User-Agent\": \"UA/1\"}}")
                              .object();
        const auto s = TrailerResolver::streamsFrom(info);
        QCOMPARE(s.video, QStringLiteral("https://v"));
        QCOMPARE(s.audio, QStringLiteral("https://a"));
        QCOMPARE(s.userAgent, QStringLiteral("UA/1"));
    }

    void trailerOneStream()
    {
        const auto s = TrailerResolver::streamsFrom(QJsonDocument::fromJson("{\"url\": \"https://both\"}").object());
        QCOMPARE(s.video, QStringLiteral("https://both"));
        QVERIFY(s.audio.isEmpty());
        QVERIFY(TrailerResolver::streamsFrom({}).video.isEmpty());
    }

    void trailerHeightPicked()
    {
        const auto info = QJsonDocument::fromJson("{\"requested_formats\": ["
                                                  "{\"vcodec\": \"vp9\", \"height\": 1080, \"url\": \"https://v\"},"
                                                  "{\"vcodec\": \"none\", \"url\": \"https://a\"}]}")
                              .object();
        QCOMPARE(TrailerResolver::streamsFrom(info).height, 1080);
    }

    void trailerCaptions()
    {
        const auto info
            = QJsonDocument::fromJson("{\"language\": \"en-US\","
                                      "\"subtitles\": {\"fr\": [{\"ext\": \"srv3\", \"url\": \"https://fr3\"}, {\"ext\": "
                                      "\"vtt\", \"url\": \"https://fr\"}]},"
                                      "\"automatic_captions\": {\"en\": [{\"ext\": \"vtt\", \"url\": \"https://en\"}],"
                                      "\"de\": [{\"ext\": \"vtt\", \"url\": \"https://de\"}]}}")
                  .object();
        const auto c = TrailerResolver::captionsFrom(info);
        QCOMPARE(c.size(), 2);
        QCOMPARE(c[0].toMap().value("url").toString(), QStringLiteral("https://fr"));
        QVERIFY(!c[0].toMap().value("auto").toBool());
        QCOMPARE(c[1].toMap().value("code").toString(), QStringLiteral("en"));
        QVERIFY(c[1].toMap().value("auto").toBool());
        QVERIFY(TrailerResolver::captionsFrom({}).isEmpty());
    }

    void trailerCaptionsSkipsAutoWhenManualExists()
    {
        const auto info
            = QJsonDocument::fromJson("{\"subtitles\": {\"en\": [{\"ext\": \"vtt\", \"url\": \"https://m\"}]},"
                                      "\"automatic_captions\": {\"en-orig\": [{\"ext\": \"vtt\", \"url\": \"https://a\"}]}}")
                  .object();
        QCOMPARE(TrailerResolver::captionsFrom(info).size(), 1);
        const auto regional
            = QJsonDocument::fromJson("{\"subtitles\": {\"en-US-x1\": [{\"ext\": \"vtt\", \"url\": \"https://m\"}]},"
                                      "\"automatic_captions\": {\"en-orig\": [{\"ext\": \"vtt\", \"url\": \"https://a\"}]}}")
                  .object();
        const auto c = TrailerResolver::captionsFrom(regional);
        QCOMPARE(c.size(), 1);
        QCOMPARE(c[0].toMap().value("code").toString(), QStringLiteral("en"));
    }

    void trailerQualities()
    {
        const auto info = QJsonDocument::fromJson("{\"requested_formats\": [{}, {}],"
                                                  "\"formats\": ["
                                                  "{\"height\": 1080, \"vcodec\": \"avc1\", \"acodec\": \"none\", \"protocol\": "
                                                  "\"https\", \"tbr\": 2000, \"url\": \"https://1080a\"},"
                                                  "{\"height\": 1080, \"vcodec\": \"vp9\", \"acodec\": \"none\", \"protocol\": "
                                                  "\"https\", \"tbr\": 2600, \"url\": \"https://1080v\"},"
                                                  "{\"height\": 1080, \"vcodec\": \"av01.0\", \"acodec\": \"none\", "
                                                  "\"protocol\": \"https\", \"tbr\": 9000, \"url\": \"https://av1\"},"
                                                  "{\"height\": 720, \"vcodec\": \"avc1\", \"acodec\": \"none\", \"protocol\": "
                                                  "\"https\", \"tbr\": 1000, \"url\": \"https://720\"},"
                                                  "{\"height\": 1440, \"vcodec\": \"vp9\", \"acodec\": \"none\", \"protocol\": "
                                                  "\"https\", \"tbr\": 9000, \"url\": \"https://1440\"},"
                                                  "{\"height\": 360, \"vcodec\": \"avc1\", \"acodec\": \"mp4a\", \"protocol\": "
                                                  "\"https\", \"tbr\": 500, \"url\": \"https://both\"},"
                                                  "{\"height\": 480, \"vcodec\": \"avc1\", \"acodec\": \"none\", \"protocol\": "
                                                  "\"m3u8_native\", \"tbr\": 700, \"url\": \"https://hls\"}]}")
                              .object();
        const auto q = TrailerResolver::qualitiesFrom(info);
        QCOMPARE(q.size(), 2);
        QCOMPARE(q[0].toMap().value("height").toInt(), 1080);
        QCOMPARE(q[0].toMap().value("url").toString(), QStringLiteral("https://1080v"));
        QCOMPARE(q[1].toMap().value("height").toInt(), 720);
        QVERIFY(TrailerResolver::qualitiesFrom(QJsonDocument::fromJson("{\"url\": \"https://both\"}").object()).isEmpty());
    }

    void trailerQualitiesComeAsTheTrailerDoes()
    {
        const auto info = QJsonDocument::fromJson("{\"requested_formats\": [{\"vcodec\": \"vp9\", \"protocol\": \"m3u8_native\"},"
                                                  "{\"vcodec\": \"none\", \"protocol\": \"m3u8_native\"}],"
                                                  "\"formats\": ["
                                                  "{\"height\": 1080, \"vcodec\": \"vp9\", \"acodec\": \"none\", \"protocol\": "
                                                  "\"https\", \"tbr\": 9000, \"url\": \"https://file\"},"
                                                  "{\"height\": 1080, \"vcodec\": \"vp9\", \"acodec\": \"none\", \"protocol\": "
                                                  "\"m3u8_native\", \"tbr\": 2000, \"url\": \"https://hls\"}]}")
                              .object();
        const auto q = TrailerResolver::qualitiesFrom(info);
        QCOMPARE(q.size(), 1);
        QCOMPARE(q[0].toMap().value("url").toString(), QStringLiteral("https://hls"));
    }

    void trailerErrorsSayWhy_data()
    {
        QTest::addColumn<QString>("said");
        QTest::addColumn<QString>("shown");
        const QString country = QStringLiteral("This trailer isn't available in your country.");
        const QString gone = QStringLiteral("This trailer is no longer available.");
        const QString elsewhere = QStringLiteral("This trailer can only be watched on its website.");
        const QString refused = QStringLiteral("The video site refused this trailer. Try again later.");
        const QString connection = QStringLiteral("Couldn't load the trailer. Check your connection and try again.");
        QTest::newRow("country") << "ERROR: [youtube] x: The uploader has not made this video available in your country\n"
                                    "This video is available in Australia, New Zealand."
                                 << country;
        QTest::newRow("country, longer") << "ERROR: [youtube] x: Video unavailable. The uploader has not made this video "
                                            "available in your country"
                                         << country;
        QTest::newRow("unavailable") << "ERROR: [youtube] x: Video unavailable. This video is not available" << gone;
        QTest::newRow("private") << "ERROR: [youtube] x: Private video. Sign in if you've been granted access" << gone;
        QTest::newRow("vimeo, gone") << "ERROR: [vimeo] 1: Unable to download webpage: HTTP Error 404: Not Found" << gone;
        QTest::newRow("age") << "ERROR: [youtube] x: Sign in to confirm your age. This video may be inappropriate" << elsewhere;
        QTest::newRow("vimeo, embed only") << "ERROR: [vimeo] 1: Cannot download embed-only video without embedding URL"
                                           << elsewhere;
        QTest::newRow("robot check") << "ERROR: [youtube] x: Sign in to confirm you\u2019re not a bot" << refused;
        QTest::newRow("vimeo, robot check") << "ERROR: [vimeo] 1: Unable to download webpage: HTTP Error 401: Unauthorized"
                                            << refused;
        QTest::newRow("offline") << "ERROR: [youtube] x: Unable to download API page: Failed to resolve 'www.youtube.com'"
                                 << connection;
        QTest::newRow("nothing") << "" << connection;
    }
    void trailerErrorsSayWhy()
    {
        QFETCH(const QString, said);
        QFETCH(const QString, shown);
        QCOMPARE(TrailerResolver::errorFrom(said), shown);
    }

    void trailersAskYtDlpRight_data()
    {
        QTest::addColumn<QString>("key");
        QTest::addColumn<QByteArray>("wants");
        QTest::newRow("no user settings") << "abc" << QByteArray("[ \"$1\" = --ignore-config ] && [ -n \"$YTDLP_NO_PLUGINS\" ]");
        QTest::newRow("HLS first")
            << "abc" << QByteArray("case \"$*\" in *'-f bv*'*'[protocol^=m3u8]+ba[protocol^=m3u8]/bv*'*) ;; *) false ;; esac");
        QTest::newRow("youtube") << "abc"
                                 << QByteArray("case \"$*\" in *' https://www.youtube.com/watch?v=abc') ;; *) false ;; esac");
        QTest::newRow("vimeo") << "vimeo:123"
                               << QByteArray("case \"$*\" in *' https://player.vimeo.com/video/123') ;; *) false ;; esac");
    }
    void trailersAskYtDlpRight()
    {
        QFETCH(const QString, key);
        QFETCH(const QByteArray, wants);
        QTemporaryDir bin;
        QFile fake(bin.filePath("yt-dlp"));
        QVERIFY(fake.open(QIODevice::WriteOnly));
        fake.write("#!/bin/sh\n" + wants + " && echo '{\"url\": \"https://v\"}'\n");
        fake.close();
        QVERIFY(fake.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        const QByteArray path = qgetenv("PATH");
        qputenv("PATH", QFile::encodeName(bin.path()) + ':' + path);
        const auto restore = qScopeGuard([&path]() { qputenv("PATH", path); });
        TrailerResolver trailers;
        QSignalSpy spy(&trailers, &TrailerResolver::resolved);
        trailers.resolve(key);
        QVERIFY(spy.wait(10000));
        QCOMPARE(spy.first().at(1).toString(), QStringLiteral("https://v"));
    }
};

QTEST_GUILESS_MAIN(TstPlayer)
#include "tst_player.moc"
