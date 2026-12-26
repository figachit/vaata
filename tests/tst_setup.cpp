#include <QFile>
#include <QMetaProperty>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>
#include <QTest>

#include "core/AppSettings.h"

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

    void onlyTheOwnerReadsTheSettings()
    {
        const QString file = QSettings().fileName();
        const auto others = QFile::ReadGroup | QFile::WriteGroup | QFile::ReadOther | QFile::WriteOther;
        for (const bool there : {false, true}) {
            QFile::remove(file);
            if (there) {
                QFile f(file);
                QVERIFY(f.open(QIODevice::WriteOnly));
                QVERIFY(f.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup | QFile::ReadOther));
            }
            AppSettings s;
            QVERIFY(!(QFile::permissions(file) & others));
            s.setOsPassword("pass");
            QSettings().sync();
            QFile f(file);
            QVERIFY(f.open(QIODevice::ReadOnly));
            QVERIFY(f.readAll().contains("pass"));
            QVERIFY(!(QFile::permissions(file) & others));
        }
    }

    void foldersAreChangedAndRemoved()
    {
        AppSettings s;
        QVERIFY(s.addRoot("/m/a/", "auto"));
        QVERIFY(!s.addRoot("/m/a", "movies"));
        QVERIFY(s.addRoot("/m/b", "auto"));
        const auto folders = [&s]() {
            QStringList out;
            const QVariantList roots = s.roots();
            for (const QVariant &v : roots)
                out << v.toMap().value("path").toString() + ' ' + v.toMap().value("kind").toString();
            return out;
        };
        s.setRootKind(1, "shows");
        QCOMPARE(folders(), (QStringList{"/m/a auto", "/m/b shows"}));
        for (const int outside : {-1, 2}) {
            s.setRootKind(outside, "movies");
            s.removeRoot(outside);
        }
        QCOMPARE(folders(), (QStringList{"/m/a auto", "/m/b shows"}));
        s.removeRoot(1);
        QCOMPARE(folders(), QStringList{"/m/a auto"});
    }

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
        QVERIFY(!s.setupDone());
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
