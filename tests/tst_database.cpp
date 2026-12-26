#include <QSqlDatabase>
#include <QTemporaryDir>
#include <QTest>

#include "core/Database.h"

class TstDatabase : public QObject {
    Q_OBJECT
    static constexpr int kLatest = 17; // the last step(N) in Database::migrate()
    QTemporaryDir m_dir;

    QString path(const char *name) const { return m_dir.filePath(QLatin1String(name)); }

private slots:
    void cleanup()
    {
        // The test's Database is gone: free its connection name.
        QSqlDatabase::removeDatabase(QStringLiteral("vaata"));
    }

    void fresh()
    {
        Database db;
        QVERIFY(db.open(path("fresh.db")));
        QCOMPARE(db.scalar("PRAGMA user_version").toInt(), kLatest);
        QCOMPARE(db.scalar("SELECT COUNT(*) FROM sqlite_master WHERE type='index' AND name='items_resume'").toInt(), 1);
    }

    void reopenKeepsData()
    {
        {
            Database db;
            QVERIFY(db.open(path("keep.db")));
            db.write("INSERT INTO seasons(show_id, season, title) VALUES(1, 1, 'One')");
        }
        QSqlDatabase::removeDatabase(QStringLiteral("vaata"));
        Database db;
        QVERIFY(db.open(path("keep.db")));
        QCOMPARE(db.scalar("SELECT title FROM seasons WHERE show_id=1").toString(), QStringLiteral("One"));
    }

    void stepCutShortRunsAgain()
    {
        // The app stopped before the version was saved.
        {
            Database db;
            QVERIFY(db.open(path("redo.db")));
            db.exec("PRAGMA user_version = 8");
        }
        QSqlDatabase::removeDatabase(QStringLiteral("vaata"));
        Database db;
        QVERIFY(db.open(path("redo.db")));
        QCOMPARE(db.scalar("PRAGMA user_version").toInt(), kLatest);
    }

    void versionsStepKeepsTheLibrary()
    {
        {
            Database db;
            QVERIFY(db.open(path("v15.db")));
            db.write("INSERT INTO items(path, kind, watched, position) VALUES('/a.mkv', 'movie', 1, 42)");
            for (const char *column : {"video_width", "video_height", "hdr", "bitrate", "quality_checked"})
                db.exec(QStringLiteral("ALTER TABLE items DROP COLUMN %1").arg(QLatin1String(column)));
            db.exec("PRAGMA user_version = 15");
        }
        QSqlDatabase::removeDatabase(QStringLiteral("vaata"));
        Database db;
        QVERIFY(db.open(path("v15.db")));
        QCOMPARE(db.scalar("PRAGMA user_version").toInt(), kLatest);
        QCOMPARE(db.scalar("SELECT position FROM items WHERE watched=1 AND quality_checked=0 AND video_width=0").toInt(), 42);
    }

    void titlesWithoutATrailerAreAskedAgain()
    {
        {
            Database db;
            QVERIFY(db.open(path("v16.db")));
            db.write(
                "INSERT INTO items(path, kind, tmdb_id, extras, trailer, watched) VALUES('/none.mkv', 'movie', 1, 2, NULL, 1)");
            db.write(
                "INSERT INTO items(path, kind, tmdb_id, extras, trailer, watched) VALUES('/has.mkv', 'movie', 2, 2, 'abc', 1)");
            db.exec("PRAGMA user_version = 16");
        }
        QSqlDatabase::removeDatabase(QStringLiteral("vaata"));
        Database db;
        QVERIFY(db.open(path("v16.db")));
        QCOMPARE(db.scalar("SELECT extras FROM items WHERE path='/none.mkv'").toInt(), 0);
        QCOMPARE(db.scalar("SELECT extras FROM items WHERE path='/has.mkv'").toInt(), 2);
        QCOMPARE(db.scalar("SELECT COUNT(*) FROM items WHERE watched=1").toInt(), 2);
    }

    void writesCountOnlyChanges()
    {
        Database db;
        QVERIFY(db.open(path("writes.db")));
        const quint64 start = db.writes();
        db.write("UPDATE seasons SET title='x' WHERE show_id=42");
        QCOMPARE(db.writes(), start);
        db.write("INSERT INTO seasons(show_id, season) VALUES(42, 1)");
        QCOMPARE(db.writes(), start + 1);
        db.writeQuiet("UPDATE seasons SET title='y' WHERE show_id=42");
        QCOMPARE(db.writes(), start + 1);
        QCOMPARE(db.scalar("SELECT title FROM seasons WHERE show_id=42").toString(), QStringLiteral("y"));
    }

    void transactionCommits()
    {
        Database db;
        QVERIFY(db.open(path("commit.db")));
        QVERIFY(db.transaction());
        db.write("INSERT INTO seasons(show_id, season) VALUES(7, 1)");
        QVERIFY(db.commit());
        QCOMPARE(db.scalar("SELECT COUNT(*) FROM seasons WHERE show_id=7").toInt(), 1);
    }
};

QTEST_GUILESS_MAIN(TstDatabase)
#include "tst_database.moc"
