#include <QElapsedTimer>
#include <QFile>
#include <QLockFile>
#include <QMetaProperty>
#include <QRegularExpression>
#include <QSettings>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTest>
#include <QThread>
#include <memory>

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
            {
                AppSettings s;
                QVERIFY(!(QFile::permissions(file) & others));
                s.setOsPassword("pass");
            }
            QFile f(file);
            QVERIFY(f.open(QIODevice::ReadOnly));
            QVERIFY(f.readAll().contains("pass"));
            QVERIFY(!(QFile::permissions(file) & others));
        }
    }

    void aSlowDiskHoldsNobodyUp()
    {
        const QString file = QSettings().fileName();
        QElapsedTimer t;
        {
            AppSettings s;
            QLockFile busy(file + ".lock");
            QVERIFY(busy.lock());
            const std::unique_ptr<QThread> disk(QThread::create([&busy]() {
                QThread::sleep(1);
                busy.unlock();
            }));
            disk->start();
            t.start();
            for (const char *k : {"movies", "other", "shows"}) {
                s.setHomeSection(k);
                QCoreApplication::processEvents();
                QCOMPARE(s.homeSection(), QLatin1String(k));
            }
            const qint64 took = t.elapsed();
            disk->wait();
            QVERIFY2(took < 500, qPrintable(QString::number(took) + " ms"));
        }
        QCOMPARE(QSettings().value("ui/homeSection").toString(), QStringLiteral("shows"));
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

    void removedFoldersLeaveTheFile()
    {
        {
            AppSettings s;
            for (const char *path : {"/m/a", "/m/b", "/m/c"})
                QVERIFY(s.addRoot(path, "auto"));
        }
        AppSettings().removeRoot(0);
        const QStringList keys = QSettings().allKeys().filter("library/roots");
        QCOMPARE(keys.size(), 5);
        QCOMPARE(AppSettings().roots().size(), 2);
        QSettings raw;
        QCOMPARE(raw.beginReadArray("library/roots"), 2);
        raw.setArrayIndex(1);
        QCOMPARE(raw.value("path").toString(), QStringLiteral("/m/c"));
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

    static QStringList ids(const QVariantList &tabs)
    {
        QStringList out;
        for (const QVariant &t : tabs)
            out.append(t.toMap().value("id").toString());
        return out;
    }
    static QVariantMap opts(const QVariantList &tabs, int i) { return tabs.value(i).toMap().value("opts").toMap(); }

    void everySectionStartsWithItsTabs()
    {
        const AppSettings s;
        QCOMPARE(ids(s.tabs("movies")), (QStringList{"all", "favorites", "unwatched", "short"}));
        QCOMPARE(ids(s.tabs("shows")), (QStringList{"all", "favorites", "unwatched"}));
        QCOMPARE(ids(s.tabs("other")), (QStringList{"all", "unwatched"}));
        QVERIFY(opts(s.tabs("movies"), 0).isEmpty());
        QCOMPARE(opts(s.tabs("movies"), 1), (QVariantMap{{"show", "favorites"}}));
        QCOMPARE(opts(s.tabs("movies"), 3), (QVariantMap{{"under", 90}}));
    }

    void changedTabsAreKept()
    {
        {
            AppSettings s;
            const QSignalSpy changed(&s, &AppSettings::tabsChanged);
            s.setTabs("movies",
                      {QVariantMap{{"id", "all"}, {"opts", QVariantMap{{"sort", "year"}}}},
                       QVariantMap{{"id", "t1"}, {"name", "Night"}, {"opts", QVariantMap{{"decades", QVariantList{1980}}}}}});
            QCOMPARE(changed.count(), 1);
        }
        const AppSettings s;
        QCOMPARE(ids(s.tabs("movies")), (QStringList{"all", "t1"}));
        QCOMPARE(opts(s.tabs("movies"), 0), (QVariantMap{{"sort", "year"}}));
        QCOMPARE(s.tabs("movies").value(1).toMap().value("name").toString(), QStringLiteral("Night"));
        QCOMPARE(opts(s.tabs("movies"), 1).value("decades").toList(), QVariantList{1980});
        QCOMPARE(ids(s.tabs("shows")).size(), 3);
    }

    void oldFiltersBecomeTabs_data()
    {
        QTest::addColumn<QVariantMap>("all");
        QTest::addColumn<QVariantMap>("movies");
        QTest::addColumn<QStringList>("inMovies");
        QTest::addColumn<QVariantMap>("order");
        QTest::addColumn<QVariantMap>("made");
        const QStringList start{"all", "favorites", "unwatched", "short"};
        const QStringList more = start + QStringList{"old-movies"};
        QTest::newRow("only an order") << QVariantMap{} << QVariantMap{{"sort", "year"}, {"reverse", true}} << start
                                       << QVariantMap{{"sort", "year"}, {"reverse", true}} << QVariantMap{};
        QTest::newRow("a filter with its order")
            << QVariantMap{} << QVariantMap{{"sort", "year"}, {"genres", QStringList{"Drama"}}} << more
            << QVariantMap{{"sort", "year"}} << QVariantMap{{"sort", "year"}, {"genres", QStringList{"Drama"}}};
        QTest::newRow("one genre and decade, as saved long ago")
            << QVariantMap{} << QVariantMap{{"genre", "Drama"}, {"decade", 1990}} << more << QVariantMap{}
            << QVariantMap{{"genres", QStringList{"Drama"}}, {"decades", QVariantList{1990}}};
        QTest::newRow("the same as a starting tab")
            << QVariantMap{} << QVariantMap{{"hideWatched", true}} << start << QVariantMap{} << QVariantMap{};
        QTest::newRow("on the old All") << QVariantMap{{"sort", "year"}, {"decades", QVariantList{1980}}} << QVariantMap{}
                                        << (start + QStringList{"old-all"}) << QVariantMap{}
                                        << QVariantMap{{"decades", QVariantList{1980}}};
        QTest::newRow("the same on both") << QVariantMap{{"show", "watched"}} << QVariantMap{{"show", "watched"}} << more
                                          << QVariantMap{} << QVariantMap{{"show", "watched"}};
    }
    void oldFiltersBecomeTabs()
    {
        QFETCH(const QVariantMap, all);
        QFETCH(const QVariantMap, movies);
        QFETCH(const QStringList, inMovies);
        QFETCH(const QVariantMap, order);
        QFETCH(const QVariantMap, made);
        QSettings().setValue("grid/all", all);
        QSettings().setValue("grid/movies", movies);
        const AppSettings s;
        const QVariantList tabs = s.tabs("movies");
        QCOMPARE(ids(tabs), inMovies);
        QCOMPARE(opts(tabs, 0), order);
        if (!made.isEmpty())
            QCOMPARE(opts(tabs, int(tabs.size()) - 1), made);
        QCOMPARE(ids(s.tabs("shows")).contains("old-all"), !all.isEmpty() && !all.contains("hideWatched"));
        QVERIFY(!ids(s.tabs("other")).contains("old-all"));
        QCOMPARE(QSettings().value("grid/movies").toMap(), movies);
    }

    void startsInTheOldCategory()
    {
        QSettings().setValue("ui/homeCategory", "shows");
        AppSettings s;
        QCOMPARE(s.homeSection(), QStringLiteral("shows"));
        s.setHomeSection("other");
        QCOMPARE(s.homeSection(), QStringLiteral("other"));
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
