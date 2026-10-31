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

        const QList<ScanEntry> list = Scanner::scanRoot({r, "auto"});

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
        const QList<ScanEntry> list = Scanner::scanRoot({tmp.path(), "movies"});
        QCOMPARE(list.size(), 1);
        QCOMPARE(list[0].kind, ScanEntry::Movie);
    }

    void tvRootNumbersUnmarkedFiles()
    {
        QTemporaryDir tmp;
        touch(tmp.path(), "Documentary/Part A.mkv");
        touch(tmp.path(), "Documentary/Part B.mkv");
        const QList<ScanEntry> list = Scanner::scanRoot({tmp.path(), "tv"});
        QCOMPARE(list.size(), 2);
        QCOMPARE(list[0].kind, ScanEntry::Episode);
        QCOMPARE(list[0].episode, 1);
        QCOMPARE(list[1].episode, 2);
        QCOMPARE(list[0].showTitle, QString("Documentary"));
    }

    void discFolder()
    {
        QTemporaryDir tmp;
        touch(tmp.path(), "Some Film (2004)/VIDEO_TS/VTS_01_1.VOB");
        const QList<ScanEntry> list = Scanner::scanRoot({tmp.path(), "auto"});
        QCOMPARE(list.size(), 1);
        QVERIFY(list[0].path.endsWith("Some Film (2004)"));
        QCOMPARE(list[0].title, QString("Some Film"));
        QCOMPARE(list[0].year, 2004);
    }
};

QTEST_GUILESS_MAIN(TstScanner)
#include "tst_scanner.moc"
