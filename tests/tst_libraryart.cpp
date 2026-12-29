#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QImage>
#include <QSignalSpy>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>

#include "LibraryHelpers.h"
#include "core/AppSettings.h"
#include "core/Database.h"
#include "core/Library.h"
#include "core/LibraryInternal.h"

class TstLibraryArt : public QObject {
    Q_OBJECT
    QTemporaryDir m_images;

private slots:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);
        // Before anything builds an image URL.
        QVERIFY(m_images.isValid());
        writeText(m_images.path(), "w342/p.jpg", "POSTER");
        qputenv("VAATA_TMDB_IMAGE_BASE", QUrl::fromLocalFile(m_images.path()).toString().toUtf8());
    }

    void artUrlNamesTheRowAndThePicture()
    {
        QCOMPARE(Library::artUrl("items", 12, "poster", "/abc.jpg", "w342"),
                 QStringLiteral("image://art/items/12/poster/w342/abc.jpg"));
        QVERIFY(Library::artUrl("items", 12, "poster", "", "w342").isEmpty());
    }

    void fetchArtWritesColumnQuietly()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int id = card(lib, "Heat").value("id").toInt();
        QVERIFY(id > 0);
        QTest::qWait(600); // the scan's own refresh
        namePoster(id, "/p.jpg");
        const int revision = lib.revision();
        QString got;
        bool called = false;
        lib.fetchArt(QStringLiteral("items/%1/poster/w342/p.jpg").arg(id), true, [&](const QString &p) {
            got = p;
            called = true;
        });
        QTRY_VERIFY(called);
        QVERIFY2(got.endsWith(QLatin1String("w342_p.jpg")), qPrintable(got));
        Database db;
        QVERIFY(db.open(data.path() + "/data/library.sqlite"));
        QCOMPARE(db.scalar("SELECT poster FROM items WHERE id=?", {id}).toString(), got);
        QTest::qWait(500); // past the refresh delay
        QCOMPARE(lib.revision(), revision);

        called = false;
        lib.fetchArt(QStringLiteral("items/%1/fanart/w1280/none.jpg").arg(id), true, [&](const QString &p) {
            got = p;
            called = true;
        });
        QTRY_VERIFY(called);
        QVERIFY(got.isEmpty());
        QVERIFY(db.scalar("SELECT fanart FROM items WHERE id=?", {id}).toString().isEmpty());
    }

    void fetchArtFollowsTheFileOnDisk()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        int id = 0;
        QString onDisk;
        const auto fetch = [&](Library &lib, const QString &size) {
            QString got;
            bool called = false;
            lib.fetchArt(QStringLiteral("items/%1/poster/%2/p.jpg").arg(id).arg(size), true, [&](const QString &p) {
                got = p;
                called = true;
            });
            [&]() { QTRY_VERIFY(called); }();
            return got;
        };
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
            id = card(lib, "Heat").value("id").toInt();
            namePoster(id, "/p.jpg");
            onDisk = fetch(lib, "w342");
        }
        const auto setPoster = [&](const QString &file) {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET poster=? WHERE id=?", {file, id});
        };
        const auto poster = [&]() {
            Database db;
            return db.open(data.path() + "/data/library.sqlite")
                ? db.scalar("SELECT poster FROM items WHERE id=?", {id}).toString()
                : QString();
        };
        setPoster("/elsewhere.jpg");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            QCOMPARE(fetch(lib, "w342"), onDisk);
        }
        QCOMPARE(poster(), onDisk);
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            QCOMPARE(fetch(lib, "w500"), onDisk);
        }
        QCOMPARE(poster(), onDisk);
    }

    void fetchArtLeavesAClearedRowAlone()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int id = card(lib, "Heat").value("id").toInt();
        bool called = false;
        lib.fetchArt(QStringLiteral("items/%1/poster/w342/p.jpg").arg(id), true, [&](const QString &) { called = true; });
        QTRY_VERIFY(called);
        Database db;
        QVERIFY(db.open(data.path() + "/data/library.sqlite"));
        QVERIFY(db.scalar("SELECT poster FROM items WHERE id=?", {id}).toString().isEmpty());
    }

    void cardsUseArtUrls()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        write(media.path(), "Alien (1979)/Alien.1979.mkv", 'b');
        write(media.path(), "Fargo (1996)/Fargo.1996.mkv", 'c');
        settings.addRoot(media.path(), "auto");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
        }
        const QString cached = data.path() + "/cache/images/w342_old.jpg";
        QVERIFY(QImage(8, 8, QImage::Format_RGB32).save(media.path() + "/Alien (1979)/poster.jpg"));
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET meta_state=1, poster=NULL, poster_path='/p.jpg', fanart=NULL, fanart_path='/f.jpg', "
                     "logo=NULL, logo_path='/l.png' WHERE guess_title='Heat'");
            db.write("UPDATE items SET meta_state=1, poster=?, poster_path='/p2.jpg' WHERE guess_title='Alien'",
                     {media.path() + "/Alien (1979)/poster.jpg"});
            db.write("UPDATE items SET meta_state=1, poster=?, poster_path='/p3.jpg' WHERE guess_title='Fargo'", {cached});
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        const QVariantMap heat = card(lib, "Heat");
        const QString id = heat.value("id").toString();
        QCOMPARE(heat.value("poster").toString(), "image://art/items/" + id + "/poster/w342/p.jpg");
        QVERIFY2(heat.value("fanart").toString().startsWith("image://art/items/" + id + "/fanart/w"),
                 qPrintable(heat.value("fanart").toString()));
        QCOMPARE(heat.value("logo").toString(), "image://art/items/" + id + "/logo/w500/l.png");
        const QString alienPoster = card(lib, "Alien").value("poster").toString();
        QVERIFY2(alienPoster.startsWith(QLatin1String("file://")) && alienPoster.contains(QLatin1String("?v=")),
                 qPrintable(alienPoster));
        const QVariantMap fargo = card(lib, "Fargo");
        QCOMPARE(fargo.value("poster").toString(), "image://art/items/" + fargo.value("id").toString() + "/poster/w342/p3.jpg");
        const QVariantMap details = lib.details("movie", heat.value("id").toInt());
        QCOMPARE(details.value("poster").toString(), heat.value("poster").toString());
        QCOMPARE(details.value("fanart").toString(), heat.value("fanart").toString());
    }

    void framesOnlyWhenAsked()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        write(media.path(), "Alien (1979)/Alien.1979.mkv", 'b');
        settings.addRoot(media.path(), "auto");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET meta_state=1");
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        const int heat = card(lib, "Heat").value("id").toInt();
        QVERIFY(heat > 0);
        QVERIFY(card(lib, "Alien").value("framePending").toBool());
        QSignalSpy taken(&lib, &Library::frameTaken);
        lib.requestFrame(heat);
        // Not a real video: "-" shows that it was tried.
        QTRY_VERIFY(!card(lib, "Heat").value("framePending").toBool());
        QCOMPARE(taken.value(0), QVariantList({heat, QString()}));
        QTest::qWait(1500);
        QVERIFY(card(lib, "Alien").value("framePending").toBool());
    }

    void episodeAndPartTilesCanAskForAFrame()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        settings.setJoinParts(false);
        write(r, "Das.Boot.1981.CD1.avi", 'c');
        write(r, "Das.Boot.1981.CD2.avi", 'd');
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'e');
        write(r, "Lost/Season 2/Lost.S02E01.mkv", 'f');
        write(r, "Lost/Specials/Lost.S00E01.mkv", 'g');
        settings.addRoot(r, "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const QVariantMap ep = lib.details("show", card(lib, "Lost").value("id").toInt())
                                   .value("seasons")
                                   .toList()
                                   .value(0)
                                   .toMap()
                                   .value("episodes")
                                   .toList()
                                   .value(0)
                                   .toMap();
        QVERIFY(ep.value("framePending").toBool());
        QCOMPARE(ep.value("frameItem").toInt(), ep.value("id").toInt());
        QCOMPARE(card(lib, "Lost").value("frameItem").toInt(), ep.value("id").toInt());
        QCOMPARE(ep.value("season").toInt(), 1);
        const QVariantMap part
            = lib.details("movie", card(lib, "Das Boot").value("id").toInt()).value("parts").toList().value(1).toMap();
        QVERIFY(part.value("framePending").toBool());
        QCOMPARE(part.value("frameItem").toInt(), part.value("id").toInt());
    }

    void fetchArtBadSpec()
    {
        QTemporaryDir data;
        AppSettings settings;
        settings.setRoots({});
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        for (const QString &spec : {QStringLiteral("items/x/poster/w342/p.jpg"), QStringLiteral("items/1/overview/w342/p.jpg"),
                                    QStringLiteral("users/1/poster/w342/p.jpg"), QStringLiteral("items/1/poster")}) {
            bool called = false;
            QString got = "unset";
            lib.fetchArt(spec, true, [&](const QString &p) {
                got = p;
                called = true;
            });
            QVERIFY2(called, qPrintable(spec));
            QVERIFY(got.isEmpty());
        }
    }

    void posterSizeStaysSharpForTheCoverWidth()
    {
        QCOMPARE(Library::posterSizeFor(180), QStringLiteral("w342"));
        QCOMPARE(Library::posterSizeFor(342), QStringLiteral("w342"));
        QCOMPARE(Library::posterSizeFor(343), QStringLiteral("w500"));
        QCOMPARE(Library::posterSizeFor(500), QStringLiteral("w500"));
        QCOMPARE(Library::posterSizeFor(640), QStringLiteral("w780"));
    }

    void noCoverChosenShowsNone()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        int id = 0;
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
            id = card(lib, "Heat").value("id").toInt();
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET meta_state=1, poster=NULL, poster_path='/p.jpg' WHERE id=?", {id});
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        QVERIFY(card(lib, "Heat").value("poster").toString().startsWith(QLatin1String("image://art/")));
        lib.setArtwork("movie", id, "poster", QString());
        QTRY_COMPARE(card(lib, "Heat").value("poster").toString(), QString());
    }

    void customArtworkIsKnown()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int heat = card(lib, "Heat").value("id").toInt();
        QVERIFY(!lib.hasCustomArtwork("movie", heat));
        lib.setArtwork("movie", heat, "poster", {});
        QVERIFY(lib.hasCustomArtwork("movie", heat));
        lib.resetArtwork("movie", heat);
        QVERIFY(!lib.hasCustomArtwork("movie", heat));
    }

    void cacheUpkeep()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995).mkv", 'h');
        settings.addRoot(media.path(), "auto");
        const QString cache = data.path() + "/cache", images = cache + "/images", frames = cache + "/frames";
        {
            Library lib(&settings, data.path() + "/data", cache);
            scan(lib);
        }
        QDir().mkpath(images);
        const QDateTime old = QDateTime::currentDateTime().addDays(-1);
        auto file = [&old](const QString &path) {
            QFile f(path);
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write("x");
            f.close();
            QVERIFY(f.open(QIODevice::ReadWrite));
            QVERIFY(f.setFileTime(old, QFileDevice::FileModificationTime));
        };
        file(images + "/used.img");
        file(images + "/orphan.img");
        file(frames + "/99.jpg");
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET fanart=?, poster=?, frame=?, refreshed_at=123",
                     {images + "/used.img", images + "/gone.img", frames + "/gone.jpg"});
        }
        {
            Library lib(&settings, data.path() + "/data", cache);
            lib.repairImages();
            lib.cleanCache();
            QTRY_VERIFY_WITH_TIMEOUT(lib.cacheBytes() > 0, 5000);
        }
        QVERIFY(QFile::exists(images + "/used.img"));
        QVERIFY(!QFile::exists(images + "/orphan.img"));
        QVERIFY(!QFile::exists(frames + "/99.jpg"));
        Database db;
        QVERIFY(db.open(data.path() + "/data/library.sqlite"));
        const QVariantMap r = db.row("SELECT poster, frame, refreshed_at FROM items");
        QVERIFY(r.value("poster").isNull());
        QVERIFY(r.value("frame").isNull());
        QCOMPARE(r.value("refreshed_at").toInt(), 0);
    }

    void clearedCacheKeepsYourOwn()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995).mkv", 'h');
        settings.addRoot(media.path(), "auto");
        const QString cache = data.path() + "/cache", own = data.path() + "/data/artwork/items-1-fanart-1.jpg";
        Library lib(&settings, data.path() + "/data", cache);
        scan(lib);
        const QStringList cached{cache + "/images/w342/a.img", cache + "/frames/1.jpg", cache + "/previews/b.jpg"};
        for (const QString &file : cached + QStringList{own})
            writeText(QFileInfo(file).path(), QFileInfo(file).fileName(), "x");
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec(QStringLiteral("UPDATE items SET poster='%1', fanart='%2'").arg(cached.first(), own)));
        lib.clearCache();
        for (const QString &file : cached)
            QVERIFY2(!QFile::exists(file), qPrintable(file));
        QVERIFY(QFile::exists(own));
        QVERIFY(QFile::exists(media.filePath("Heat (1995).mkv")));
        QVERIFY(q.exec("SELECT poster, fanart FROM items") && q.next());
        QVERIFY(q.value(0).isNull());
        QCOMPARE(q.value(1).toString(), own);
        QTRY_COMPARE(lib.cacheBytes(), qint64(0));
    }

    void screenSaverBackdrops()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        for (const char *f : {"Heat.1995.mkv", "Alien.1979.mkv", "Brazil.1985.mkv", "Lost/Lost.S01E01.mkv"})
            write(media.path(), f, f[0]);
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QVERIFY(lib.screenSaverBackdrops(10).isEmpty());
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec("UPDATE items SET fanart_path='/x.jpg' WHERE guess_title IN ('Heat', 'Alien')"));
        QVERIFY(q.exec("UPDATE items SET hidden=1 WHERE guess_title='Alien'"));
        QVERIFY(q.exec("UPDATE shows SET fanart_path='/y.jpg'"));
        QStringList found = lib.screenSaverBackdrops(10);
        found.sort();
        QCOMPARE(found.size(), 2);
        QVERIFY(found.at(0).contains("/x.jpg"));
        QVERIFY(found.at(1).contains("/y.jpg"));
        QCOMPARE(lib.screenSaverBackdrops(1).size(), 1);
    }

    void artworkFolderOfLooseShow()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "TV/Pack.S01/Severance.S01E01.mkv", 's');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec("UPDATE shows SET dir=NULL"));
        QVERIFY(q.exec("SELECT id FROM items WHERE kind='episode'"));
        QVERIFY(q.next());
        QSignalSpy options(&lib, &Library::artworkOptionsReady);
        lib.artworkOptions("episode", q.value(0).toInt());
        QVERIFY(options.wait());
        QCOMPARE(options.takeFirst().at(0).toMap().value("folder").toString(), media.path() + "/TV/Pack.S01");
    }

    void episodeStillOfYourOwn()
    {
        QTemporaryDir data, media, elsewhere;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "TV/Severance/Severance.S01E01.mkv", 's');
        const QString thumb = media.path() + "/TV/Severance/Severance.S01E01-thumb.jpg";
        QVERIFY(QImage(64, 36, QImage::Format_RGB32).save(thumb));
        QVERIFY(QImage(1280, 720, QImage::Format_RGB32).save(elsewhere.path() + "/mine.png"));
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec("SELECT id FROM items WHERE kind='episode'"));
        QVERIFY(q.next());
        const int id = q.value(0).toInt();

        QSignalSpy options(&lib, &Library::artworkOptionsReady);
        lib.artworkOptions("still", id);
        QVERIFY(options.wait());
        const QVariantMap o = options.takeFirst().at(0).toMap();
        QCOMPARE(o.value("folderBackdrop").toMap().value("path").toString(), thumb);
        QCOMPARE(o.value("currentBackdrop").toString(), thumb);
        QVERIFY(!o.contains("folderPoster"));

        QSignalSpy imported(&lib, &Library::artworkImported);
        lib.importArtwork("still", id, "fanart", elsewhere.path() + "/mine.png");
        QVERIFY(imported.wait());
        auto still = [&]() {
            [&]() { QVERIFY(q.exec(QStringLiteral("SELECT still, art_locked FROM items WHERE id=%1").arg(id)) && q.next()); }();
            return std::pair{q.value(0).toString(), q.value(1).toInt()};
        };
        QVERIFY2(still().first.contains("/data/artwork/items-" + QString::number(id) + "-still-"), qPrintable(still().first));
        QCOMPARE(still().second & 4, 4);
        scan(lib);
        QVERIFY(still().first.contains("-still-"));

        lib.setArtwork("still", id, "fanart", "");
        const QVariantMap card
            = lib.details("episode", id).value("seasons").toList().first().toMap().value("episodes").toList().first().toMap();
        QCOMPARE(card.value("none").toInt() & 4, 4);
        QVERIFY2(card.value("still").toString().isEmpty(), qPrintable(card.value("still").toString()));
        QVERIFY(!card.value("framePending").toBool());

        QSignalSpy reset(&lib, &Library::artworkReset);
        lib.resetArtwork("still", id);
        QVERIFY(reset.wait());
        QCOMPARE(still().first, thumb);
        QCOMPARE(still().second & 4, 0);
        QCOMPARE(QDir(data.path() + "/data/artwork").entryList(QDir::Files).size(), 0);
    }

    void coverOutsideTheApp()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "My #1/Heat (1995)/Heat.1995.mkv", 'h');
        write(r, "Alien.1979.mkv", 'a');
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'l');
        for (const char *dir : {"/My #1/Heat (1995)", "/Lost"})
            QVERIFY(QImage(60, 90, QImage::Format_RGB32).save(r + dir + "/poster.jpg"));
        settings.addRoot(r, "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        auto cover = [&lib](int id) { return lib.playInfo(id).value("cover").toString(); };
        QTRY_COMPARE(cover(card(lib, "Heat").value("id").toInt()), "file://" + r + "/My%20%231/Heat%20(1995)/poster.jpg");
        QCOMPARE(cover(card(lib, "Alien").value("id").toInt()), "");
        const QVariantList seasons = lib.details("show", card(lib, "Lost").value("id").toInt()).value("seasons").toList();
        const QVariantMap episode = seasons.value(0).toMap().value("episodes").toList().value(0).toMap();
        QTRY_COMPARE(cover(episode.value("id").toInt()), "file://" + r + "/Lost/poster.jpg");
    }

    void artworkFilesOfYourOwn()
    {
        QTemporaryDir data, media, elsewhere;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'h');
        QVERIFY(QImage(60, 90, QImage::Format_RGB32).save(media.path() + "/Heat (1995)/poster.jpg"));
        QImage wide(4000, 2000, QImage::Format_ARGB32);
        wide.fill(Qt::transparent);
        QVERIFY(wide.save(elsewhere.path() + "/wide.png"));
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int id = card(lib, "Heat").value("id").toInt();

        QSignalSpy options(&lib, &Library::artworkOptionsReady);
        lib.artworkOptions("movie", id);
        QVERIFY(options.wait());
        QVariantMap o = options.takeFirst().at(0).toMap();
        QVERIFY(!o.contains("error"));
        QCOMPARE(o.value("folder").toString(), media.path() + "/Heat (1995)");
        QCOMPARE(o.value("folderPoster").toMap().value("path").toString(), media.path() + "/Heat (1995)/poster.jpg");
        QCOMPARE(o.value("folderPoster").toMap().value("width").toInt(), 60);
        QVERIFY(o.value("ownBackdrop").toMap().isEmpty());

        QSignalSpy imported(&lib, &Library::artworkImported);
        for (int i = 0; i < 2; ++i) {
            lib.importArtwork("movie", id, "fanart", elsewhere.path() + "/wide.png");
            QVERIFY(imported.wait());
            QCOMPARE(imported.takeFirst().at(1).toString(), QString());
            QTest::qWait(2); // a new name each time
        }
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec(QStringLiteral("SELECT fanart, art_locked FROM items WHERE id=%1").arg(id)));
        QVERIFY(q.next());
        const QString copy = q.value(0).toString();
        QVERIFY2(copy.startsWith(data.path() + "/data/artwork/"), qPrintable(copy));
        QCOMPARE(q.value(1).toInt() & 2, 2);
        QCOMPARE(QImage(copy).size(), QSize(3840, 1920));
        QCOMPARE(QDir(data.path() + "/data/artwork").entryList(QDir::Files).size(), 1);

        lib.artworkOptions("movie", id);
        QVERIFY(options.wait());
        QCOMPARE(options.takeFirst().at(0).toMap().value("ownBackdrop").toMap().value("path").toString(), copy);

        QVERIFY(
            q.exec(QStringLiteral("UPDATE items SET tmdb_id=949, poster='/elsewhere.jpg', art_locked=3 WHERE id=%1").arg(id)));
        QSignalSpy reset(&lib, &Library::artworkReset);
        lib.resetArtwork("movie", id);
        QVERIFY(reset.wait());
        QCOMPARE(QDir(data.path() + "/data/artwork").entryList(QDir::Files).size(), 0);
        QVERIFY(q.exec(QStringLiteral("SELECT tmdb_id, poster, fanart, art_locked FROM items WHERE id=%1").arg(id)));
        QVERIFY(q.next());
        QCOMPARE(q.value(0).toInt(), 949);
        QCOMPARE(q.value(1).toString(), media.path() + "/Heat (1995)/poster.jpg");
        QVERIFY(q.value(2).isNull());
        QCOMPARE(q.value(3).toInt(), 0);

        lib.importArtwork("movie", id, "poster", elsewhere.path() + "/missing.png");
        QVERIFY(imported.wait());
        QVERIFY(!imported.takeFirst().at(1).toString().isEmpty());
    }

    void ownCoversOutliveNothingThatUsesThem()
    {
        QTemporaryDir data, media, elsewhere;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'h');
        write(media.path(), "Ronin (1998)/Ronin.1998.mkv", 'r');
        QImage pic(60, 90, QImage::Format_RGB32);
        QVERIFY(pic.save(elsewhere.path() + "/mine.png"));
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int heat = card(lib, "Heat").value("id").toInt(), ronin = card(lib, "Ronin").value("id").toInt();
        const QString art = data.path() + "/data/artwork";
        QDir().mkpath(art);
        const QString shared = QStringLiteral("%1/items-%2-poster-1.jpg").arg(art).arg(heat);
        QVERIFY(pic.save(shared, "JPG"));
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec(
            QStringLiteral("UPDATE items SET poster='%1', art_locked=1 WHERE id IN (%2, %3)").arg(shared).arg(heat).arg(ronin)));

        QSignalSpy imported(&lib, &Library::artworkImported);
        lib.importArtwork("movie", heat, "poster", elsewhere.path() + "/mine.png");
        QVERIFY(imported.wait());
        QVERIFY(QFileInfo::exists(shared));
        QCOMPARE(QDir(art).entryList(QDir::Files).size(), 2);

        const QString own = QStringLiteral("%1/items-%2-poster-1.jpg").arg(art).arg(ronin);
        QVERIFY(pic.save(own, "JPG"));
        QVERIFY(lib.removeTitle("movie", ronin, true, lib.removalInfo("movie", ronin).value("paths").toStringList()));
        QVERIFY(!QFileInfo::exists(own));
        QCOMPARE(QDir(art).entryList(QDir::Files).size(), 2);
    }
};

QTEST_GUILESS_MAIN(TstLibraryArt)
#include "tst_libraryart.moc"
