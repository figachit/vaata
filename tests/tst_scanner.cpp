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
};

QTEST_GUILESS_MAIN(TstScanner)
#include "tst_scanner.moc"
