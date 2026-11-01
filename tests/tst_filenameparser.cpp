#include <QTest>

#include "core/FilenameParser.h"

class TstFilenameParser : public QObject {
    Q_OBJECT
private slots:
    void parse_data()
    {
        QTest::addColumn<QString>("name");
        QTest::addColumn<QString>("title");
        QTest::addColumn<int>("year");
        QTest::addColumn<int>("season");
        QTest::addColumn<int>("episode");

        QTest::newRow("release dots") << "The.Matrix.1999.1080p.BluRay.x264-GROUP.mkv" << "The Matrix" << 1999 << -1 << -1;
        QTest::newRow("parens") << "Heat (1995).mkv" << "Heat" << 1995 << -1 << -1;
        QTest::newRow("year in title") << "2001 A Space Odyssey (1968).mp4" << "2001 A Space Odyssey" << 1968 << -1 << -1;
        QTest::newRow("brackets") << "Dune Part Two [2024] [2160p] [HDR].mkv" << "Dune Part Two" << 2024 << -1 << -1;
        QTest::newRow("no year") << "Inception.mkv" << "Inception" << 0 << -1 << -1;
        QTest::newRow("dots in name") << "Mr. Robot - S01E02.mkv" << "Mr. Robot" << 0 << 1 << 2;
        QTest::newRow("sxe") << "Breaking.Bad.S02E05.720p.HDTV.x264.mkv" << "Breaking Bad" << 0 << 2 << 5;
        QTest::newRow("sxe lower") << "the office us s03e10.mp4" << "the office us" << 0 << 3 << 10;
        QTest::newRow("nxn") << "Friends 1x02 The One with the Sonogram.avi" << "Friends" << 0 << 1 << 2;
        QTest::newRow("multi") << "Show.Name.S01E01E02.mkv" << "Show Name" << 0 << 1 << 1;
        QTest::newRow("anime") << "[SubsPlease] Frieren - 03 (1080p) [ABCD1234].mkv" << "Frieren" << 0 << -1 << 3;
        QTest::newRow("episode word") << "Planet Earth Episode 4.mkv" << "Planet Earth" << 0 << -1 << 4;
        QTest::newRow("wordy") << "Sherlock Season 2 Episode 3.mkv" << "Sherlock" << 0 << 2 << 3;
        QTest::newRow("web-dl") << "Oppenheimer.2023.WEB-DL.1080p.mkv" << "Oppenheimer" << 2023 << -1 << -1;
        QTest::newRow("year range") << "The.Pink.Panther_Classic.Cartoon.Collection.1964-1980.BDRip_[teko]" << "The Pink Panther Classic Cartoon Collection" << 1964 << -1 << -1;
        QTest::newRow("underscores") << "blade_runner_2049_2017_remux.mkv" << "blade runner 2049" << 2017 << -1 << -1;
    }

    void parse()
    {
        QFETCH(QString, name);
        QFETCH(QString, title);
        QFETCH(int, year);
        QFETCH(int, season);
        QFETCH(int, episode);
        const ParsedName p = FilenameParser::parse(name);
        QCOMPARE(p.title, title);
        QCOMPARE(p.year, year);
        QCOMPARE(p.season, season);
        QCOMPARE(p.episode, episode);
    }

    void multiEpisodeEnd()
    {
        QCOMPARE(FilenameParser::parse("Show.Name.S01E01-E02.mkv").episodeEnd, 2);
    }

    void seasonFolders()
    {
        QCOMPARE(FilenameParser::seasonFromFolder("Season 1"), 1);
        QCOMPARE(FilenameParser::seasonFromFolder("season.03"), 3);
        QCOMPARE(FilenameParser::seasonFromFolder("S02"), 2);
        QCOMPARE(FilenameParser::seasonFromFolder("Staffel 4"), 4);
        QCOMPARE(FilenameParser::seasonFromFolder("Specials"), 0);
        QCOMPARE(FilenameParser::seasonFromFolder("Breaking Bad"), -1);
    }

    void normalized()
    {
        QCOMPARE(FilenameParser::normalized("The Office (US)"), QString("office us"));
        QCOMPARE(FilenameParser::normalized("Fast & Furious"), QString("fast and furious"));
    }

    void videoFiles()
    {
        QVERIFY(FilenameParser::isVideoFile("a.MKV"));
        QVERIFY(FilenameParser::isVideoFile("b.m2ts"));
        QVERIFY(!FilenameParser::isVideoFile("c.srt"));
        QVERIFY(!FilenameParser::isVideoFile("movie.nfo"));
    }
};

QTEST_GUILESS_MAIN(TstFilenameParser)
#include "tst_filenameparser.moc"
