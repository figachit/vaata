#include <QDir>
#include <QFile>
#include <QLocale>
#include <QSignalSpy>
#include <QSqlDatabase>
#include <QSqlError>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>
#include <memory>

#include "FakeTmdb.h"
#include "core/AppSettings.h"
#include "core/Library.h"

// Several files of one movie (4K and 1080p): one title, whose files keep a place each and share everything else.
namespace {

void write(const QString &path, const QByteArray &content)
{
    QVERIFY(QDir().mkpath(QFileInfo(path).absolutePath()));
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.write(content);
}

// A file FFmpeg can read: silence of so many seconds, 8 samples each (it looks at the content, not the name).
QByteArray sound(int seconds)
{
    const quint32 rate = 8, bytes = rate * quint32(seconds);
    auto le = [](quint32 v, int size) {
        QByteArray b;
        for (int i = 0; i < size; ++i)
            b.append(char(v >> (8 * i)));
        return b;
    };
    return "RIFF" + le(36 + bytes, 4) + "WAVEfmt " + le(16, 4) + le(1, 2) + le(1, 2) + le(rate, 4) + le(rate, 4) + le(1, 2)
        + le(8, 2) + "data" + le(bytes, 4) + QByteArray(bytes, char(0x80));
}

// A library over a folder of its own. Files are matched by SQL, as TMDB would.
class Case {
public:
    AppSettings settings;
    QTemporaryDir data, media;
    std::unique_ptr<Library> lib;

    Case()
    {
        settings.setRoots({});
        settings.setExcludedPaths({});
        settings.setGroupVersions(true);
        settings.setJoinParts(true);
        settings.addRoot(media.path(), "auto");
        lib = std::make_unique<Library>(&settings, data.path() + "/data", data.path() + "/cache");
    }
    ~Case()
    {
        settings.setRoots({});
        settings.setExcludedPaths({});
    }
    QString path(const QString &rel) const { return QDir(media.path()).filePath(rel); }
    // `kb`: files differ in size and content, or a removed one would be taken for a moved one.
    void add(const QString &rel, int kb = 300) { write(path(rel), QByteArray(kb * 1024, char(kb % 251))); }
    void scan()
    {
        QSignalSpy spy(lib.get(), &Library::scanningChanged);
        lib->rescan();
        QVERIFY(spy.wait(10000));
        if (lib->scanning())
            QVERIFY(spy.wait(10000));
    }
    QVariant sql(const QString &query)
    {
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        if (!q.exec(query))
            qWarning() << q.lastError() << query;
        const QVariant out = q.next() ? q.value(0) : QVariant();
        q.finish();
        // A change of the library's own, to a show without episodes, so it reads again.
        q.exec("INSERT OR IGNORE INTO shows(id, key) VALUES(9999, 'none')");
        lib->setCategory("show", 9999, "");
        return out;
    }
    int id(const QString &rel) { return sql("SELECT id FROM items WHERE path='" + path(rel) + "'").toInt(); }
    QVariant of(int item, const QString &column)
    {
        return sql(QStringLiteral("SELECT %1 FROM items WHERE id=%2").arg(column).arg(item));
    }
    int match(const QString &rel, int tmdb, const QString &title = QStringLiteral("Heat"))
    {
        const int item = id(rel);
        sql(QStringLiteral("UPDATE items SET tmdb_id=%1, title='%2', meta_state=1 WHERE id=%3").arg(tmdb).arg(title).arg(item));
        return item;
    }
    // Two files of Heat in two folders.
    QPair<int, int> twoCopies()
    {
        add("Heat (1995)/Heat.1995.1080p.mkv", 300);
        add("Heat 4K (1995)/Heat.1995.2160p.mkv", 400);
        scan();
        const int a = match("Heat (1995)/Heat.1995.1080p.mkv", 949), b = match("Heat 4K (1995)/Heat.1995.2160p.mkv", 949);
        return {qMin(a, b), qMax(a, b)};
    }
    // Deletes what the confirmation names, as the app does.
    bool erase(const QString &type, int item)
    {
        return lib->removeTitle(type, item, true, lib->removalInfo(type, item).value("paths").toStringList());
    }
    QString pathOf(int item) { return of(item, "path").toString(); }
    QVariantList movies() { return lib->browse("all", "title"); }
    QVariantMap card() { return movies().value(0).toMap(); }
    QVariantMap page(int item) { return lib->details("movie", item); }
};

QList<int> ids(const QVariantList &cards)
{
    QList<int> out;
    for (const QVariant &c : cards)
        out << c.toMap().value("id").toInt();
    return out;
}
} // namespace

class TstVersions : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }

    void twoCopiesAreOneCard()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        QVERIFY(a > 0 && b > a);
        const QList<int> one{a};
        QCOMPARE(ids(c.movies()), one);
        QCOMPARE(ids(c.lib->search("heat")), one);
        QCOMPARE(ids(c.lib->browseGrid("movies", {})), one);
        QCOMPARE(ids(c.lib->featured(20)), one);
        QCOMPARE(c.lib->gridCounts({{"movies", QVariantMap()}}).value("movies").toInt(), 1);
        QCOMPARE(c.page(b).value("id").toInt(), a);
        QCOMPARE(c.lib->playInfo(b).value("movieId").toInt(), a);
    }

    void noMatchStaysApart()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.sql("UPDATE items SET tmdb_id=0");
        QCOMPARE(c.movies().size(), 2);
        c.sql(QStringLiteral("UPDATE items SET tmdb_id=id"));
        QCOMPARE(c.movies().size(), 2);
        QCOMPARE(c.page(b).value("id").toInt(), b);
        Q_UNUSED(a)
    }

    void switchedOff()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.settings.setGroupVersions(false);
        QCOMPARE(c.movies().size(), 2);
        c.lib->setWatched("movie", b, true);
        QVERIFY(!c.of(a, "watched").toBool());
        c.settings.setGroupVersions(true);
        QCOMPARE(c.movies().size(), 1);
        QVERIFY(c.card().value("watched").toBool()); // any copy's
    }

    void splitCopyIsOne()
    {
        Case c;
        c.add("Heat (1995)/Heat.1995.CD1.avi", 300);
        c.add("Heat (1995)/Heat.1995.CD2.avi", 310);
        c.add("Heat 4K (1995)/Heat.1995.2160p.mkv", 400);
        c.scan();
        for (const char *f :
             {"Heat (1995)/Heat.1995.CD1.avi", "Heat (1995)/Heat.1995.CD2.avi", "Heat 4K (1995)/Heat.1995.2160p.mkv"})
            c.match(f, 949);
        QCOMPARE(c.movies().size(), 1);
        // One part watched is not the movie.
        c.sql(QStringLiteral("UPDATE items SET watched=1 WHERE id=%1").arg(c.id("Heat (1995)/Heat.1995.CD1.avi")));
        QVERIFY(!c.card().value("watched").toBool());
        c.lib->setWatched("movie", c.card().value("id").toInt(), true);
        QCOMPARE(c.sql("SELECT SUM(watched) FROM items").toInt(), 3);
    }

    // The page stays when the file it was opened with goes away with its drive.
    void awayCopy()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        QVERIFY(QFile::remove(c.pathOf(a)));
        c.scan();
        QCOMPARE(ids(c.movies()), QList<int>{b});
        QCOMPARE(c.page(a).value("id").toInt(), b);
        QCOMPARE(c.page(a).value("playId").toInt(), b);
    }

    void stateFromAnyCopy()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.sql(QStringLiteral("UPDATE items SET watched=1, favorite=1 WHERE id=%1").arg(b));
        for (const bool away : {false, true}) {
            if (away) {
                QVERIFY(QFile::remove(c.pathOf(b)));
                c.scan();
                QCOMPARE(ids(c.movies()), QList<int>{a});
            }
            QVERIFY(c.card().value("watched").toBool());
            QVERIFY(c.card().value("favorite").toBool());
            QVERIFY(c.page(a).value("watched").toBool());
        }
    }

    void eachCopyKeepsItsPlace()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        QVERIFY(!c.page(a).value("resume").toBool());
        c.lib->saveProgress(a, 600, 6000);
        c.sql(QStringLiteral("UPDATE items SET last_played=last_played-60 WHERE id=%1").arg(a));
        c.lib->saveProgress(b, 1200, 6000);
        QCOMPARE(c.of(a, "position").toDouble(), 600.0);
        QVariantMap d = c.page(a);
        QCOMPARE(d.value("playId").toInt(), b);
        QCOMPARE(d.value("position").toDouble(), 1200.0);
        QVERIFY(d.value("resume").toBool());
        QCOMPARE(c.card().value("progress").toDouble(), 0.2);
        QCOMPARE(ids(c.lib->featured(20)), QList<int>{a});
        // Its drive goes: the other one, at its own place.
        QVERIFY(QFile::remove(c.pathOf(b)));
        c.scan();
        d = c.page(a);
        QCOMPARE(d.value("playId").toInt(), a);
        QCOMPARE(d.value("position").toDouble(), 600.0);
    }

    // The movie is watched, the other file's place stays, and the movie is done with: nothing to continue.
    void finishingOne()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.lib->saveProgress(a, 600, 6000);
        c.sql(QStringLiteral("UPDATE items SET last_played=last_played-60 WHERE id=%1").arg(a));
        QVERIFY(c.lib->saveProgress(b, 5990, 6000));
        QVERIFY(c.card().value("watched").toBool());
        QCOMPARE(c.card().value("progress").toDouble(), 0.0);
        QCOMPARE(c.of(a, "position").toDouble(), 600.0);
        QVERIFY(c.of(a, "watched").toBool());
        QVERIFY(!c.page(a).value("resume").toBool());
        QVERIFY(c.lib->featured(20).isEmpty());
        // Watched again to the end: not newly watched.
        QVERIFY(!c.lib->saveProgress(b, 5990, 6000));
        // Back to the other: it continues, and the movie stays watched.
        c.sql(QStringLiteral("UPDATE items SET last_played=last_played-30 WHERE id=%1").arg(b));
        c.lib->saveProgress(a, 700, 6000);
        QVERIFY(c.page(a).value("resume").toBool());
        QCOMPARE(c.page(a).value("playId").toInt(), a);
        QCOMPARE(c.lib->featured(20).size(), 1);
        QVERIFY(c.card().value("watched").toBool());
    }

    void marksReachEveryCopy()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.lib->saveProgress(a, 600, 6000);
        QVERIFY(QFile::remove(c.pathOf(a)));
        c.scan();
        c.lib->setWatched("movie", b, true);
        c.lib->toggleFavorite("movie", b);
        c.lib->setCategory("movie", b, "other");
        c.lib->removeFromFeatured("movie", b);
        for (const char *column : {"watched", "favorite", "featured_off>0", "category='other'"})
            QVERIFY2(c.of(a, column).toBool(), column);
        QCOMPARE(c.of(a, "position").toDouble(), 0.0);
        c.lib->setWatched("movie", b, false);
        c.lib->toggleFavorite("movie", b);
        QVERIFY(!c.of(a, "watched").toBool() && !c.of(a, "favorite").toBool());
        QVERIFY(!c.card().value("watched").toBool() && !c.card().value("favorite").toBool());
    }

    void statsCountOnce()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.lib->saveProgress(a, 5990, 6000);
        QCOMPARE(c.lib->stats().value("moviesPlayed").toInt(), 1);
        c.lib->saveProgress(b, 5990, 6000);
        QCOMPARE(c.lib->stats().value("moviesPlayed").toInt(), 1);
        c.lib->setWatched("movie", a, false);
        c.lib->setWatched("movie", a, true);
        QCOMPARE(c.lib->stats().value("moviesPlayed").toInt(), 0);
        QCOMPARE(c.lib->stats().value("moviesMarked").toInt(), 1);
    }

    void qualityIsReadOnce()
    {
        Case c;
        c.add("Heat (1995)/Heat.1995.1080p.mkv", 300); // damaged
        write(c.path("Heat 4K (1995)/Heat.1995.2160p.mkv"), sound(120));
        write(c.path("Alien (1979)/Alien.1979.mkv"), sound(60));
        c.scan();
        const int bad = c.match("Heat (1995)/Heat.1995.1080p.mkv", 949);
        const int good = c.match("Heat 4K (1995)/Heat.1995.2160p.mkv", 949);
        const int single = c.match("Alien (1979)/Alien.1979.mkv", 348, "Alien");
        c.lib->setPlaying(true);
        c.page(good);
        QTest::qWait(200);
        QCOMPARE(c.of(good, "quality_checked").toInt(), 0);
        c.lib->setPlaying(false);
        QTRY_COMPARE_WITH_TIMEOUT(c.of(good, "quality_checked").toInt(), 1, 5000);
        QTRY_COMPARE_WITH_TIMEOUT(c.of(bad, "quality_checked").toInt(), 2, 5000);
        QCOMPARE(c.of(good, "duration").toInt(), 120);
        QCOMPARE(c.of(single, "quality_checked").toInt(), 0); // nothing to tell it apart from

        // Not again after a scan, but for a file that changed.
        c.sql("UPDATE items SET duration=7");
        c.scan();
        QTest::qWait(300);
        QCOMPARE(c.of(good, "duration").toInt(), 7);
        write(c.path("Heat 4K (1995)/Heat.1995.2160p.mkv"), sound(240));
        c.scan();
        QTRY_COMPARE_WITH_TIMEOUT(c.of(good, "duration").toInt(), 240, 5000);
    }

    // The disk is full: the quality can't be saved, and isn't read over and over.
    void unsavedQualityDoesNotLoop()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.sql("CREATE TRIGGER full BEFORE UPDATE OF quality_checked ON items BEGIN SELECT RAISE(ABORT, 'full'); END");
        static int failed = 0;
        const auto before = qInstallMessageHandler(
            [](QtMsgType, const QMessageLogContext &, const QString &m) { failed += m.contains("full") ? 1 : 0; });
        c.page(a);
        QTest::qWait(1500);
        qInstallMessageHandler(before);
        QVERIFY2(failed >= 1 && failed <= 4, qPrintable(QString::number(failed))); // once a file
        c.sql("DROP TRIGGER full");
        Q_UNUSED(b)
    }

    void versionTiles()
    {
        Case c;
        c.add("Heat (1995)/Heat.1995.Extended.CD1.avi", 300);
        c.add("Heat (1995)/Heat.1995.Extended.CD2.avi", 310);
        c.add("Heat 4K (1995)/Heat.1995.2160p.mkv", 400);
        c.add("Heat old (1995)/some file.mkv", 200);
        c.scan();
        const int cd1 = c.match("Heat (1995)/Heat.1995.Extended.CD1.avi", 949);
        const int cd2 = c.match("Heat (1995)/Heat.1995.Extended.CD2.avi", 949);
        const int uhd = c.match("Heat 4K (1995)/Heat.1995.2160p.mkv", 949);
        const int odd = c.match("Heat old (1995)/some file.mkv", 949);
        const auto set = QStringLiteral(
            "UPDATE items SET quality_checked=1, video_width=%1, video_height=%2, hdr=%3, duration=%4 WHERE id=%5");
        c.sql(set.arg(1920).arg(800).arg(0).arg(5400).arg(cd1));
        c.sql(set.arg(1920).arg(800).arg(0).arg(5700).arg(cd2));
        c.sql(set.arg(3840).arg(2160).arg(1).arg(10260).arg(uhd));
        c.sql(QStringLiteral("UPDATE items SET quality_checked=2 WHERE id=%1").arg(odd));
        c.lib->saveProgress(uhd, 1026, 10260);

        const QVariantMap d = c.page(odd);
        QVERIFY(!d.contains("parts"));
        QVERIFY(!d.contains("playLabel"));
        const QVariantList tiles = d.value("versions").toList();
        QCOMPARE(ids(tiles), (QList<int>{uhd, cd1, odd}));
        const QVariantMap best = tiles.at(0).toMap(), split = tiles.at(1).toMap(), unread = tiles.at(2).toMap();
        QCOMPARE(best.value("type").toString(), QStringLiteral("version"));
        QCOMPARE(best.value("code").toString(), QStringLiteral("4K HDR"));
        QCOMPARE(best.value("runtime").toString(), QStringLiteral("2h 51m"));
        QCOMPARE(best.value("bytes").toInt(), 400 * 1024);
        QCOMPARE(best.value("progress").toDouble(), 0.1);
        QCOMPARE(split.value("code").toString(), QStringLiteral("1080p · Extended"));
        QCOMPARE(split.value("runtime").toString(), QStringLiteral("3h 5m"));
        QCOMPARE(split.value("bytes").toInt(), 610 * 1024);
        QCOMPARE(split.value("progress").toDouble(), 0.0);
        QCOMPARE(unread.value("code").toString(), QStringLiteral("some file")); // nothing else is known of it
        QCOMPARE(unread.value("runtime").toString(), QString());
        for (const QVariant &t : tiles)
            QVERIFY(!t.toMap().value("watched").toBool());

        // One left: no tiles, the page of any film.
        c.lib->setHidden("version", uhd, true);
        c.lib->setHidden("version", odd, true);
        QVERIFY(!c.page(uhd).contains("versions"));
        QCOMPARE(c.page(uhd).value("id").toInt(), cd1);
        QCOMPARE(ids(c.movies()), QList<int>{cd1});
        // The hidden ones say which version they are, and come back one by one.
        const QVariantList hidden = c.lib->hiddenTitles();
        QCOMPARE(hidden.size(), 2);
        for (const QVariant &h : hidden)
            if (h.toMap().value("id").toInt() == uhd) {
                QVERIFY(h.toMap().value("version").toBool());
                QCOMPARE(h.toMap().value("subtitle").toString(),
                         "4K HDR · " + QLocale().formattedDataSize(400 * 1024, 1, QLocale::DataSizeTraditionalFormat));
            }
        c.lib->setHidden("version", uhd, false);
        QCOMPARE(c.page(cd1).value("versions").toList().size(), 2);
        // The whole movie, with the one that was hidden already: one cover.
        c.lib->setHidden("movie", cd1, true);
        QVERIFY(c.movies().isEmpty());
        QCOMPARE(c.lib->hiddenTitles().size(), 1);
        QVERIFY(!c.lib->hiddenTitles().first().toMap().contains("version"));
        c.lib->setHidden("movie", cd1, false);
        QCOMPARE(c.page(cd1).value("versions").toList().size(), 3);
    }

    void discIsCalledADisc()
    {
        Case c;
        c.add("Heat (1995)/Heat.1995.iso", 300);
        c.add("Heat 4K (1995)/Heat.1995.2160p.mkv", 400);
        c.scan();
        const int disc = c.match("Heat (1995)/Heat.1995.iso", 949);
        c.match("Heat 4K (1995)/Heat.1995.2160p.mkv", 949);
        c.sql("UPDATE items SET quality_checked=2");
        const QVariantList tiles = c.page(disc).value("versions").toList();
        QCOMPARE(tiles.size(), 2);
        for (const QVariant &t : tiles)
            if (t.toMap().value("id").toInt() == disc)
                QCOMPARE(t.toMap().value("code").toString(), QStringLiteral("Disc"));
    }

    // Deleting one of two files in one folder leaves the other with everything of its own, also when one name starts with the
    // other's.
    void deleteOneOfTwoInOneFolder_data()
    {
        QTest::addColumn<QString>("goes");
        QTest::addColumn<QString>("stays");
        QTest::newRow("apart") << "Heat.1995.1080p" << "Heat.1995.2160p";
        QTest::newRow("short name") << "Heat (1995)" << "Heat (1995)-4K";
        QTest::newRow("short name, dots") << "Heat.1995" << "Heat.1995.2160p";
        QTest::newRow("long name") << "Heat.1995.2160p" << "Heat.1995";
    }
    void deleteOneOfTwoInOneFolder()
    {
        QFETCH(QString, goes);
        QFETCH(QString, stays);
        Case c;
        const QString dir = "Heat (1995)/";
        c.add(dir + goes + ".mkv", 300);
        c.add(dir + stays + ".mkv", 400);
        for (const QString &name : {goes, stays}) {
            c.add(dir + name + ".srt", 1);
            c.add(dir + name + ".en.srt", 1);
            c.add(dir + name + "-trailer.mkv", 2);
        }
        c.scan();
        const int a = c.match(dir + goes + ".mkv", 949), b = c.match(dir + stays + ".mkv", 949);
        const QVariantMap info = c.lib->removalInfo("version", a);
        QCOMPARE(info.value("paths").toStringList(), QStringList{c.path(dir + goes + ".mkv")});
        QCOMPARE(info.value("files").toInt(), 4);
        QCOMPARE(info.value("versions").toInt(), 1);
        QVERIFY(c.erase("version", a));
        QStringList left = QDir(c.path(dir)).entryList(QDir::Files);
        left.sort();
        QStringList want{stays + "-trailer.mkv", stays + ".en.srt", stays + ".mkv", stays + ".srt"};
        want.sort();
        QCOMPARE(left, want);
        QCOMPARE(ids(c.movies()), QList<int>{b});
        c.scan();
        QCOMPARE(ids(c.movies()), QList<int>{b});
    }

    void deleteOneOfTwoFolders()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.add("Heat 4K (1995)/poster.jpg", 1);
        QCOMPARE(c.lib->removalInfo("version", b).value("paths").toStringList(), QStringList{c.path("Heat 4K (1995)")});
        QVERIFY(c.erase("version", b));
        QVERIFY(!QFileInfo::exists(c.path("Heat 4K (1995)")));
        QVERIFY(QFileInfo::exists(c.pathOf(a)));
        QCOMPARE(c.page(a).value("id").toInt(), a);
    }

    void deleteAll()
    {
        Case c;
        c.add("Heat (1995)/Heat.1995.1080p.mkv", 300);
        c.add("Heat (1995)/4K/Heat.1995.2160p.mkv", 400); // a folder in the other's
        c.add("Mixed/Heat.1995.720p.mkv", 200);
        c.add("Mixed/Alien.1979.mkv", 210);
        c.scan();
        for (const char *f :
             {"Heat (1995)/Heat.1995.1080p.mkv", "Heat (1995)/4K/Heat.1995.2160p.mkv", "Mixed/Heat.1995.720p.mkv"})
            c.match(f, 949);
        const int alien = c.match("Mixed/Alien.1979.mkv", 348, "Alien");
        const int heat = c.id("Heat (1995)/Heat.1995.1080p.mkv");
        const QVariantMap info = c.lib->removalInfo("movie", heat);
        QStringList paths = info.value("paths").toStringList();
        paths.sort();
        QCOMPARE(paths, (QStringList{c.path("Heat (1995)"), c.path("Mixed/Heat.1995.720p.mkv")}));
        QCOMPARE(info.value("versions").toInt(), 3);
        QCOMPARE(info.value("files").toInt(), 3);
        QCOMPARE(info.value("bytes").toInt(), 900 * 1024);
        QVERIFY(c.erase("movie", heat));
        QVERIFY(!QFileInfo::exists(c.path("Heat (1995)")));
        QCOMPARE(QDir(c.path("Mixed")).entryList(QDir::Files), QStringList{"Alien.1979.mkv"});
        QCOMPARE(ids(c.movies()), QList<int>{alien});
    }

    void deleteSplitCopy()
    {
        Case c;
        c.add("Heat (1995)/CD1/Heat.1995.CD1.avi", 300);
        c.add("Heat (1995)/CD2/Heat.1995.CD2.avi", 310);
        c.add("Heat 4K (1995)/Heat.1995.2160p.mkv", 400);
        c.scan();
        const int cd1 = c.match("Heat (1995)/CD1/Heat.1995.CD1.avi", 949);
        c.match("Heat (1995)/CD2/Heat.1995.CD2.avi", 949);
        const int uhd = c.match("Heat 4K (1995)/Heat.1995.2160p.mkv", 949);
        QCOMPARE(c.lib->removalInfo("version", cd1).value("files").toInt(), 2);
        QVERIFY(c.erase("version", cd1));
        QVERIFY(!QFileInfo::exists(c.path("Heat (1995)")));
        QVERIFY(QFileInfo::exists(c.pathOf(uhd)));
        QCOMPARE(ids(c.movies()), QList<int>{uhd});
    }

    // The only video in a folder does not make the folder the movie's: what else is in there stays.
    void deleteKeepsOtherFiles_data()
    {
        QTest::addColumn<QString>("other");
        QTest::newRow("a document") << "taxes.pdf";
        QTest::newRow("a photo") << "IMG_0042.jpg";
        QTest::newRow("a hidden file") << ".notes";
        QTest::newRow("in a folder") << "Work/plan.odt";
    }
    void deleteKeepsOtherFiles()
    {
        QFETCH(QString, other);
        Case c;
        c.add("Documents/Heat.1995.mkv", 300);
        c.add("Documents/Heat.1995.en.srt", 1);
        c.add("Documents/" + other, 2);
        c.scan();
        const int heat = c.match("Documents/Heat.1995.mkv", 949);
        const QVariantMap info = c.lib->removalInfo("movie", heat);
        QCOMPARE(info.value("paths").toStringList(), QStringList{c.path("Documents/Heat.1995.mkv")});
        QCOMPARE(info.value("files").toInt(), 2);
        QVERIFY(c.erase("movie", heat));
        QVERIFY(QFileInfo::exists(c.path("Documents/" + other)));
        QVERIFY(!QFileInfo::exists(c.path("Documents/Heat.1995.mkv")));
        QVERIFY(!QFileInfo::exists(c.path("Documents/Heat.1995.en.srt")));
        QVERIFY(c.movies().isEmpty());
    }

    // What media managers and systems put beside a movie does not keep its folder.
    void deleteTakesWhatBelongsToTheMovie()
    {
        Case c;
        c.add("Heat (1995)/Heat.1995.mkv", 300);
        for (const char *f : {"poster.jpg", "fanart1.jpg", "movie.nfo", "Heat.1995-thumb.jpg", "Heat (1995)-trailer.mkv",
                              "Subs/2_English.srt", "extrafanart/a1b2.jpg", ".DS_Store", "._Heat.1995.mkv"})
            c.add(QStringLiteral("Heat (1995)/") + f, 1);
        c.scan();
        const int heat = c.match("Heat (1995)/Heat.1995.mkv", 949);
        QCOMPARE(c.lib->removalInfo("movie", heat).value("paths").toStringList(), QStringList{c.path("Heat (1995)")});
        QVERIFY(c.erase("movie", heat));
        QVERIFY(!QFileInfo::exists(c.path("Heat (1995)")));
    }

    // A disc is a folder in a folder, or loose files in one: the rest of that folder is not the disc's.
    void deleteDiscKeepsOtherFiles_data()
    {
        QTest::addColumn<QStringList>("disc");
        QTest::addColumn<QStringList>("paths");
        QTest::newRow("DVD") << QStringList{"VIDEO_TS/VIDEO_TS.IFO", "VIDEO_TS/VTS_01_1.VOB", "AUDIO_TS/a"}
                             << QStringList{"AUDIO_TS", "VIDEO_TS"};
        QTest::newRow("Blu-ray") << QStringList{"BDMV/index.bdmv", "BDMV/STREAM/00001.m2ts", "CERTIFICATE/id.bdmv"}
                                 << QStringList{"BDMV", "CERTIFICATE"};
        QTest::newRow("loose DVD") << QStringList{"VIDEO_TS.IFO", "VIDEO_TS.BUP", "VTS_01_0.IFO", "VTS_01_0.VOB", "VTS_01_1.VOB"}
                                   << QStringList{"VIDEO_TS.BUP", "VTS_01_0.VOB", "VTS_01_1.VOB"};
    }
    void deleteDiscKeepsOtherFiles()
    {
        QFETCH(QStringList, disc);
        QFETCH(QStringList, paths);
        for (const bool shared : {true, false}) {
            Case c;
            for (int i = 0; i < disc.size(); ++i)
                c.add("Heat (1995)/" + disc.at(i), 10 + i);
            c.add("Heat (1995)/poster.jpg", 1);
            if (shared)
                c.add("Heat (1995)/letter.odt", 2);
            c.scan();
            const int heat = c.match("Heat (1995)", 949);
            QVERIFY(heat > 0);
            const QVariantMap info = c.lib->removalInfo("movie", heat);
            QStringList want;
            for (const QString &p : std::as_const(paths))
                want << c.path("Heat (1995)/" + p);
            QCOMPARE(info.value("paths").toStringList(), shared ? want : QStringList{c.path("Heat (1995)")});
            QCOMPARE(info.value("files").toInt(), int(disc.size()) + (shared ? 0 : 1));
            QVERIFY(c.erase("movie", heat));
            QCOMPARE(QFileInfo::exists(c.path("Heat (1995)")), shared);
            if (shared)
                QCOMPARE(QDir(c.path("Heat (1995)")).entryList(QDir::AllEntries | QDir::NoDotAndDotDot),
                         (QStringList{"letter.odt", "poster.jpg"}));
            QVERIFY(c.movies().isEmpty());
        }
    }

    void deleteShowKeepsOtherFiles()
    {
        for (const bool shared : {true, false}) {
            Case c;
            c.add("Lost/Season 1/Lost.S01E01.mkv", 300);
            c.add("Lost/Season 1/Lost.S01E02.mkv", 310);
            c.add("Lost/tvshow.nfo", 1);
            c.add("Lost/season01-poster.jpg", 2);
            if (shared)
                c.add("Lost/contract.pdf", 3);
            c.scan();
            const int show = c.sql("SELECT id FROM shows WHERE key<>'none'").toInt();
            const QStringList paths = c.lib->removalInfo("show", show).value("paths").toStringList();
            QCOMPARE(paths,
                     shared ? (QStringList{c.path("Lost/Season 1/Lost.S01E01.mkv"), c.path("Lost/Season 1/Lost.S01E02.mkv")})
                            : QStringList{c.path("Lost")});
            QVERIFY(c.erase("show", show));
            QCOMPARE(QFileInfo::exists(c.path("Lost/contract.pdf")), shared);
            QVERIFY(!QFileInfo::exists(c.path("Lost/Season 1/Lost.S01E01.mkv")));
        }
    }

    // Removing keeps every file, so there the folder may stand for the title: a new episode must not bring the show back.
    void removeStillTakesTheFolder()
    {
        Case c;
        c.add("Lost/Season 1/Lost.S01E01.mkv", 300);
        c.add("Lost/contract.pdf", 3);
        c.scan();
        QVERIFY(c.lib->removeTitle("show", c.sql("SELECT id FROM shows WHERE key<>'none'").toInt(), false));
        QCOMPARE(c.settings.excludedPaths(), QStringList{c.path("Lost")});
        QVERIFY(QFileInfo::exists(c.path("Lost/Season 1/Lost.S01E01.mkv")));
    }

    // A copy on a drive that isn't connected can't be deleted, and isn't forgotten.
    void deleteWithOneAway()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.lib->setWatched("movie", b, true);
        const QString gone = "/run/media/nobody/Gone/Movies/Heat.1995.mkv";
        QVERIFY(QFile::remove(c.pathOf(a)));
        c.sql(QStringLiteral("UPDATE items SET missing=1, path='%1' WHERE id=%2").arg(gone).arg(a));
        const QVariantMap info = c.lib->removalInfo("movie", b);
        QCOMPARE(info.value("away").toInt(), 1);
        QCOMPARE(info.value("versions").toInt(), 1);
        QCOMPARE(info.value("paths").toStringList(), QStringList{c.path("Heat 4K (1995)")});
        QVERIFY(c.erase("movie", b));
        QVERIFY(c.movies().isEmpty());
        QCOMPARE(c.pathOf(a), gone);
        QVERIFY(c.of(a, "watched").toBool());
    }

    void removeKeepsFiles()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        const QString fileA = c.pathOf(a), fileB = c.pathOf(b), gone = "/run/media/nobody/Gone/Movies/Heat.1995.mkv";
        c.sql(QStringLiteral("INSERT INTO items(path, kind, tmdb_id, missing) VALUES('%1', 'movie', 949, 1)").arg(gone));
        // One of them.
        QVERIFY(c.lib->removeTitle("version", a, false));
        c.scan();
        QCOMPARE(ids(c.movies()), QList<int>{b});
        // The rest: the one that is away by its file, as nobody can see what else its folder holds.
        QVERIFY(c.lib->removeTitle("movie", b, false));
        c.scan();
        QVERIFY(c.movies().isEmpty());
        QVERIFY(QFileInfo::exists(fileA) && QFileInfo::exists(fileB));
        QVERIFY(c.settings.excludedPaths().contains(gone));
        QCOMPARE(c.sql("SELECT COUNT(*) FROM items WHERE kind='movie'").toInt(), 0);
    }

    void deleteFails()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.lib->setWatched("movie", a, true);
        const QString dir = QFileInfo(c.pathOf(b)).absolutePath();
        QFile::setPermissions(dir, QFile::ReadOwner | QFile::ExeOwner);
        if (QFile(dir + "/probe").open(QIODevice::WriteOnly))
            QSKIP("running as root: permissions are not enforced");
        const bool removed = c.erase("movie", a);
        QFile::setPermissions(dir, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        QVERIFY(!removed);
        QVERIFY(QFileInfo::exists(c.pathOf(b)));
        QCOMPARE(ids(c.movies()), QList<int>{b});
        QVERIFY(c.card().value("watched").toBool());
        QCOMPARE(c.sql("SELECT COUNT(*) FROM items WHERE kind='movie'").toInt(), 1); // the deleted one is gone for good
    }

    // A copy that turns up while the question is open is not deleted along.
    void deletesOnlyWhatWasConfirmed()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        const QStringList said = c.lib->removalInfo("movie", a).value("paths").toStringList();
        c.add("Heat (1995)/Holiday.mkv", 220);
        QVERIFY(!c.lib->removeTitle("movie", a, true, said));
        QVERIFY(QFileInfo::exists(c.pathOf(a)) && QFileInfo::exists(c.pathOf(b)));
        QVERIFY(QFileInfo::exists(c.path("Heat (1995)/Holiday.mkv")));
        QCOMPARE(c.movies().size(), 1);
    }

    // Nothing was named, as every drive was away: once they are back, that is no yes to deleting.
    void namingNothingDeletesNothing()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        const QString fileA = c.pathOf(a), fileB = c.pathOf(b);
        QVERIFY(QFile::rename(fileA, fileA + ".off") && QFile::rename(fileB, fileB + ".off"));
        c.scan();
        const QVariantMap info = c.lib->removalInfo("movie", a);
        QCOMPARE(info.value("files").toInt(), 0);
        QVERIFY(QFile::rename(fileA + ".off", fileA) && QFile::rename(fileB + ".off", fileB));
        c.scan();
        QVERIFY(!c.lib->removeTitle("movie", a, true, info.value("paths").toStringList()));
        QVERIFY(!c.lib->removeTitle("movie", a, true));
        QVERIFY(QFileInfo::exists(fileA) && QFileInfo::exists(fileB));
        QCOMPARE(c.movies().size(), 1);
    }

    // One file reached by two paths (a second library folder with a link): deleting "one version" would take both.
    void linkedCopyIsNotDeletedAlone()
    {
        Case c;
        QTemporaryDir second;
        c.add("Heat (1995)/Heat.1995.mkv", 300);
        QVERIFY(QFile::link(c.path("Heat (1995)"), second.path() + "/Heat (1995)"));
        c.settings.addRoot(second.path(), "auto");
        c.scan();
        const QString linked = second.path() + "/Heat (1995)/Heat.1995.mkv";
        QCOMPARE(c.sql("SELECT COUNT(*) FROM items WHERE kind='movie'").toInt(), 2);
        c.sql("UPDATE items SET tmdb_id=949, title='Heat', meta_state=1 WHERE kind='movie'");
        const int real = c.id("Heat (1995)/Heat.1995.mkv");
        const int link = c.sql("SELECT id FROM items WHERE path='" + linked + "'").toInt();
        for (const int one : {real, link}) {
            QVERIFY(c.lib->removalInfo("version", one).value("linked").toBool());
            QVERIFY(!c.erase("version", one));
            QVERIFY(QFileInfo::exists(c.path("Heat (1995)/Heat.1995.mkv")));
        }
        QVERIFY(!c.lib->removalInfo("movie", real).value("linked").toBool());
        QVERIFY(c.erase("movie", real));
        QVERIFY(!QFileInfo::exists(c.path("Heat (1995)/Heat.1995.mkv")));
        QVERIFY(c.movies().isEmpty());
    }

    // A hidden version is one of those that a delete of the movie takes: it is listed, and says so.
    void choicesNameHiddenVersions()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.lib->setHidden("version", b, true);
        const QVariantList choices = c.lib->removalInfo("movie", a).value("choices").toList();
        QCOMPARE(choices.size(), 2);
        for (const QVariant &v : choices)
            QCOMPARE(v.toMap().value("hidden").toBool(), v.toMap().value("id").toInt() == b);
    }

    void marksOutliveTheirCopy()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.sql(QStringLiteral("UPDATE items SET watched=1, watched_via='play', favorite=1 WHERE id=%1").arg(b));
        QVERIFY(c.erase("version", b));
        QVERIFY(c.of(a, "watched").toBool());
        QVERIFY(c.of(a, "favorite").toBool());
        QCOMPARE(c.of(a, "watched_via").toString(), QStringLiteral("play"));
        QCOMPARE(c.lib->stats().value("moviesPlayed").toInt(), 1);
    }

    // "2 titles are gone" is about movies nobody can play now, each once.
    void goneAndBackCountMovies()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.add("Alien (1979)/Alien.1979.mkv", 210);
        c.scan();
        const int alien = c.match("Alien (1979)/Alien.1979.mkv", 348, "Alien");
        const QString fileA = c.pathOf(a), fileB = c.pathOf(b), fileAlien = c.pathOf(alien);
        QSignalSpy gone(c.lib.get(), &Library::titlesGone), back(c.lib.get(), &Library::titlesReturned);
        const auto move = QStringLiteral("UPDATE items SET path='%1', size=%2 WHERE id=%2");
        // One copy goes: still there.
        c.sql(move.arg("/run/media/nobody/Gone/a.mkv").arg(a));
        QVERIFY(QFile::rename(fileA, fileA + ".off"));
        c.scan();
        QCOMPARE(gone.size(), 0);
        c.sql(QStringLiteral("UPDATE items SET path='%1' WHERE id=%2").arg(fileA).arg(a));
        QVERIFY(QFile::rename(fileA + ".off", fileA));
        c.scan();
        QCOMPARE(back.size(), 0);
        // Both, and another film: two titles.
        for (const auto &[item, file] : {std::pair{a, fileA}, std::pair{b, fileB}, std::pair{alien, fileAlien}}) {
            c.sql(move.arg(QStringLiteral("/run/media/nobody/Gone/%1.mkv").arg(item)).arg(item));
            QVERIFY(QFile::rename(file, file + ".off"));
        }
        c.scan();
        QCOMPARE(gone.size(), 1);
        QCOMPARE(gone.first().at(0).toInt(), 2);
        for (const auto &[item, file] : {std::pair{a, fileA}, std::pair{b, fileB}, std::pair{alien, fileAlien}}) {
            c.sql(QStringLiteral("UPDATE items SET path='%1' WHERE id=%2").arg(file).arg(item));
            QVERIFY(QFile::rename(file + ".off", file));
        }
        c.scan();
        QCOMPARE(back.size(), 1);
        QCOMPARE(back.first().at(0).toInt(), 2);
    }

    // A file matched to the wrong movie leaves without that movie's marks, but with what is its own.
    void identifyOneAway_data()
    {
        QTest::addColumn<bool>("played");
        QTest::newRow("only followed") << false;
        QTest::newRow("played itself") << true;
    }
    void identifyOneAway()
    {
        QFETCH(bool, played);
        Case c;
        const auto [a, b] = c.twoCopies();
        c.lib->saveProgress(a, 5990, 6000);
        if (played)
            c.lib->saveProgress(b, 5990, 6000);
        c.lib->saveProgress(b, 900, 6000);
        c.lib->toggleFavorite("movie", a);
        c.lib->setCategory("movie", a, "other");
        c.lib->useArtworkFile("movie", a, "poster", "/own.jpg");
        QCOMPARE(c.of(b, "poster").toString(), QStringLiteral("/own.jpg"));
        c.lib->applyMatch("version", b, 348);
        QCOMPARE(c.movies().size(), 2);
        QCOMPARE(c.of(a, "tmdb_id").toInt(), 949);
        QCOMPARE(c.of(b, "tmdb_id").toInt(), 348);
        QVERIFY(c.of(a, "watched").toBool() && c.of(a, "favorite").toBool());
        QCOMPARE(c.of(b, "watched").toBool(), played);
        QVERIFY(!c.of(b, "favorite").toBool());
        QCOMPARE(c.of(b, "category").toString(), QString());
        QVERIFY(c.of(b, "poster").toString().isEmpty());
        QCOMPARE(c.of(b, "art_locked").toInt(), 0);
        QCOMPARE(c.of(b, "position").toDouble(), 900.0);
        // And back.
        c.lib->applyMatch("version", b, 949);
        QCOMPARE(c.movies().size(), 1);
        QVERIFY(c.card().value("watched").toBool());
    }

    // Marked by hand: the mark is the movie's, whichever file Play would have started.
    void handMarkStaysWithTheMovie()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        for (const auto &[stays, goes] : {std::pair{a, b}, std::pair{b, a}}) {
            c.lib->setWatched("movie", a, false);
            c.lib->setWatched("movie", a, true);
            c.lib->applyMatch("version", goes, 348);
            QVERIFY(!c.of(goes, "watched").toBool());
            QVERIFY(c.of(stays, "watched").toBool());
            QCOMPARE(c.of(stays, "watched_via").toString(), QStringLiteral("mark"));
            c.lib->applyMatch("version", goes, 949);
        }
    }
    // What was watched was the other movie: this one wasn't.
    void playedWrongFileTakesItsMark()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.lib->saveProgress(a, 600, 6000);
        c.lib->saveProgress(b, 5990, 6000);
        QVERIFY(c.of(a, "watched").toBool());
        c.lib->applyMatch("version", b, 348);
        QVERIFY(c.of(b, "watched").toBool());
        QVERIFY(!c.of(a, "watched").toBool());
        QCOMPARE(c.of(a, "position").toDouble(), 600.0);
    }
    // Set while only that file had it (before versions were grouped).
    void leavingFileGivesTheMovieItsChoices()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.sql(
            QStringLiteral("UPDATE items SET favorite=1, category='other', art_locked=1, poster='/own.jpg' WHERE id=%1").arg(b));
        c.lib->applyMatch("version", b, 348);
        QVERIFY(c.of(a, "favorite").toBool());
        QCOMPARE(c.of(a, "category").toString(), QStringLiteral("other"));
        QCOMPARE(c.of(a, "poster").toString(), QStringLiteral("/own.jpg"));
        QVERIFY(!c.of(b, "favorite").toBool());
    }

    // A title typed by hand names the movie, not two movies.
    void typedTitleKeepsTheVersions()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.lib->setManualTitle("movie", a, "My Heat", 1995);
        QCOMPARE(c.movies().size(), 1);
        QCOMPARE(c.card().value("title").toString(), QStringLiteral("My Heat"));
        QVERIFY(!c.page(a).value("matched").toBool());
        c.lib->reidentifyAll();
        QCOMPARE(c.card().value("title").toString(), QStringLiteral("My Heat"));
        QCOMPARE(c.movies().size(), 1);
        c.lib->setManualTitle("version", b, "Other", 0);
        QCOMPARE(c.movies().size(), 2);
    }

    void identifyMovie()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        c.lib->setWatched("movie", a, true);
        QVERIFY(QFile::remove(c.pathOf(a)));
        c.scan();
        c.lib->applyMatch("movie", b, 348);
        QCOMPARE(c.of(a, "tmdb_id").toInt(), 348);
        QCOMPARE(c.of(b, "tmdb_id").toInt(), 348);
        QVERIFY(c.of(a, "watched").toBool() && c.of(b, "watched").toBool());
    }

    void artworkForAll()
    {
        Case c;
        const auto [a, b] = c.twoCopies();
        write(c.path("own.jpg"), "x");
        c.lib->useArtworkFile("movie", a, "poster", c.path("own.jpg"));
        QVERIFY(QFile::remove(c.pathOf(a)));
        c.scan();
        QVERIFY(c.card().value("poster").toString().contains("own.jpg"));
        c.lib->setArtwork("movie", b, "poster", {}); // None
        QCOMPARE(c.of(a, "poster").toString(), QString());
        QSignalSpy reset(c.lib.get(), &Library::artworkReset);
        c.lib->resetArtwork("movie", b);
        QVERIFY(reset.wait(5000));
        QCOMPARE(c.of(a, "art_locked").toInt(), 0);
        QCOMPARE(c.of(b, "art_locked").toInt(), 0);
    }

    // Matched again (Refresh all titles, or Identify on the movie): the version that was hidden stays the only hidden one.
    void matchedAgainKeepsWhatIsHidden()
    {
        FakeTmdb tmdb;
        const QByteArray film = R"({"id":949,"title":"Heat","release_date":"1995-01-01","runtime":170})";
        tmdb.found.insert("/3/search/movie", R"({"results":[)" + film + "]}");
        tmdb.found.insert("/3/movie/949", film);
        Case c;
        c.lib.reset();
        c.settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        qputenv("VAATA_TMDB_BASE", tmdb.base());
        c.lib = std::make_unique<Library>(&c.settings, c.data.path() + "/data", c.data.path() + "/cache");
        qunsetenv("VAATA_TMDB_BASE");
        QTRY_COMPARE_WITH_TIMEOUT(c.lib->tmdbKeyStatus(), QStringLiteral("valid"), 5000);
        c.add("Heat (1995)/Heat.1995.1080p.mkv", 300);
        c.add("Heat 4K (1995)/Heat.1995.2160p.mkv", 400);
        c.scan();
        const auto matched = [&]() { return c.sql("SELECT COUNT(*) FROM items WHERE tmdb_id=949 AND meta_state=1").toInt(); };
        QTRY_COMPARE_WITH_TIMEOUT(matched(), 2, 5000);
        const int a = c.id("Heat (1995)/Heat.1995.1080p.mkv"), b = c.id("Heat 4K (1995)/Heat.1995.2160p.mkv");
        for (const auto &[hidden, shown] : {std::pair{a, b}, std::pair{b, a}}) {
            c.lib->setHidden("version", hidden, true);
            for (const bool all : {true, false}) {
                if (all)
                    c.lib->reidentifyAll();
                else
                    c.lib->applyMatch("movie", shown, 949);
                QTRY_COMPARE_WITH_TIMEOUT(matched(), 2, 5000);
                QVERIFY(!c.of(shown, "hidden").toBool());
                QVERIFY(c.of(hidden, "hidden").toBool());
            }
            c.lib->setHidden("version", hidden, false);
        }
        c.settings.setTmdbKey({});
    }

    void laterCopyTakesOver_data()
    {
        QTest::addColumn<bool>("grouped");
        QTest::addColumn<bool>("hidden");
        QTest::newRow("grouped") << true << false;
        QTest::newRow("hidden") << true << true;
        QTest::newRow("switched off") << false << false;
    }
    void laterCopyTakesOver()
    {
        QFETCH(bool, grouped);
        QFETCH(bool, hidden);
        FakeTmdb tmdb;
        const QByteArray film = R"({"id":949,"title":"Heat","release_date":"1995-01-01","runtime":170})";
        tmdb.found.insert("/3/search/movie", R"({"results":[)" + film + "]}");
        tmdb.found.insert("/3/movie/949", film);
        Case c;
        const auto [a, b] = c.twoCopies();
        c.settings.setGroupVersions(grouped);
        c.lib->setWatched("movie", a, true);
        c.lib->toggleFavorite("movie", a);
        c.lib->setCategory("movie", a, "other");
        c.lib->setHidden("movie", a, hidden);
        c.sql(QStringLiteral("UPDATE items SET added_at=1000, position=500, art_locked=1, poster='/own.jpg' WHERE id=%1").arg(a));

        c.lib.reset(); // opened again with a key, over the fake TMDB
        c.settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        qputenv("VAATA_TMDB_BASE", tmdb.base());
        c.lib = std::make_unique<Library>(&c.settings, c.data.path() + "/data", c.data.path() + "/cache");
        qunsetenv("VAATA_TMDB_BASE");
        QTRY_COMPARE_WITH_TIMEOUT(c.lib->tmdbKeyStatus(), QStringLiteral("valid"), 5000);
        const QString rel = "New/Heat (1995)/Heat.1995.720p.mkv";
        c.add(rel, 200);
        c.scan();
        const int n = c.id(rel);
        QTRY_COMPARE_WITH_TIMEOUT(c.of(n, "tmdb_id").toInt(), 949, 5000);
        QCOMPARE(c.of(n, "watched").toBool(), grouped);
        QCOMPARE(c.of(n, "favorite").toBool(), grouped);
        QCOMPARE(c.of(n, "category").toString(), grouped ? QStringLiteral("other") : QString());
        QCOMPARE(c.of(n, "poster").toString() == "/own.jpg", grouped);
        QCOMPARE(c.of(n, "hidden").toBool(), hidden);
        QCOMPARE(c.of(n, "position").toDouble(), 0.0);
        QCOMPARE(c.of(n, "new_since").toInt() == 0, grouped);
        QCOMPARE(c.of(n, "added_at").toInt() == 1000, grouped);
        c.settings.setTmdbKey({});
        Q_UNUSED(b)
    }
};

QTEST_GUILESS_MAIN(TstVersions)
#include "tst_versions.moc"
