#include <QSettings>
#include <QStandardPaths>
#include <QTest>

#include "core/AppSettings.h"

// When the first-run setup opens: only on an install that has no folder, no TMDB key and has not finished it before.
class TstSetup : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }
    void init()
    {
        QSettings().clear();
        qunsetenv("KINAZALA_TMDB_KEY");
    }
    void cleanup() { qunsetenv("KINAZALA_TMDB_KEY"); }

    void freshInstallRuns()
    {
        AppSettings s;
        QVERIFY(!s.setupDone());
        QVERIFY(s.shouldRunSetup());
        QVERIFY(!s.setupDone()); // asking does not finish it
    }

    void existingFolderSettlesDone()
    {
        AppSettings s;
        QVERIFY(s.addRoot("/tmp/films", "auto"));
        QVERIFY(!s.shouldRunSetup());
        QVERIFY(s.setupDone());
    }

    void existingKeySettlesDone()
    {
        AppSettings s;
        s.setTmdbKey("abc");
        QVERIFY(!s.shouldRunSetup());
        QVERIFY(s.setupDone());
    }

    void envKeyCounts()
    {
        qputenv("KINAZALA_TMDB_KEY", "abc");
        AppSettings s;
        QVERIFY(!s.shouldRunSetup());
    }

    // Grid options saved with one genre or decade (before they took several) read back as lists.
    void oldSingleFilterBecomesAList()
    {
        AppSettings s;
        s.setGridOptions("movies", {{"sort", "year"}, {"genre", "Drama"}, {"decade", 1990}});
        const QVariantMap o = s.gridOptions("movies");
        QCOMPARE(o.value("genres").toStringList(), QStringList{"Drama"});
        QCOMPARE(o.value("decades").toList(), QVariantList{1990});
        QVERIFY(!o.contains("genre"));
        QVERIFY(!o.contains("decade"));
        QCOMPARE(o.value("sort").toString(), QStringLiteral("year"));
        s.setGridOptions("shows", {{"genres", QStringList{"Comedy", "Crime"}}});
        QCOMPARE(s.gridOptions("shows").value("genres").toStringList(), (QStringList{"Comedy", "Crime"}));
    }

    void doneStaysDone()
    {
        AppSettings s;
        s.setSetupDone(true);
        QVERIFY(!s.shouldRunSetup());
    }
};

QTEST_GUILESS_MAIN(TstSetup)
#include "tst_setup.moc"
