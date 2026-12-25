#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

#include "core/Scanner.h"

namespace {
void touch(const QString &root, const QString &rel, qint64 size = 1024)
{
    const QString path = QDir(root).filePath(rel);
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.resize(size);
}

const ScanEntry *find(const QList<ScanEntry> &list, const QString &suffix)
{
    for (const ScanEntry &e : list)
        if (e.path.endsWith(suffix))
            return &e;
    return nullptr;
}
} // namespace

class TstScanner : public QObject {
    Q_OBJECT
private slots:
    void autoRoot()
    {
        QTemporaryDir tmp;
        const QString r = tmp.path();
        touch(r, "Heat (1995)/heat.1080p.mkv");
        touch(r, "Heat (1995)/heat-sample.mkv");
        touch(r, "Heat (1995)/Extras/Making of.mkv");
        touch(r, "Inception.2010.mkv");
        touch(r, "Breaking Bad/Season 1/Breaking.Bad.S01E01.mkv");
        touch(r, "Breaking Bad/Season 1/Breaking.Bad.S01E02.mkv");
        touch(r, "Breaking Bad/Season 2/03.mkv");
        touch(r, "The Office/The.Office.S02.1080p/The.Office.S02E04.mkv");
        touch(r, "Loose.Show.S01E01.mkv");
        touch(r, "Loose.Show.S01E02.mkv");
        touch(r, "Anime Show/[Grp] Anime Show - 05 [1080p].mkv");
        touch(r, "notes.txt");

        const QList<ScanEntry> list = Scanner::scanRoot({r, "auto", {}});

        const ScanEntry *heat = find(list, "heat.1080p.mkv");
        QVERIFY(heat);
        QCOMPARE(heat->kind, ScanEntry::Movie);
        QCOMPARE(heat->title, QString("Heat"));
        QCOMPARE(heat->year, 1995);
        QVERIFY(!find(list, "heat-sample.mkv"));
        QVERIFY(!find(list, "Making of.mkv"));

        const ScanEntry *inc = find(list, "Inception.2010.mkv");
        QVERIFY(inc);
        QCOMPARE(inc->kind, ScanEntry::Movie);

        const ScanEntry *bb1 = find(list, "Breaking.Bad.S01E01.mkv");
        const ScanEntry *bb3 = find(list, "Season 2/03.mkv");
        QVERIFY(bb1 && bb3);
        QCOMPARE(bb1->kind, ScanEntry::Episode);
        QCOMPARE(bb1->showTitle, QString("Breaking Bad"));
        QCOMPARE(bb3->kind, ScanEntry::Episode);
        QCOMPARE(bb3->season, 2);
        QCOMPARE(bb3->showKey, bb1->showKey);

        const ScanEntry *office = find(list, "The.Office.S02E04.mkv");
        QVERIFY(office);
        QCOMPARE(office->showTitle, QString("The Office"));
        QCOMPARE(office->season, 2);
        QCOMPARE(office->episode, 4);

        const ScanEntry *l1 = find(list, "Loose.Show.S01E01.mkv");
        const ScanEntry *l2 = find(list, "Loose.Show.S01E02.mkv");
        QVERIFY(l1 && l2);
        QCOMPARE(l1->kind, ScanEntry::Episode);
        QCOMPARE(l1->showKey, l2->showKey);
        QCOMPARE(l1->showTitle, QString("Loose Show"));

        const ScanEntry *anime = find(list, "Anime Show - 05 [1080p].mkv");
        QVERIFY(anime);
        QCOMPARE(anime->kind, ScanEntry::Episode);
        QCOMPARE(anime->episode, 5);
        QCOMPARE(anime->showTitle, QString("Anime Show"));

        QCOMPARE(list.size(), 9);
    }

    void moviesRootNeverGroups()
    {
        QTemporaryDir tmp;
        touch(tmp.path(), "Show.S01E01.mkv");
        const QList<ScanEntry> list = Scanner::scanRoot({tmp.path(), "movies", {}});
        QCOMPARE(list.size(), 1);
        QCOMPARE(list[0].kind, ScanEntry::Movie);
    }

    void tvRootNumbersUnmarkedFiles()
    {
        QTemporaryDir tmp;
        touch(tmp.path(), "Documentary/Part A.mkv");
        touch(tmp.path(), "Documentary/Part B.mkv");
        const QList<ScanEntry> list = Scanner::scanRoot({tmp.path(), "tv", {}});
        QCOMPARE(list.size(), 2);
        QCOMPARE(list[0].kind, ScanEntry::Episode);
        QCOMPARE(list[0].episode, 1);
        QCOMPARE(list[1].episode, 2);
        QCOMPARE(list[0].showTitle, QString("Documentary"));
    }

    void numberedCollection()
    {
        QTemporaryDir tmp;
        const QString r = tmp.path();
        const QString dir = "The.Pink.Panther_Classic.Cartoon.Collection.1964-1980.BDRip_[teko]/";
        touch(r, dir + "001_The.Pink.Phink.(1964).avi");
        touch(r, dir + "002_Pink.Pajamas.(1964).avi");
        touch(r, dir + "003_We.Give.Pink.Stamps.(1965).avi");
        touch(r, dir + "124_Supermarket.Pink.(1978).avi");
        // Bare numbers work too.
        touch(r, "Documentary/01.mkv");
        touch(r, "Documentary/02.mkv");
        touch(r, "Documentary/03.mkv");
        // Movies that happen to start with numbers stay movies.
        touch(r, "1917.2019.mkv");
        touch(r, "Films/12 Angry Men (1957).mkv");
        touch(r, "Films/Heat (1995).mkv");
        touch(r, "Films/Alien (1979).mkv");
        const QList<ScanEntry> list = Scanner::scanRoot({r, "auto", {}});

        const ScanEntry *a = find(list, "001_The.Pink.Phink.(1964).avi");
        QVERIFY(a);
        QCOMPARE(a->kind, ScanEntry::Episode);
        QCOMPARE(a->season, 1);
        QCOMPARE(a->episode, 1);
        QCOMPARE(a->title, QString("The Pink Phink"));
        QCOMPARE(a->showTitle, QString("The Pink Panther Classic Cartoon Collection"));
        const ScanEntry *b = find(list, "124_Supermarket.Pink.(1978).avi");
        QVERIFY(b);
        QCOMPARE(b->episode, 124);
        QCOMPARE(b->showKey, a->showKey);

        const ScanEntry *d = find(list, "Documentary/03.mkv");
        QVERIFY(d);
        QCOMPARE(d->kind, ScanEntry::Episode);
        QCOMPARE(d->episode, 3);

        QCOMPARE(find(list, "1917.2019.mkv")->kind, ScanEntry::Movie);
        QCOMPARE(find(list, "12 Angry Men (1957).mkv")->kind, ScanEntry::Movie);
    }

    void episodeZeroKeepsItsNumber()
    {
        // S01E00 is a real episode; a file without a number gets the next
        // free number, not one a real episode already has.
        QTemporaryDir tmp;
        const QString r = tmp.path();
        touch(r, "Lost/Season 1/Lost.S01E00.mkv");
        touch(r, "Lost/Season 1/Lost.S01E01.mkv");
        touch(r, "Lost/Season 1/Lost.S01E02.mkv");
        touch(r, "Lost/Season 1/Bonus interview.mkv");
        const QList<ScanEntry> list = Scanner::scanRoot({r, "tv", {}});
        QCOMPARE(list.size(), 4);
        QCOMPARE(find(list, "Lost.S01E00.mkv")->episode, 0);
        QCOMPARE(find(list, "Lost.S01E01.mkv")->episode, 1);
        QCOMPARE(find(list, "Bonus interview.mkv")->episode, 3);
    }

    // Parts of one movie are separate movies, never a series.
    void movieParts()
    {
        QTemporaryDir tmp;
        const QString r = tmp.path();
        touch(r, "Seven Samurai (1954)/Seven.Samurai.1954.CD1.avi");
        touch(r, "Seven Samurai (1954)/Seven.Samurai.1954.CD2.avi");
        touch(r, "Andrei Rublev (1966)/Andrei Rublev - 1.mkv");
        touch(r, "Andrei Rublev (1966)/Andrei Rublev - 2.mkv");
        touch(r, "War and Peace (1966)/1.avi");
        touch(r, "War and Peace (1966)/2.avi");
        touch(r, "War and Peace (1966)/3.avi");
        // An anime folder with " - 01" episodes and no year stays a show.
        touch(r, "Anime Show/[Grp] Anime Show - 01 [1080p].mkv");
        touch(r, "Anime Show/[Grp] Anime Show - 02 [1080p].mkv");

        const QList<ScanEntry> list = Scanner::scanRoot({r, "auto", {}});
        for (const char *f : {"CD1.avi", "CD2.avi", "Rublev - 1.mkv", "Rublev - 2.mkv", "/1.avi", "/2.avi", "/3.avi"}) {
            const ScanEntry *e = find(list, QString::fromUtf8(f));
            QVERIFY2(e, f);
            QCOMPARE(e->kind, ScanEntry::Movie);
        }
        QCOMPARE(find(list, "CD2.avi")->title, QString("Seven Samurai"));
        QCOMPARE(find(list, "/3.avi")->title, QString("War and Peace"));
        QCOMPARE(find(list, "Anime Show - 02 [1080p].mkv")->kind, ScanEntry::Episode);
    }

    void discFolder()
    {
        QTemporaryDir tmp;
        touch(tmp.path(), "Some Film (2004)/VIDEO_TS/VTS_01_1.VOB");
        const QList<ScanEntry> list = Scanner::scanRoot({tmp.path(), "auto", {}});
        QCOMPARE(list.size(), 1);
        QVERIFY(list[0].path.endsWith("Some Film (2004)"));
        QCOMPARE(list[0].title, QString("Some Film"));
        QCOMPARE(list[0].year, 2004);
    }

    // A DVD's files copied without their VIDEO_TS folder are one movie too.
    void looseVobs()
    {
        QTemporaryDir tmp;
        for (const char *f : {"VIDEO_TS.IFO", "VTS_01_0.VOB", "VTS_01_1.VOB", "VTS_01_2.VOB"})
            touch(tmp.path(), QStringLiteral("Casino (1995)/") + QLatin1String(f));
        touch(tmp.path(), "Mixed/VTS_01_1.VOB");
        touch(tmp.path(), "Mixed/Holiday.mkv");
        touch(tmp.path(), "VTS_01_1.VOB"); // loose in the library folder itself, which is never one movie
        const QList<ScanEntry> list = Scanner::scanRoot({tmp.path(), "auto", {}});
        QCOMPARE(list.size(), 4);
        const ScanEntry *casino = find(list, "Casino (1995)");
        QVERIFY(casino);
        QCOMPARE(casino->title, QString("Casino"));
        QCOMPARE(casino->year, 1995);
        QVERIFY(find(list, "Holiday.mkv"));
    }

    // Discs that are only numbered are parts of the film their folder names.
    void numberedDiscs()
    {
        QTemporaryDir tmp;
        touch(tmp.path(), "Das Boot (1981)/Disc 1/VIDEO_TS/VTS_01_1.VOB");
        touch(tmp.path(), "Das Boot (1981)/Disc 2/VIDEO_TS/VTS_01_1.VOB");
        touch(tmp.path(), "Casino (1995)/DISC2.iso");
        const QList<ScanEntry> list = Scanner::scanRoot({tmp.path(), "auto", {}});
        QCOMPARE(list.size(), 3);
        for (const auto &[file, title, part] : QList<std::tuple<const char *, QString, int>>{
                 {"Disc 1", "Das Boot", 1}, {"Disc 2", "Das Boot", 2}, {"DISC2.iso", "Casino", 2}}) {
            const ScanEntry *e = find(list, file);
            QVERIFY(e);
            QCOMPARE(e->title, title);
            QCOMPARE(e->part, part);
        }
    }

    // A linked folder is scanned once: one leading back up doesn't repeat the library inside itself, and a folder that
    // is in the library already keeps its real path. A link to somewhere else is followed.
    void linkedFolders()
    {
        QTemporaryDir tmp;
        QTemporaryDir other;
        const QString r = tmp.path();
        touch(r, "Lost/Season 1/Lost.S01E01.mkv");
        touch(r, "Movies/Alien.1979.mkv");
        touch(other.path(), "Heat.1995.mkv");
        QVERIFY(QFile::link(r, r + "/Lost/loop"));
        QVERIFY(QFile::link(r + "/Movies", r + "/A link"));
        QVERIFY(QFile::link(other.path(), r + "/Elsewhere"));
        QStringList folders;
        const QList<ScanEntry> list = Scanner::scanRoot({r, "auto", {}}, &folders);
        QCOMPARE(list.size(), 3);
        QVERIFY(find(list, "/Lost/Season 1/Lost.S01E01.mkv"));
        QVERIFY(find(list, "/Movies/Alien.1979.mkv"));
        QVERIFY(find(list, "/Elsewhere/Heat.1995.mkv"));
        folders.sort();
        QCOMPARE(folders, (QStringList{r, r + "/Elsewhere", r + "/Lost", r + "/Lost/Season 1", r + "/Movies"}));
    }

    // Trailers and bonus clips go with their movie, unless their name is a title of its own.
    void bonusClips()
    {
        QTemporaryDir tmp;
        const QString r = tmp.path();
        for (const char *f : {"Film (2010)/Film.2010.1080p.mkv", "Film (2010)/Film (2010)-trailer.mkv",
                              "Film (2010)/Film-behindthescenes.mkv", "Heat (1995)/heat.mkv", "Heat (1995)/trailer.mkv",
                              "The-Big-Short.mkv", "The-Big-Lebowski.mkv", "trailer.mkv", "Boat/trailer.mkv"})
            touch(r, f);
        const QList<ScanEntry> list = Scanner::scanRoot({r, "auto", {}});
        QStringList got;
        for (const ScanEntry &e : list)
            got << e.path.mid(r.size() + 1);
        got.sort();
        QCOMPARE(got,
                 (QStringList{"Boat/trailer.mkv", "Film (2010)/Film.2010.1080p.mkv", "Heat (1995)/heat.mkv",
                              "The-Big-Lebowski.mkv", "The-Big-Short.mkv", "trailer.mkv"}));
        // A movie removed from the library: its trailer doesn't take its place.
        QVERIFY(Scanner::scanRoot({r + "/Heat (1995)/..", "auto", {r + "/Heat (1995)/heat.mkv"}}).size() == 5);
    }

    void ignoredFolders()
    {
        QTemporaryDir tmp;
        const QString r = tmp.path();
        for (const char *f : {"Heat (1995)/heat.mkv", "Heat (1995)/Proof/proof.mkv", "Heat (1995)/@eaDir/heat.mkv",
                              "#recycle/Alien.1979.mkv", "Private/.nomedia", "Private/Clip.mkv", "Proof/Proof.2005.mkv"})
            touch(r, f);
        QStringList folders;
        const QList<ScanEntry> list = Scanner::scanRoot({r, "auto", {}}, &folders);
        QCOMPARE(list.size(), 2);
        QVERIFY(find(list, "heat.mkv"));
        QVERIFY(find(list, "Proof.2005.mkv"));
        QVERIFY(folders.contains(r + "/Private")); // watched, so that taking .nomedia away is noticed
    }

    // The disc's folder is an episode when it is named like one.
    void episodeDiscs()
    {
        QTemporaryDir tmp;
        touch(tmp.path(), "Lost/Season 1/Lost.S01E03/BDMV/index.bdmv");
        touch(tmp.path(), "Lost/Season 1/Disc 2/Lost.S01E04.mkv");
        for (const char *kind : {"auto", "tv"}) {
            const QList<ScanEntry> list = Scanner::scanRoot({tmp.path(), kind, {}});
            QCOMPARE(list.size(), 2);
            for (const ScanEntry &e : list) {
                QCOMPARE(e.kind, ScanEntry::Episode);
                QCOMPARE(e.showTitle, QString("Lost"));
            }
            QCOMPARE(find(list, "Lost.S01E03")->episode, 3);
        }
        QCOMPARE(Scanner::scanRoot({tmp.path(), "movies", {}}).first().kind, ScanEntry::Movie);
    }

    void letteredAndFolderParts()
    {
        QTemporaryDir tmp;
        const QString r = tmp.path();
        for (const char *f :
             {"Heat (1995)/Heat (1995) part a.mkv", "Heat (1995)/Heat (1995) part b [1080p].mkv",
              "Alien (1979)/Alien (1979)A.mkv", "Alien (1979)/Alien (1979)B.mkv", "Casino (1995)/Casino CD1/video.avi",
              "Casino (1995)/Casino CD2/video.avi", "Brazil/CD1/x-a.avi", "Brazil/CD2/x-b.avi"})
            touch(r, f);
        const QList<ScanEntry> list = Scanner::scanRoot({r, "auto", {}});
        QCOMPARE(list.size(), 8);
        for (const auto &[file, title, part] :
             QList<std::tuple<const char *, const char *, int>>{{"part a.mkv", "Heat", 1},
                                                                {"part b [1080p].mkv", "Heat", 2},
                                                                {")A.mkv", "Alien", 1},
                                                                {")B.mkv", "Alien", 2},
                                                                {"CD1/video.avi", "Casino", 1},
                                                                {"CD2/video.avi", "Casino", 2},
                                                                {"x-a.avi", "Brazil", 1},
                                                                {"x-b.avi", "Brazil", 2}}) {
            const ScanEntry *e = find(list, QString::fromLatin1(file));
            QVERIFY2(e, file);
            QCOMPARE(e->title, QString(title));
            QCOMPARE(e->part, part);
        }
    }

    // "Movies" and "TV Shows" folders decide where the names don't.
    void kindFolders()
    {
        QTemporaryDir tmp;
        const QString r = tmp.path();
        const QList<std::pair<const char *, const char *>> cases{
            {"Movies/Rocky Collection/01 Rocky.mkv", "Rocky"},
            {"Movies/Rocky Collection/02 Rocky II.mkv", "Rocky II"},
            {"Movies/Rocky Collection/03 Rocky III.mkv", "Rocky III"},
            {"Movies/0-9/12 Angry Men.mkv", "12 Angry Men"}, // their own numbers
            {"Movies/0-9/13 Hours.mkv", "13 Hours"},
            {"Movies/0-9/21 Grams.mkv", "21 Grams"},
            {"Movies/Alien/Alien - 1.mkv", "Alien"},
            {"Movies/Alien/Alien - 2.mkv", "Alien - 2"},
            {"Movies/Proof/Proof.2005.mkv", "Proof"},
            {"Movies/Sherlock/Sherlock.S01E01.mkv", "Sherlock 1x1"}, // the name says it
            {"TV Shows/Lost/Pilot.mkv", "Lost 1x2"},
            {"TV Shows/Lost/Finale Part 2.mkv", "Lost 1x1"},
            {"TV Shows/Firefly/Serenity.2005.mkv", "Serenity"},
            {"TV Shows/Fargo.S01E02.mkv", "Fargo 1x2"}, // not the show "TV Shows"
            {"TV Shows/Taxi.S01E03.mkv", "Taxi 1x3"},
            {"TV Shows/Lost/Movies/Lost Film.mkv", "Lost Film"}, // the nearest one
        };
        for (const auto &[file, _] : cases)
            touch(r, file);
        const QList<ScanEntry> list = Scanner::scanRoot({r, "auto", {}});
        QCOMPARE(list.size(), cases.size());
        for (const auto &[file, want] : cases) {
            const ScanEntry *e = find(list, QString::fromLatin1(file));
            QVERIFY2(e, file);
            const QString got = e->kind == ScanEntry::Movie
                ? e->title
                : QStringLiteral("%1 %2x%3").arg(e->showTitle).arg(e->season).arg(e->episode);
            QCOMPARE(got, QString(want));
        }
        // The type the user set comes first.
        QCOMPARE(find(Scanner::scanRoot({r, "movies", {}}), "Pilot.mkv")->kind, ScanEntry::Movie);
        QCOMPARE(find(Scanner::scanRoot({r, "tv", {}}), "Alien - 2.mkv")->kind, ScanEntry::Episode);
    }

    // The number in a season folder's file names is the episode's, however many files are missing.
    void bareNumbers()
    {
        QTemporaryDir tmp;
        const QString r = tmp.path();
        for (const char *f :
             {"Lost/Season 1/03.mkv", "Lost/Season 2/05 - Orientation.mkv", "Lost/Season 3/301.mkv", "Lost/Season 3/304.mkv",
              "24/Season 1/24 - Pilot.mkv", "24/Season 1/24 - Two.mkv", "24/Season 2/24 Hours.mkv"})
            touch(r, f);
        const QList<ScanEntry> list = Scanner::scanRoot({r, "auto", {}});
        for (const auto &[file, n] : QList<std::pair<const char *, int>>{{"1/03.mkv", 3},
                                                                         {"Orientation.mkv", 5},
                                                                         {"301.mkv", 1},
                                                                         {"304.mkv", 4},
                                                                         {"Pilot.mkv", 1},
                                                                         {"Two.mkv", 2},
                                                                         {"24 Hours.mkv", 1}}) {
            const ScanEntry *e = find(list, QString::fromLatin1(file));
            QVERIFY2(e && e->episode == n, file);
        }
    }
};

QTEST_GUILESS_MAIN(TstScanner)
#include "tst_scanner.moc"
