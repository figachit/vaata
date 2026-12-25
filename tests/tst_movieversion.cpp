#include <QTest>

#include "core/MovieVersion.h"

class TstMovieVersion : public QObject {
    Q_OBJECT

    static QVariantMap file(int id, int w, int h, bool hdr = false, qint64 bitrate = 0, int checked = 1)
    {
        return {{"id", id},   {"video_width", w},   {"video_height", h},
                {"hdr", hdr}, {"bitrate", bitrate}, {"quality_checked", checked}};
    }

private slots:
    void quality_data()
    {
        QTest::addColumn<int>("w");
        QTest::addColumn<int>("h");
        QTest::addColumn<bool>("hdr");
        QTest::addColumn<QString>("name");
        QTest::newRow("4K HDR") << 3840 << 2160 << true << "4K HDR";
        QTest::newRow("4K, bars cut off") << 3840 << 1600 << false << "4K";
        QTest::newRow("cinema 4K") << 4096 << 1716 << false << "4K";
        QTest::newRow("1080p, bars cut off") << 1920 << 800 << false << "1080p";
        QTest::newRow("1080p in 4:3") << 1440 << 1080 << false << "1080p";
        QTest::newRow("1440p") << 2560 << 1440 << false << "1440p";
        QTest::newRow("720p") << 1280 << 536 << false << "720p";
        QTest::newRow("PAL") << 720 << 576 << false << "576p";
        QTest::newRow("NTSC") << 720 << 480 << false << "480p";
        QTest::newRow("8K") << 7680 << 4320 << false << "8K";
        QTest::newRow("turned") << 1080 << 1920 << false << "1080p";
        QTest::newRow("unknown") << 0 << 0 << true << "";
    }
    void quality()
    {
        QFETCH(int, w);
        QFETCH(int, h);
        QFETCH(bool, hdr);
        QTEST(MovieVersion::quality(w, h, hdr), "name");
    }

    void betterComesFirst()
    {
        using MovieVersion::better;
        const QVariantMap uhd = file(1, 3840, 1600), hd = file(2, 1920, 1080, true, 90'000'000);
        QVERIFY(better(uhd, hd) && !better(hd, uhd)); // size before everything
        QVERIFY(better(file(1, 1920, 1080, true), file(2, 1920, 800, false, 9000))); // then HDR
        QVERIFY(better(file(1, 1920, 800, false, 9000), file(2, 1920, 1080, false, 8000))); // then bitrate, not the bars
        QVERIFY(better(file(2, 1920, 1080), file(1, 1920, 1080))); // then the last added
        QVERIFY(!better(uhd, uhd));
    }

    void unknownComesLast()
    {
        const QVariantMap small = file(1, 640, 360);
        for (const int checked : {0, 2})
            QVERIFY(MovieVersion::better(small, file(9, 3840, 2160, true, 1, checked)));
        QVERIFY(MovieVersion::better(small, file(9, 0, 0))); // read, but it has no picture
    }

    void bitrateFromSizeAndLength()
    {
        QVariantMap a = file(1, 1920, 1080), b = file(2, 1920, 1080);
        a["size"] = 2000;
        b["size"] = 1000;
        a["duration"] = b["duration"] = 10;
        QVERIFY(MovieVersion::better(a, b));
    }
};

QTEST_GUILESS_MAIN(TstMovieVersion)
#include "tst_movieversion.moc"
