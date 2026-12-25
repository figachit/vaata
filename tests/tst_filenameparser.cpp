#include <QTest>

#include "core/FilenameParser.h"

class TstFilenameParser : public QObject {
    Q_OBJECT
private slots:
    void edition_data()
    {
        QTest::addColumn<QString>("file");
        QTest::addColumn<QString>("folder");
        QTest::addColumn<QString>("edition");
        QTest::newRow("dots") << "Movie.2001.Extended.1080p.mkv" << "" << "Extended";
        QTest::newRow("cut") << "Movie (2001) Extended Cut.mkv" << "" << "Extended";
        QTest::newRow("director's") << "Movie (2001) Director's Cut.mkv" << "" << "Director's Cut";
        QTest::newRow("directors") << "Movie.2001.Directors.Cut.mkv" << "" << "Director's Cut";
        QTest::newRow("curly") << QString::fromUtf8("Movie (2001) Director\xe2\x80\x99s Cut.mkv") << "" << "Director's Cut";
        QTest::newRow("final") << "Blade.Runner.1982.Final.Cut.2160p.mkv" << "" << "Final Cut";
        QTest::newRow("theatrical") << "Movie.2001.Theatrical.mkv" << "" << "Theatrical";
        QTest::newRow("unrated") << "Movie.2001.UNRATED.mkv" << "" << "Unrated";
        QTest::newRow("uncut") << "Movie.2001.Uncut.mkv" << "" << "Uncut";
        QTest::newRow("special") << "Movie [2001] [Special Edition].mkv" << "" << "Special Edition";
        QTest::newRow("remastered") << "Movie_2001_remastered.mkv" << "" << "Remastered";
        QTest::newRow("imax") << "Movie.2001.IMAX.mkv" << "" << "IMAX";
        QTest::newRow("two") << "Movie.2001.Extended.Remastered.mkv" << "" << "Extended Remastered";
        QTest::newRow("plex") << "Movie (2001) {edition-Black & Chrome}.mkv" << "" << "Black & Chrome";
        QTest::newRow("no year") << "Movie.Extended.1080p.mkv" << "" << "Extended";
        QTest::newRow("folder") << "movie.mkv" << "Movie (2001) Unrated" << "Unrated";
        QTest::newRow("file first") << "Movie.2001.IMAX.mkv" << "Movie (2001) Unrated" << "IMAX";
        QTest::newRow("title 1") << "Uncut Gems (2019).mkv" << "" << "";
        QTest::newRow("title 2") << "The Final Cut (2004).mkv" << "The Final Cut (2004)" << "";
        QTest::newRow("title 3") << "The Final Cut 1080p.mkv" << "" << "";
        QTest::newRow("part of a word") << "Movie.2001.Extendedness.mkv" << "" << "";
        QTest::newRow("none") << "Movie.2001.1080p.mkv" << "Movie (2001)" << "";
        QTest::newRow("empty") << "" << "" << "";
        QTest::newRow("empty plex") << "Movie (2001) {edition-}.mkv" << "" << "";
        QTest::newRow("very long") << QString(5000, 'a') + ".2001.Extended.mkv" << QString(5000, '(') << "Extended";
    }
    void edition()
    {
        QFETCH(QString, file);
        QFETCH(QString, folder);
        QTEST(FilenameParser::edition(file, folder), "edition");
    }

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
        // A date is not a release year.
        QTest::newRow("date") << "Birthday 2023-05-14.mp4" << "Birthday 2023-05-14" << 0 << -1 << -1;
        QTest::newRow("date, day first") << "Trip 14-05-2023.mp4" << "Trip 14-05-2023" << 0 << -1 << -1;
        QTest::newRow("date with dots") << "Trip.2023.05.14.mp4" << "Trip 2023 05 14" << 0 << -1 << -1;
        QTest::newRow("date with underscores") << "Trip_2023_05_14.mp4" << "Trip 2023 05 14" << 0 << -1 << -1;
        QTest::newRow("year, then resolution") << "Heat.1995.1080p.mkv" << "Heat" << 1995 << -1 << -1;
        QTest::newRow("numbers, then year") << "Ocean's 11 2001.mkv" << "Ocean's 11" << 2001 << -1 << -1;
        // Words that are tags in release names, but titles' own words before the year.
        QTest::newRow("Web") << "Charlottes.Web.2006.1080p.BluRay.x264.mkv" << "Charlottes Web" << 2006 << -1 << -1;
        QTest::newRow("Limited") << "The Darjeeling Limited (2007).mkv" << "The Darjeeling Limited" << 2007 << -1 << -1;
        QTest::newRow("Sub") << "The Sub (2017).mkv" << "The Sub" << 2017 << -1 << -1;
        QTest::newRow("tag words after the year") << "Heat.1995.Limited.WEB.mkv" << "Heat" << 1995 << -1 << -1;
        QTest::newRow("clear tags before the year") << "Alien.1080p.BluRay.1979.mkv" << "Alien" << 1979 << -1 << -1;
        QTest::newRow("tag words, no year") << "Heat.Limited.1080p.mkv" << "Heat" << 0 << -1 << -1;
        QTest::newRow("tag words of an episode") << "Show.Limited.2010.S01E02.mkv" << "Show" << 2010 << 1 << 2;
        QTest::newRow("dash and year") << "Ghost in the Shell - 1995.mkv" << "Ghost in the Shell" << 1995 << -1 << -1;
        QTest::newRow("long anime") << "One Piece - 1095.mkv" << "One Piece" << 0 << -1 << 1095;
        QTest::newRow("year to come") << "Blade.Runner.2049.mkv" << "Blade Runner 2049" << 0 << -1 << -1;
        QTest::newRow("site") << "www.site.com - Heat.1995.1080p.mkv" << "Heat" << 1995 << -1 << -1;
        QTest::newRow("site in brackets") << "[ www.site.com ] - Heat.1995.mkv" << "Heat" << 1995 << -1 << -1;
        QTest::newRow("site without www") << "YTS.MX - Heat 1995.mkv" << "Heat" << 1995 << -1 << -1;
        QTest::newRow("a film named like a site") << "Startup.com - 2001.mkv" << "Startup.com" << 2001 << -1 << -1;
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
        for (const auto &[name, end] : QList<std::pair<const char *, int>>{{"Show.Name.S01E01-E02.mkv", 2},
                                                                           {"Show.S01E01E02E03.mkv", 3},
                                                                           {"Show.S01E01-03.mkv", 3},
                                                                           {"Show.S01E01-S01E02.mkv", 2},
                                                                           {"Show 1x01-02.mkv", 2},
                                                                           {"Show 1x01x02.mkv", 2},
                                                                           // One episode, whatever number follows.
                                                                           {"Show.S01E01.1080p.WEB.mkv", -1},
                                                                           {"Show S01E01 720p.mkv", -1},
                                                                           {"Show.S01E01-720p.mkv", -1},
                                                                           {"Show.S01E01-10bit.mkv", -1},
                                                                           {"Show.S01E01-x264.mkv", -1},
                                                                           {"Show.S01E01_2023-11-05.mkv", -1},
                                                                           {"Show S01E01 - 24 Hours.mkv", -1}}) {
            const ParsedName p = FilenameParser::parse(name);
            QCOMPARE(p.season, 1);
            QCOMPARE(p.episode, 1);
            QVERIFY2(p.episodeEnd == end, name);
        }
    }

    void episodeStyles()
    {
        QCOMPARE(FilenameParser::parse("S01xE02.mkv").episode, 2);
        QCOMPARE(FilenameParser::parse("Show.S01E01b.mkv").episodePart, 2);
        QCOMPARE(FilenameParser::parse("Show.S01E01.avi").episodePart, 0);
        // An episode called "Part 2" is not a part of a film.
        const ParsedName p = FilenameParser::parse("Show.S02E05.The.End.Part.2.1080p.mkv");
        QCOMPARE(p.episode, 5);
        QCOMPARE(p.part, 0);
    }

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
        QCOMPARE(FilenameParser::alternateTitles("Heat.Extended.1995.1080p.mkv"), QStringList{"Heat"});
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
