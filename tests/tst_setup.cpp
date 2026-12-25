#include <QFile>
#include <QMetaProperty>
#include <QRegularExpression>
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
        qunsetenv("VAATA_TMDB_KEY");
    }
    void cleanup() { qunsetenv("VAATA_TMDB_KEY"); }

    // The file holds a password and keys.
    void onlyTheOwnerReadsTheSettings()
    {
        const QString file = QSettings().fileName();
        const auto others = QFile::ReadGroup | QFile::WriteGroup | QFile::ReadOther | QFile::WriteOther;
        for (const bool there : {false, true}) {
            QFile::remove(file);
            if (there) { // as versions before this left it
                QFile f(file);
                QVERIFY(f.open(QIODevice::WriteOnly));
                QVERIFY(f.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup | QFile::ReadOther));
            }
            AppSettings s;
            QVERIFY(!(QFile::permissions(file) & others));
            s.setOsPassword("pass");
            QSettings().sync(); // the file is written again
            QFile f(file);
            QVERIFY(f.open(QIODevice::ReadOnly));
            QVERIFY(f.readAll().contains("pass"));
            QVERIFY(!(QFile::permissions(file) & others));
        }
    }

    // A setting that looks like a secret by its name must be listed as one, or it would show in a problem report.
    void everySecretIsListed()
    {
        static const QRegularExpression secret(QStringLiteral("(Key|User|Password|Token|Secret)$"));
        AppSettings s;
        QStringList given;
        for (int i = 0; i < s.metaObject()->propertyCount(); ++i) {
            const QMetaProperty p = s.metaObject()->property(i);
            if (!secret.match(QLatin1String(p.name())).hasMatch())
                continue;
            given.append(QStringLiteral("value of ") + QLatin1String(p.name()));
            QVERIFY(p.write(&s, given.last()));
        }
        QVERIFY(given.size() >= 4);
        const QStringList listed = s.secrets();
        for (const QString &v : std::as_const(given))
            QVERIFY2(listed.contains(v), qPrintable(v));
    }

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
        qputenv("VAATA_TMDB_KEY", "abc");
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
