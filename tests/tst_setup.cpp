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

    void doneStaysDone()
    {
        AppSettings s;
        s.setSetupDone(true);
        QVERIFY(!s.shouldRunSetup());
    }
};

QTEST_GUILESS_MAIN(TstSetup)
#include "tst_setup.moc"
