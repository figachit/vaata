#include <QSqlDatabase>
#include <QTemporaryDir>
#include <QTest>

#include "core/Database.h"

// Schema upgrades and the write counter the card caches rely on.
class TstDatabase : public QObject {
    Q_OBJECT
    static constexpr int kLatest = 11; // the last step(N) in Database::migrate()
    QTemporaryDir m_dir;

    QString path(const char *name) const { return m_dir.filePath(QLatin1String(name)); }

private slots:
    void cleanup()
    {
        // Each test's Database is gone by now; free its connection name.
        QSqlDatabase::removeDatabase(QStringLiteral("kinazala"));
    }

    void fresh()
    {
        Database db;
        QVERIFY(db.open(path("fresh.db")));
        QCOMPARE(db.scalar("PRAGMA user_version").toInt(), kLatest);
        // The last step's indexes are there.
        QCOMPARE(db.scalar("SELECT COUNT(*) FROM sqlite_master WHERE type='index' AND name='items_resume'").toInt(), 1);
    }

    void reopenKeepsData()
    {
        {
            Database db;
            QVERIFY(db.open(path("keep.db")));
            db.write("INSERT INTO seasons(show_id, season, title) VALUES(1, 1, 'One')");
        }
        QSqlDatabase::removeDatabase(QStringLiteral("kinazala"));
        Database db;
        QVERIFY(db.open(path("keep.db")));
        QCOMPARE(db.scalar("SELECT title FROM seasons WHERE show_id=1").toString(), QStringLiteral("One"));
    }

    void stepCutShortRunsAgain()
    {
        // A step whose columns were added but whose version wasn't saved (the
        // app stopped in between) runs again: "duplicate column" counts as done.
        {
            Database db;
            QVERIFY(db.open(path("redo.db")));
            db.exec("PRAGMA user_version = 8");
        }
        QSqlDatabase::removeDatabase(QStringLiteral("kinazala"));
        Database db;
        QVERIFY(db.open(path("redo.db")));
        QCOMPARE(db.scalar("PRAGMA user_version").toInt(), kLatest);
    }

    void writesCountOnlyChanges()
    {
        Database db;
        QVERIFY(db.open(path("writes.db")));
        const quint64 start = db.writes();
        db.write("UPDATE seasons SET title='x' WHERE show_id=42"); // no such row
        QCOMPARE(db.writes(), start);
        db.write("INSERT INTO seasons(show_id, season) VALUES(42, 1)");
        QCOMPARE(db.writes(), start + 1);
        db.writeQuiet("UPDATE seasons SET title='y' WHERE show_id=42"); // a column no cache reads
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
