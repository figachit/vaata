#include <QJsonDocument>
#include <QTest>

#include "player/MpvNode.h"
#include "player/TrailerResolver.h"

// mpv node conversions and yt-dlp's answer for trailers.
class TstPlayer : public QObject {
    Q_OBJECT

    static QVariant roundTrip(const QVariant &v)
    {
        MpvNode::Builder b(v);
        return MpvNode::toVariant(b.node());
    }

private slots:
    void scalars()
    {
        QCOMPARE(roundTrip(QStringLiteral("hevc")), QVariant(QStringLiteral("hevc")));
        QCOMPARE(roundTrip(true), QVariant(true));
        QCOMPARE(roundTrip(42), QVariant(qlonglong(42)));
        QCOMPARE(roundTrip(1.5), QVariant(1.5));
        // Whole doubles (all QML numbers) go as integers: mpv's integer
        // properties (sid, chapter) refuse doubles.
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
};

QTEST_GUILESS_MAIN(TstPlayer)
#include "tst_player.moc"
