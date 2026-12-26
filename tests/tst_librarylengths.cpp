#include <QFile>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>

#include "LengthCase.h"
#include "LibraryHelpers.h"
#include "core/FileHash.h"
#include "core/Library.h"
#include "core/LibraryInternal.h"
#include "core/MatchScore.h"

class TstLibraryLengths : public QObject {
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

    void clipIsNotTheFilm_data()
    {
        QTest::addColumn<QString>("file");
        QTest::addColumn<int>("minutes");
        QTest::addColumn<Films>("films");
        QTest::addColumn<int>("matched");
        const Films heat{{949, 1995, 170}};
        QTest::newRow("clip") << "Heat.mkv" << 2 << heat << 0;
        QTest::newRow("short, with a year") << "Heat (1995).mkv" << 2 << heat << 949;
        QTest::newRow("short, with release tags") << "Heat.1080p.BluRay.mkv" << 2 << heat << 949;
        QTest::newRow("short, in a film's folder") << "Heat (1995)/Heat.mkv" << 2 << heat << 949;
        QTest::newRow("clip with a date") << "Heat 2023-05-14.mkv" << 2 << heat << 0;
        QTest::newRow("the film") << "Heat.mkv" << 165 << heat << 949;
        QTest::newRow("film's length unknown") << "Heat.mkv" << 2 << Films{{949, 1995, 0}} << 949;
        QTest::newRow("a short film of the same name")
            << "Heat.mkv" << 30 << Films{{62214, 2012, 87}, {32085, 1984, 29}} << 32085;
        QTest::newRow("no stand-in without a length") << "Heat.mkv" << 2 << Films{{949, 1995, 170}, {5, 2001, 0}} << 0;
        QTest::newRow("a part") << "Heat.1995.CD1.mkv" << 60 << heat << 949;
    }

    void clipIsNotTheFilm()
    {
        QFETCH(QString, file);
        QFETCH(int, minutes);
        QFETCH(Films, films);
        QFETCH(int, matched);
        LengthCase t;
        writeFilm(t.media.path(), file, minutes);
        t.films("Heat", films);
        const QVariantMap c = t.run();
        QCOMPARE(c.value("section").toString(), matched ? QStringLiteral("movies") : QStringLiteral("other"));
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), matched);
        QCOMPARE(t.sql("SELECT meta_state FROM items").toInt(), matched ? 1 : 2);
        for (const auto &f : films)
            QVERIFY(t.tmdb.asks(QStringLiteral("/3/movie/%1").arg(f[0])) <= 1);
    }

    void lengthDoesNotOverrule()
    {
        {
            LengthCase t;
            writeFilm(t.media.path(), "Heat.mkv", 2);
            t.films("Heat", {{949, 1995, 170}});
            const auto identify = [](Library &lib) {
                lib.applyMatch("movie", lib.browse("all", "title").value(0).toMap().value("id").toInt(), 949);
            };
            QCOMPARE(t.run(identify).value("section").toString(), QStringLiteral("movies"));
            QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
            QCOMPARE(t.run().value("section").toString(), QStringLiteral("movies"));
        }
        {
            LengthCase t;
            writeFilm(t.media.path(), "Heat.mkv", 2);
            writeText(t.media.path(), "Heat.nfo", "<movie><title>Heat</title><year>1995</year></movie>");
            t.films("Heat", {{949, 1995, 170}});
            t.run();
            QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
        }
        {
            LengthCase t;
            write(t.media.path(), "Heat.mkv", 'a');
            t.films("Heat", {{949, 1995, 170}});
            t.run();
            QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
        }
    }

    void olderMatchesAreChecked()
    {
        LengthCase t;
        QTemporaryDir away;
        writeFilm(t.media.path(), "Heat.mkv", 2);
        t.films("Heat", {{949, 1995, 0}});
        t.run();
        t.films("Heat", {{949, 1995, 170}});
        t.sql("UPDATE items SET runtime=170, length_check=0, watched=1, favorite=1, poster_path='/p.jpg'");

        move(t.media.path(), "Heat.mkv", away.filePath("Heat.mkv"));
        t.run();
        QCOMPARE(t.sql("SELECT missing FROM items").toInt(), 1);
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);

        QVERIFY(QFile::rename(away.filePath("Heat.mkv"), t.media.filePath("Heat.mkv")));
        const QVariantMap c = t.run();
        QCOMPARE(c.value("section").toString(), QStringLiteral("other"));
        QVERIFY(c.value("watched").toBool());
        QVERIFY(c.value("favorite").toBool());
        QCOMPARE(c.value("poster").toString(), QString());
    }

    void olderRightMatchIsLeftAlone()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 165);
        t.films("Heat", {{949, 1995, 170}});
        t.run();
        t.sql("UPDATE items SET length_check=0");
        t.tmdb.asked.clear();
        t.run();
        QCOMPARE(t.tmdb.asks("/3/search/movie"), 0);
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
        QCOMPARE(t.sql("SELECT length_check FROM items").toInt(), 1);
    }

    void grownFileIsLookedUpAgain()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 20);
        t.films("Heat", {{949, 1995, 170}});
        QCOMPARE(t.run().value("section").toString(), QStringLiteral("other"));
        writeFilm(t.media.path(), "Heat.mkv", 165);
        QCOMPARE(t.run().value("section").toString(), QStringLiteral("movies"));
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
    }

    void lateAnswerLeavesTheUsersChoice_data()
    {
        QTest::addColumn<int>("minutes");
        QTest::addColumn<int>("chosen");
        QTest::newRow("identified, the late film fits") << 165 << 7;
        QTest::newRow("identified, the late film is turned down") << 2 << 7;
        QTest::newRow("plain video, the late film fits") << 165 << 0;
    }

    void lateAnswerLeavesTheUsersChoice()
    {
        QFETCH(int, minutes);
        QFETCH(int, chosen);
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", minutes);
        t.films("Heat", {{949, 1995, 170}});
        t.tmdb.found.insert("/3/movie/7", R"({"id":7,"title":"Chosen","runtime":90,"poster_path":"/chosen.jpg"})");
        t.run(
            [&](Library &lib) {
                const int id = lib.browse("all", "title").value(0).toMap().value("id").toInt();
                if (!chosen) {
                    lib.unmatchMovie(id);
                    return;
                }
                lib.applyMatch("movie", id, chosen);
                QTRY_COMPARE(t.tmdb.asks("/3/movie/7"), 1);
                QTest::qWait(100);
            },
            "/3/movie/949");
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), chosen);
        QCOMPARE(t.sql("SELECT meta_state FROM items").toInt(), 1);
        QCOMPARE(t.sql("SELECT title FROM items").toString(), chosen ? QStringLiteral("Chosen") : QStringLiteral("Heat"));
        QCOMPARE(t.sql("SELECT poster_path FROM items").toString(), chosen ? QStringLiteral("/chosen.jpg") : QString());
    }

    void driveGoesBetweenTwoFilms()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 30);
        t.films("Heat", {{62214, 2012, 87}, {32085, 1984, 29}});
        t.run([&](Library &) { QVERIFY(QFile::remove(t.media.filePath("Heat.mkv"))); }, "/3/movie/32085");
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 32085);
    }

    void lengthsWaitForPlayback()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 165);
        t.films("Heat", {{949, 1995, 170}});
        t.run(
            [&](Library &lib) {
                lib.setPlaying(true);
                t.tmdb.hold.clear();
                t.tmdb.release();
                QTest::qWait(300);
                QVERIFY(!lib.status().isEmpty());
                lib.setPlaying(false);
            },
            "/3/movie/949");
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
    }

    void renamedClipIsLookedUpAgain()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 600); // long enough for a content hash
        t.films("Heat", {{949, 1995, 1300}});
        QCOMPARE(t.run().value("section").toString(), QStringLiteral("other"));
        const int id = t.sql("SELECT id FROM items").toInt();
        t.sql("UPDATE items SET fhash='" + FileHash::of(t.media.filePath("Heat.mkv")) + "'");
        t.films("Heat", {{5, 2001, 600}});
        move(t.media.path(), "Heat.mkv", "Heat.2001.mkv");
        t.run();
        QCOMPARE(t.sql("SELECT id FROM items WHERE missing=0").toInt(), id);
        QCOMPARE(t.sql("SELECT tmdb_id FROM items WHERE missing=0").toInt(), 5);
    }

    void shortTitleTakesTheOnlyFit()
    {
        const auto film = [](int id, const char *title, const char *date) {
            return QJsonObject{{"id", id}, {"title", title}, {"original_title", title}, {"release_date", date}};
        };
        const QJsonObject borat = film(1, "Borat: Cultural Learnings of America", "2006-11-01");
        const QJsonObject later = film(2, "Borat: Subsequent Moviefilm", "2020-10-23");
        const QJsonObject making = film(3, "Borat: The Making Of", "2006-12-01");
        const auto best = [](const QJsonArray &results, int year, const QSet<int> &skip = {}) {
            const auto [match, sure] = LibraryInternal::bestMatch(results, "Borat", year, false, skip);
            return sure >= MatchScore::kAccept ? match.value("id").toInt() : 0;
        };
        QCOMPARE(best({later, borat}, 2006), 1);
        QCOMPARE(best({later, borat}, 2005), 0);
        QCOMPARE(best({later, borat}, 0), 0);
        QCOMPARE(best({borat, making}, 2006), 0);
        QCOMPARE(best({borat, making}, 2006, {3}), 1);
        QCOMPARE(best({borat, film(4, "Borat", "2006-01-01")}, 2006), 4);
    }
};

QTEST_GUILESS_MAIN(TstLibraryLengths)
#include "tst_librarylengths.moc"
