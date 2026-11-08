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
        QTest::newRow("year range") << "The.Pink.Panther_Classic.Cartoon.Collection.1964-1980.BDRip_[teko]"
                                    << "The Pink Panther Classic Cartoon Collection" << 1964 << -1 << -1;
        // Real-world release names.
        QTest::newRow("dot before year") << "Асфальтовые джунгли.1950" << "Асфальтовые джунгли" << 1950 << -1 << -1;
        QTest::newRow("size") << "Большие неприятности_1,46.avi" << "Большие неприятности" << 0 << -1 << -1;
        QTest::newRow("size gb") << "Вся президентская рать (1976) 1.46 Гб.avi" << "Вся президентская рать" << 1976 << -1 << -1;
        QTest::newRow("by group") << "Trois.couleurs-Blanc_by.Atropos.mkv" << "Trois couleurs-Blanc" << 0 << -1 << -1;
        QTest::newRow("bracket alt") << "Noroi [Проклятие (демона)] (2005).mkv" << "Noroi" << 2005 << -1 << -1;
        QTest::newRow("web-dlrip") << "Mucheniya.na.ostrovah.2022.WEB-DLRip.AVC.mkv" << "Mucheniya na ostrovah" << 2022 << -1
                                   << -1;
        QTest::newRow("voice tags") << "Gilda_1946_DVO_AVO_Original_Eng_Sub_Rus_Eng.BDRip-AVC_by_Indigo-child.mkv" << "Gilda"
                                    << 1946 << -1 << -1;
        QTest::newRow("hdrip group") << "Rambo.First.Blood.HDRip.Kubik.v.Kube.mkv" << "Rambo First Blood" << 0 << -1 << -1;
        QTest::newRow("criterion") << "La.Dolce.Vita.Federico.Fellini.1960.Criterion.bdrip-avc.mkv"
                                   << "La Dolce Vita Federico Fellini" << 1960 << -1 << -1;
        QTest::newRow("country tag kept") << "The Office (US)" << "The Office (US)" << 0 << -1 << -1;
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

    void multiEpisodeEnd() { QCOMPARE(FilenameParser::parse("Show.Name.S01E01-E02.mkv").episodeEnd, 2); }

    // Movie parts aren't episodes; "Part N" stays in the title (real titles
    // have it), "CD N" doesn't.
    void parts()
    {
        const ParsedName cd = FilenameParser::parse("Seven.Samurai.1954.CD2.avi");
        QCOMPARE(cd.part, 2);
        QVERIFY(!cd.isEpisode());
        QCOMPARE(cd.title, QString("Seven Samurai"));
        const ParsedName hp = FilenameParser::parse("Harry.Potter.and.the.Deathly.Hallows.Part.1.2010.1080p.mkv");
        QCOMPARE(hp.part, 1);
        QCOMPARE(hp.title, QString("Harry Potter and the Deathly Hallows Part 1"));
        QVERIFY(hp.release);
        QVERIFY(!FilenameParser::parse("VID_20230514_181203.mp4").release);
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

    void alternates()
    {
        QCOMPARE(FilenameParser::alternateTitles("Noroi [Проклятие (демона)] (2005).mkv"), QStringList{"Проклятие"});
        QVERIFY(FilenameParser::alternateTitles("Heat (1995) [1080p].mkv").isEmpty());
    }

    void cyrillic()
    {
        QCOMPARE(FilenameParser::toCyrillic("Na pososhok"), QString("На посошок"));
        QCOMPARE(FilenameParser::toCyrillic("Mucheniya na ostrovah"), QString("Мучения на островах"));
        QCOMPARE(FilenameParser::toCyrillic("To chto ty ubivaesh"), QString("То что ты убиваешь"));
        QVERIFY(FilenameParser::toCyrillic("Холодная рыба").isEmpty());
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
