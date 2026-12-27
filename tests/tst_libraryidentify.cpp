#include <QDateTime>
#include <QSignalSpy>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>

#include "FakeTmdb.h"
#include "LengthCase.h"
#include "LibraryHelpers.h"
#include "core/AppSettings.h"
#include "core/Database.h"
#include "core/Library.h"
#include "core/LibraryInternal.h"

namespace {
void showDark(FakeTmdb &tmdb, const QByteArray &name, const QByteArray &overview, const QByteArray &episode,
              const QByteArray &art)
{
    tmdb.found.insert("/3/search/tv", R"({"results":[{"id":70523,"name":"Dark","first_air_date":"2017-12-01"}]})");
    tmdb.found.insert("/3/tv/70523",
                      R"({"id":70523,"name":")" + name + R"(","first_air_date":"2017-12-01","overview":")" + overview
                          + R"(","vote_average":8.4,"status":"Returning Series","genres":[{"name":"Drama"},{"name":"Mystery"}],
                             "created_by":[{"name":"Jantje Friese"}],"poster_path":"/show)"
                          + art + R"(.jpg"})");
    tmdb.found.insert("/3/tv/70523/season/1",
                      R"({"name":"Season One","overview":"Winden.","poster_path":"/season)" + art + R"(.jpg","episodes":[
                             {"id":11,"episode_number":1,"name":")"
                          + episode + R"(","overview":"A boy is gone.","air_date":"2017-12-01","runtime":51,"vote_average":8.1,
                              "still_path":"/still)"
                          + art + R"(.jpg"},{"id":12,"episode_number":2,"name":"Lies","air_date":"2018-01-05"}]})");
}
} // namespace

class TstLibraryIdentify : public QObject {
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

    void unidentifiedOtherFilesPlayDirectly()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat.1995.mkv", 'a');
        write(r, "Home Videos/Birthday party.mp4", 'b');
        settings.addRoot(r, "auto");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
            QVERIFY(!card(lib, "Heat").value("playsDirectly").toBool());
            QVERIFY(card(lib, "Birthday party").value("playsDirectly").toBool());
            QCOMPARE(card(lib, "Birthday party").value("section").toString(), QStringLiteral("other"));
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET frame='/tmp/vaata-frame.jpg' WHERE guess_title='Birthday party'");
        }
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            const QVariantMap party = card(lib, "Birthday party");
            QCOMPARE(party.value("poster").toString(), QString());
            QCOMPARE(party.value("fanart").toString(), QStringLiteral("file:///tmp/vaata-frame.jpg"));
            QCOMPARE(party.value("frame").toString(), QStringLiteral("file:///tmp/vaata-frame.jpg"));
            QVERIFY(!party.value("framePending").toBool());
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET tmdb_id=603, poster='/tmp/p.jpg' WHERE guess_title='Birthday party'");
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET category='other' WHERE guess_title='Heat'");
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        QVERIFY(card(lib, "Heat").value("playsDirectly").toBool());
        const QVariantMap party = card(lib, "Birthday party");
        QVERIFY(!party.value("playsDirectly").toBool());
        QCOMPARE(party.value("poster").toString(), QStringLiteral("file:///tmp/p.jpg"));
    }

    void unmatchedFilmIsAPlainVideo()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat.1995.mkv", 'a');
        settings.addRoot(r, "auto");
        int id = 0;
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
            id = card(lib, "Heat").value("id").toInt();
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET poster=NULL, poster_path='/p.jpg', logo=NULL, logo_path='/l.png' WHERE id=?", {id});
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        lib.unmatchMovie(id);
        scan(lib);
        const QVariantMap c = card(lib, "Heat.1995");
        QCOMPARE(c.value("section").toString(), QStringLiteral("other"));
        QVERIFY(c.value("playsDirectly").toBool());
        QVERIFY(card(lib, "Heat").isEmpty());
        QCOMPARE(c.value("poster").toString(), QString());
        QCOMPARE(c.value("logo").toString(), QString());
    }

    void seasonTabsTakeTmdbsNameWhenThereIsOne()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Chernobyl/Season 1/Chernobyl.S01E01.mkv", 'a');
        write(r, "Chernobyl/Season 0/Chernobyl.S00E01.mkv", 'b');
        settings.addRoot(r, "auto");
        int show = 0;
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
            show = card(lib, "Chernobyl").value("id").toInt();
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("INSERT INTO seasons(show_id, season, title) VALUES(?, 1, 'Miniseries')", {show});
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        QStringList titles;
        for (const QVariant &s : lib.details("show", show).value("seasons").toList())
            titles << s.toMap().value("title").toString();
        QCOMPARE(titles, (QStringList{"Miniseries", "Specials"}));
    }

    void tmdbNotFoundSettlesNoAnswerRetries()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        settings.setTmdbKey({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        write(media.path(), "Alien (1979)/Alien.1979.mkv", 'b');
        write(media.path(), "Dark/Season 1/Dark.S01E01.mkv", 'c');
        settings.addRoot(media.path(), "auto");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
        }
        // One library at a time: the database is one shared connection.
        auto sql = [&](const QString &query) -> QVariant {
            Database db;
            if (!db.open(data.path() + "/data/library.sqlite"))
                return {};
            if (query.startsWith(QLatin1String("SELECT")))
                return db.scalar(query);
            db.write(query);
            return {};
        };
        sql("UPDATE items SET tmdb_id=949, meta_state=0 WHERE path LIKE '%Heat%'");
        sql("UPDATE items SET tmdb_id=348, meta_state=1, extras=0 WHERE path LIKE '%Alien%'");
        sql("UPDATE shows SET tmdb_id=70523, meta_state=1, extras=1000");
        sql("UPDATE items SET meta_state=0 WHERE kind='episode'");
        FakeTmdb tmdb;
        settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        auto run = [&]() {
            qputenv("VAATA_TMDB_BASE", tmdb.base());
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            qunsetenv("VAATA_TMDB_BASE");
            QTRY_COMPARE_WITH_TIMEOUT(lib.tmdbKeyStatus(), QStringLiteral("valid"), 5000);
            scan(lib);
            QTest::qWait(1000);
        };
        const QString heat = "SELECT meta_state FROM items WHERE path LIKE '%Heat%'";
        const QString episode = "SELECT meta_state FROM items WHERE kind='episode'";
        const QString alien = "SELECT extras FROM items WHERE path LIKE '%Alien%'";

        tmdb.drop = true;
        run();
        QVERIFY(tmdb.asks("/3/movie/949") > 0);
        QVERIFY(tmdb.asks("/3/tv/70523/season/1") > 0);
        QVERIFY(tmdb.asks("/3/movie/348") > 0);
        QCOMPARE(sql(heat).toInt(), 0);
        QCOMPARE(sql(episode).toInt(), 0);
        QCOMPARE(sql(alien).toInt(), 0);

        tmdb.drop = false;
        run();
        QCOMPARE(sql(heat).toInt(), 2);
        QCOMPARE(sql(episode).toInt(), 2);
        QVERIFY(sql(alien).toInt() > 0);

        tmdb.asked.clear();
        run();
        QCOMPARE(tmdb.asked, QStringList());
        settings.setTmdbKey({});
    }

    void refreshOnOpenOnlyWhenOld()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        settings.setTmdbKey({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET tmdb_id=949, meta_state=1, refreshed_at=0, extras=1000");
        }
        FakeTmdb tmdb;
        settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        // One library at a time: the database is one shared connection.
        auto dated = [&](qint64 at) -> qint64 {
            Database db;
            if (!db.open(data.path() + "/data/library.sqlite"))
                return -2;
            if (at >= 0)
                db.write("UPDATE items SET refreshed_at=?", {at});
            return db.scalar("SELECT refreshed_at FROM items").toLongLong();
        };
        auto open = [&](int times, bool now = false) {
            qputenv("VAATA_TMDB_BASE", tmdb.base());
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            qunsetenv("VAATA_TMDB_BASE");
            QTRY_COMPARE_WITH_TIMEOUT(lib.tmdbKeyStatus(), QStringLiteral("valid"), 5000);
            const int id = lib.browse("all", "title").value(0).toMap().value("id").toInt();
            for (int i = 0; i < times; ++i)
                now ? lib.refreshTitle("movie", id) : lib.refreshIfOld("movie", id);
            QTest::qWait(500);
        };
        dated(QDateTime::currentSecsSinceEpoch() - 3600);
        open(1);
        QCOMPARE(tmdb.asks("/3/movie/949"), 0);
        dated(0);
        open(2);
        QCOMPARE(tmdb.asks("/3/movie/949"), 1);
        QVERIFY(dated(-1) > 0);
        open(1, true);
        QCOMPARE(tmdb.asks("/3/movie/949"), 2);
        settings.setTmdbKey({});
    }

    void formerEpisodeIsLookedUp()
    {
        LengthCase t;
        write(t.media.path(), "Anime/Ghost in the Shell - 1995.mkv", 'a');
        t.run();
        t.sql("INSERT INTO shows(key, dir, guess_title, meta_state) VALUES('old', '', 'Ghost in the Shell', 1)");
        t.sql("UPDATE items SET kind='episode', show_id=(SELECT id FROM shows), season=1, episode=1995, title='Old', "
              "meta_state=1, watched=1");
        t.films("Ghost in the Shell", {{9323, 1995, 83}});
        QCOMPARE(t.run().value("title").toString(), QStringLiteral("Ghost in the Shell"));
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 9323);
        QCOMPARE(t.sql("SELECT watched FROM items").toInt(), 1);
    }

    void showDetailsComeFromTmdb()
    {
        LengthCase t;
        showDark(t.tmdb, "Dark", "Four families.", "Secrets", "1");
        for (const char *file :
             {"Season 1/Dark.S01E01.mkv", "Season 1/Dark.S01E02.mkv", "Season 1/Dark.S01E09.mkv", "Specials/Dark.S00E01.mkv"})
            write(t.media.path(), QStringLiteral("Dark/") + QLatin1String(file), file[14]);
        t.run();
        QCOMPARE(t.sql("SELECT tmdb_id||'|'||title||'|'||year||'|'||overview||'|'||rating||'|'||genres||'|'||creators||'|'||"
                       "poster_path||'|'||ongoing||'|'||meta_state FROM shows")
                     .toString(),
                 QStringLiteral("70523|Dark|2017|Four families.|8.4|Drama, Mystery|Jantje Friese|/show1.jpg|1|1"));
        QCOMPARE(t.sql("SELECT title||'|'||overview||'|'||poster_path FROM seasons WHERE season=1").toString(),
                 QStringLiteral("Season One|Winden.|/season1.jpg"));
        QCOMPARE(t.sql("SELECT tmdb_id||'|'||title||'|'||overview||'|'||air_date||'|'||year||'|'||runtime||'|'||rating||'|'||"
                       "still_path||'|'||meta_state FROM items WHERE season=1 AND episode=1")
                     .toString(),
                 QStringLiteral("11|Secrets|A boy is gone.|2017-12-01|2017|51|8.1|/still1.jpg|1"));
        QCOMPARE(t.sql("SELECT title||'|'||year FROM items WHERE episode=2").toString(), QStringLiteral("Lies|2018"));
        // TMDB knows neither, so neither is asked for on every start.
        QCOMPARE(t.sql("SELECT meta_state FROM items WHERE episode=9").toInt(), 2);
        QCOMPARE(t.sql("SELECT meta_state FROM items WHERE season=0").toInt(), 2);
        t.tmdb.asked.clear();
        t.run();
        QCOMPARE(t.tmdb.asked, QStringList());
    }

    void refreshedShowKeepsWhatIsYours_data()
    {
        QTest::addColumn<bool>("all");
        QTest::newRow("one title") << false;
        QTest::newRow("all titles") << true;
    }
    void refreshedShowKeepsWhatIsYours()
    {
        QFETCH(const bool, all);
        LengthCase t;
        showDark(t.tmdb, "Dark", "Old.", "Secrets", "1");
        write(t.media.path(), "Dark/Season 1/Dark.S01E01.mkv", 'a');
        write(t.media.path(), "Dark/Season 1/Dark.S01E02.mkv", 'b');
        writeText(t.media.path(), "Dark/Season 1/Dark.S01E02.nfo", "<episodedetails><title>Mine</title></episodedetails>");
        t.run();
        t.sql("UPDATE items SET watched=1, art_locked=4 WHERE episode=1");
        showDark(t.tmdb, "Dark (new)", "New.", "Secrets (new)", "2");
        t.run([all](Library &lib) {
            if (all)
                lib.updateDetails();
            else
                lib.refreshTitle("show", lib.browse("all", "title").value(0).toMap().value("id").toInt());
        });
        QCOMPARE(t.sql("SELECT title||'|'||overview||'|'||poster_path FROM shows").toString(),
                 QStringLiteral("Dark (new)|New.|/show2.jpg"));
        QCOMPARE(t.sql("SELECT poster_path FROM seasons").toString(), QStringLiteral("/season2.jpg"));
        QCOMPARE(t.sql("SELECT title||'|'||watched||'|'||still_path FROM items WHERE episode=1").toString(),
                 QStringLiteral("Secrets (new)|1|/still1.jpg"));
        QCOMPARE(t.sql("SELECT title FROM items WHERE episode=2").toString(), QStringLiteral("Mine"));
    }

    void unknownShowIsFoundLater()
    {
        LengthCase t;
        write(t.media.path(), "Dark/Season 1/Dark.S01E01.mkv", 'a');
        t.tmdb.found.insert("/3/search/tv", R"({"results":[]})");
        int unmatched = -1;
        t.run([&unmatched](Library &lib) { unmatched = lib.unmatchedCount(); });
        QCOMPARE(unmatched, 1);
        showDark(t.tmdb, "Dark", "Four families.", "Secrets", "1");
        t.run([](Library &lib) { lib.identifyUnmatched(); });
        QCOMPARE(t.sql("SELECT overview FROM shows").toString(), QStringLiteral("Four families."));
        QCOMPARE(t.sql("SELECT title FROM items").toString(), QStringLiteral("Secrets"));
    }

    void renamedLooseShowKeepsItsChoices()
    {
        LengthCase t;
        write(t.media.path(), "www.site.com - Lost.S01E01.mkv", 'a');
        t.run();
        t.sql("UPDATE shows SET key='old', guess_title='www site com - Lost', favorite=1");
        t.run();
        QCOMPARE(t.sql("SELECT COUNT(*) FROM shows").toInt(), 1);
        QCOMPARE(t.sql("SELECT favorite FROM shows").toInt(), 1);
        QVERIFY(t.sql("SELECT key FROM shows").toString().endsWith("#lost"));
    }

    void discLabelNamesTheFilm()
    {
        LengthCase t;
        QByteArray image(17 * 2048, '\0');
        image.replace(16 * 2048, 6,
                      QByteArray("\x01"
                                 "CD001"));
        image.replace(16 * 2048 + 40, 32, QByteArray("HEAT_DISC1").leftJustified(32, ' '));
        writeText(t.media.path(), "DISC1.iso", image);
        t.films("Heat", {{949, 1995, 170}});
        QCOMPARE(t.run().value("title").toString(), QStringLiteral("Heat"));
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
    }

    void unnamedDiscIsNotSearched()
    {
        LengthCase t;
        writeText(t.media.path(), "Movie.iso", QByteArray(17 * 2048, '\0'));
        t.films("Movie", {{5, 2001, 100}});
        t.run();
        QCOMPARE(t.tmdb.asks("/3/search/movie"), 0);
        QCOMPARE(t.sql("SELECT meta_state FROM items").toInt(), 2);
    }

    void noAnswerAfterARejection()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 30);
        t.films("Heat", {{62214, 2012, 87}, {32085, 1984, 29}});
        t.tmdb.dropPath = "/3/movie/32085";
        t.run();
        QCOMPARE(t.sql("SELECT meta_state FROM items").toInt(), 0);
        t.tmdb.dropPath.clear();
        t.run();
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 32085);
    }

    void identifySearchFailureIsReported()
    {
        QTemporaryDir data;
        AppSettings settings;
        settings.setRoots({});
        settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        qputenv("VAATA_TMDB_BASE", "http://127.0.0.1:1/3"); // nothing listens there
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        qunsetenv("VAATA_TMDB_BASE");
        QSignalSpy spy(&lib, &Library::identifyResults);
        lib.identifySearch("movie", "Heat", 1995);
        QVERIFY(spy.wait(20000));
        QVERIFY(spy.first().at(0).toList().isEmpty());
        QCOMPARE(spy.first().at(1).toBool(), true);
        settings.setTmdbKey({});
    }

    void identifyResultsDoNotWaitForGenres()
    {
        QTemporaryDir data;
        AppSettings settings;
        settings.setRoots({});
        settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        FakeTmdb tmdb;
        tmdb.found["/3/search/movie"] = R"({"results":[{"id":949,"title":"Heat","release_date":"1995-12-15","genre_ids":[80]}]})";
        tmdb.found["/3/genre/movie/list"] = R"({"genres":[{"id":80,"name":"Crime"}]})";
        tmdb.hold = "/3/genre/movie/list";
        qputenv("VAATA_TMDB_BASE", tmdb.base());
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        qunsetenv("VAATA_TMDB_BASE");
        QSignalSpy results(&lib, &Library::identifyResults);
        QSignalSpy genres(&lib, &Library::identifyGenres);
        lib.identifySearch("movie", "Heat", 1995);
        QVERIFY(results.wait(5000));
        QCOMPARE(results.first().at(0).toList().size(), 1);
        QTRY_COMPARE(tmdb.asks("/3/genre/movie/list"), 1);
        QVERIFY(genres.isEmpty());
        tmdb.release();
        QVERIFY(genres.wait(5000));
        QCOMPARE(genres.first().at(0).toMap().value("949").toString(), QStringLiteral("Crime"));
        settings.setTmdbKey({});
    }

    void creditTextNamesAtMostThree()
    {
        QCOMPARE(LibraryInternal::creditText({}), QString());
        QCOMPARE(LibraryInternal::creditText(QStringLiteral("Christopher Nolan")), QStringLiteral("Christopher Nolan"));
        QCOMPARE(LibraryInternal::creditText(QStringLiteral("Joel Coen; Ethan Coen")), QStringLiteral("Joel Coen, Ethan Coen"));
        QCOMPARE(LibraryInternal::creditText(QStringLiteral("Sammy Davis, Jr.; Someone")),
                 QStringLiteral("Sammy Davis, Jr., Someone"));
        QCOMPARE(LibraryInternal::creditText(QStringLiteral("A; B; C; D; E")), QStringLiteral("A, B, C +2"));
    }

    void creditNamesFromTmdbJson()
    {
        const QJsonObject film{{"credits",
                                QJsonObject{{"crew",
                                             QJsonArray{QJsonObject{{"job", "Director"}, {"name", "Joel Coen"}},
                                                        QJsonObject{{"job", "Producer"}, {"name", "Someone"}},
                                                        QJsonObject{{"job", "Director"}, {"name", "Ethan Coen"}},
                                                        QJsonObject{{"job", "Director"}, {"name", "Joel Coen"}}}}}}};
        QCOMPARE(LibraryInternal::creditNames(film, false), QStringLiteral("Joel Coen; Ethan Coen"));
        const QJsonObject show{{"created_by", QJsonArray{QJsonObject{{"name", "Vince Gilligan"}}}}};
        QCOMPARE(LibraryInternal::creditNames(show, true), QStringLiteral("Vince Gilligan"));
        QCOMPARE(LibraryInternal::creditNames(QJsonObject{}, false), QString());
    }

    void localMetadataApplied()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        settings.setTmdbKey(QString());
        qunsetenv("VAATA_TMDB_KEY");
        write(r, "Films/Alien.1979.mkv", 'i');
        writeText(r, "Films/Alien.1979.nfo", "<movie><title>Alien (Director's Cut)</title><year>1979</year></movie>");
        writeText(r, "Films/Alien.1979-poster.jpg", "jpg");
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'j');
        writeText(r, "Lost/tvshow.nfo", "<tvshow><title>Lost (2004)</title></tvshow>");
        writeText(r, "Lost/Season 1/Lost.S01E01.nfo", "<episodedetails><title>Pilot</title></episodedetails>");
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QTRY_VERIFY_WITH_TIMEOUT(!card(lib, "Alien (Director's Cut)").isEmpty(), 5000);
        QVERIFY(QUrl(card(lib, "Alien (Director's Cut)").value("poster").toString()).path().endsWith("Alien.1979-poster.jpg"));
        QTRY_VERIFY_WITH_TIMEOUT(!card(lib, "Lost (2004)").isEmpty(), 5000);
        const int show = card(lib, "Lost (2004)").value("id").toInt();
        const QVariantMap ep
            = lib.details("show", show).value("seasons").toList().value(0).toMap().value("episodes").toList().value(0).toMap();
        QCOMPARE(ep.value("episodeTitle").toString(), QStringLiteral("Pilot"));
    }

    void refreshAllStartsOverButKeepsClipsInOther()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Birthday party.mp4", 'b');
        write(media.path(), "Heat.1995.mkv", 'h');
        write(media.path(), "Lost/Season 1/Lost.S01E01.mkv", 'l');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int clip = card(lib, "Birthday party").value("id").toInt();
        lib.unmatchMovie(clip);
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        for (const char *found : {"UPDATE items SET tmdb_id=949, title='Found', meta_state=1 WHERE guess_title='Heat'",
                                  "UPDATE items SET title='Found', meta_state=1 WHERE kind='episode'",
                                  "UPDATE shows SET tmdb_id=4607, title='Found', meta_state=1",
                                  "INSERT INTO seasons(show_id, season, title) SELECT id, 1, 'Found' FROM shows"})
            QVERIFY(q.exec(QString::fromLatin1(found)));
        lib.reidentifyAll();
        QVERIFY(q.exec(QStringLiteral("SELECT title, category, locked, meta_state, tmdb_id FROM items WHERE id=%1").arg(clip)));
        QVERIFY(q.next());
        QCOMPARE(q.value(0).toString(), QStringLiteral("Birthday party"));
        QCOMPARE(q.value(1).toString(), QStringLiteral("other"));
        QCOMPARE(q.value(2).toInt(), 1);
        QCOMPARE(q.value(3).toInt(), 1);
        QCOMPARE(q.value(4).toInt(), 0);
        for (const char *left :
             {"SELECT COUNT(*) FROM items WHERE title='Found' OR tmdb_id=949",
              "SELECT COUNT(*) FROM shows WHERE title='Found' OR tmdb_id=4607", "SELECT COUNT(*) FROM seasons"}) {
            QVERIFY(q.exec(QString::fromLatin1(left)));
            QVERIFY(q.next());
            QVERIFY2(q.value(0).toInt() == 0, left);
        }
    }
};

QTEST_GUILESS_MAIN(TstLibraryIdentify)
#include "tst_libraryidentify.moc"
