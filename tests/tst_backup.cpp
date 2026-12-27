#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSettings>
#include <QSignalSpy>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

#include "core/AppSettings.h"
#include "core/Backup.h"
#include "core/Database.h"

class TstBackup : public QObject {
    Q_OBJECT

    struct Device {
        QString data, cache, conf;
        explicit Device(const QString &root)
            : data(root + "/data")
            , cache(root + "/cache")
            , conf(root + "/Vaata.conf")
        {
            QDir().mkpath(data);
        }
        void add(const QString &title, bool watched) const
        {
            Database db;
            QVERIFY(db.open(data + "/library.sqlite"));
            db.write("INSERT INTO items(path, kind, title, watched, poster) VALUES(?, 'movie', ?, ?, ?)",
                     {"/m/" + title, title, watched, cache + "/images/" + title + ".jpg"});
        }
        QStringList titles() const
        {
            Database db;
            QStringList out;
            if (db.open(data + "/library.sqlite"))
                for (const QVariant &r : db.rows("SELECT title, watched, poster FROM items ORDER BY title"))
                    out.append(r.toMap().value("title").toString() + '|' + r.toMap().value("watched").toString() + '|'
                               + r.toMap().value("poster").toString());
            return out;
        }
    };

    static void sql(const QString &file, const QString &statement)
    {
        {
            QSqlDatabase db = QSqlDatabase::addDatabase("QSQLITE", "raw");
            db.setDatabaseName(file);
            QVERIFY(db.open());
            QSqlQuery q(db);
            QVERIFY(q.exec(statement));
        }
        QSqlDatabase::removeDatabase("raw");
    }

private slots:
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }

    void theVersionIsTheLastStep()
    {
        const QTemporaryDir tmp;
        Database db;
        QVERIFY(db.open(tmp.filePath("l.sqlite")));
        QCOMPARE(db.scalar("PRAGMA user_version").toInt(), Database::kVersion);
    }

    void fromOneDeviceToAnother()
    {
        const QTemporaryDir tmp;
        const Device a(tmp.filePath("a")), b(tmp.filePath("b"));
        a.add("Heat", true);
        b.add("Mine", false);
        const QVariantMap grid{{"sort", "year"}, {"genres", QStringList{"Drama", "Crime"}}, {"reverse", true}};
        {
            QSettings s(a.conf, QSettings::IniFormat);
            s.setValue("subs/scale", 1.4);
            s.setValue("ui/sounds", false);
            s.setValue("ui/coverColumns", 7);
            s.setValue("ui/recentSearches", QStringList{"heat", "a, b"});
            s.setValue("grid/movies", grid);
            for (const QString &key : AppSettings::secretKeys())
                s.setValue(key, "sEcReT");
            QSettings mine(b.conf, QSettings::IniFormat);
            mine.setValue("opensubtitles/password", "my own");
            mine.setValue("ui/accent", "blue");
        }

        Backup from(a.data, a.cache, a.conf), to(b.data, b.cache, b.conf);
        QSignalSpy created(&from, &Backup::created), opened(&to, &Backup::opened), staged(&to, &Backup::staged);
        from.create(tmp.path());
        QTRY_COMPARE(created.size(), 1);
        QCOMPARE(created[0][1].toString(), QString());
        const QString file = created[0][0].toString();
        QCOMPARE(from.filesIn(tmp.path()).size(), 1);
        {
            QFile f(file);
            QVERIFY(f.open(QIODevice::ReadOnly));
            QVERIFY(!f.readAll().contains("sEcReT"));
        }

        to.open(file);
        QTRY_COMPARE(opened.size(), 1);
        const QVariantMap info = opened[0][0].toMap();
        QCOMPARE(info.value("error").toString(), QString());
        QCOMPARE(info.value("titles").toInt(), 1);
        QVERIFY(info.value("madeAt").toLongLong() > 0);
        to.restore();
        QTRY_COMPARE(staged.size(), 1);
        QCOMPARE(staged[0][0].toString(), QString());
        QCOMPARE(b.titles(), QStringList{"Mine|0|" + b.cache + "/images/Mine.jpg"});

        QVERIFY(Backup::applyStaged(b.data, b.cache, b.conf));
        QCOMPARE(b.titles(), QStringList{"Heat|1|" + b.cache + "/images/Heat.jpg"});
        QVERIFY(!Backup::applyStaged(b.data, b.cache, b.conf));
        {
            const QSettings s(b.conf, QSettings::IniFormat);
            QCOMPARE(s.value("subs/scale").toDouble(), 1.4);
            QCOMPARE(s.value("ui/sounds").toBool(), false);
            QCOMPARE(s.value("ui/coverColumns").toInt(), 7);
            QCOMPARE(s.value("ui/recentSearches").toStringList(), QStringList({"heat", "a, b"}));
            const QVariantMap g = s.value("grid/movies").toMap();
            QCOMPARE(g.value("genres").toStringList(), QStringList({"Drama", "Crime"}));
            QCOMPARE(g.value("reverse").toBool(), true);
            QCOMPARE(s.value("opensubtitles/password").toString(), "my own");
            QVERIFY(!s.contains("ui/accent"));
        }

        QCOMPARE(Backup::check(b.data + "/before-restore.vaata").titles, 1);
        QCOMPARE(Backup::write(b.data + "/library.sqlite", {}, b.cache, tmp.filePath("again.vaata")), QString());
    }

    void ownCoversComeAlong()
    {
        const QTemporaryDir tmp;
        const Device a(tmp.filePath("a")), b(tmp.filePath("b"));
        a.add("Heat", true);
        QDir().mkpath(a.data + "/artwork");
        QDir().mkpath(b.data + "/artwork");
        const auto put = [](const QString &file) {
            QFile f(file);
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write("jpeg");
        };
        put(a.data + "/artwork/items-1-poster-5.jpg");
        put(b.data + "/artwork/items-1-poster-9.jpg");
        sql(a.data + "/library.sqlite", "UPDATE items SET poster='" + a.data + "/artwork/items-1-poster-5.jpg'");
        const QString file = tmp.filePath("own.vaata");
        QCOMPARE(Backup::write(a.data + "/library.sqlite", {}, a.cache, file), QString());
        QVERIFY(QFile::copy(file, b.data + "/restore.sqlite"));
        QVERIFY(Backup::applyStaged(b.data, b.cache, b.conf));
        QCOMPARE(b.titles(), QStringList{"Heat|1|" + b.data + "/artwork/items-1-poster-5.jpg"});
        QFile cover(b.data + "/artwork/items-1-poster-5.jpg");
        QVERIFY(cover.open(QIODevice::ReadOnly));
        QCOMPARE(cover.readAll(), QByteArray("jpeg"));
        QVERIFY(!QFileInfo::exists(b.data + "/artwork/items-1-poster-9.jpg"));
    }

    void cutOffHalfway()
    {
        const QTemporaryDir tmp;
        const Device a(tmp.filePath("a")), b(tmp.filePath("b"));
        a.add("Heat", true);
        b.add("Mine", false);
        QCOMPARE(Backup::write(a.data + "/library.sqlite", {}, a.cache, b.data + "/restore.sqlite"), QString());
        sql(b.data + "/restore.sqlite", "DROP TABLE vaata_backup");
        QFile wal(b.data + "/library.sqlite-wal");
        QVERIFY(wal.open(QIODevice::WriteOnly));
        wal.write("old");
        wal.close();
        QVERIFY(Backup::applyStaged(b.data, a.cache, b.conf));
        QVERIFY(!wal.exists());
        QCOMPARE(b.titles().size(), 1);
        QVERIFY(b.titles().first().startsWith("Heat"));
    }

    void notRestored()
    {
        const QTemporaryDir tmp;
        const Device a(tmp.filePath("a"));
        a.add("Heat", true);
        const QString file = tmp.filePath("b.vaata");
        QCOMPARE(Backup::write(a.data + "/library.sqlite", {}, a.cache, file), QString());
        Backup b(a.data, a.cache, a.conf);
        QSignalSpy opened(&b, &Backup::opened);
        b.open(file);
        QTRY_COMPARE(opened.size(), 1);
        QVERIFY(QFile::exists(a.data + "/restore.part"));
        QVERIFY(!Backup::applyStaged(a.data, a.cache, a.conf));
        QVERIFY(!QFile::exists(a.data + "/restore.part"));
        QCOMPARE(a.titles().size(), 1);
    }

    void refusesOtherFiles_data()
    {
        QTest::addColumn<QString>("change");
        QTest::newRow("newer") << "PRAGMA user_version = 999";
        QTest::newRow("trigger") << "CREATE TRIGGER t AFTER INSERT ON items BEGIN DELETE FROM items; END";
        QTest::newRow("no items") << "DROP TABLE items";
        QTest::newRow("not ours") << "DROP TABLE vaata_backup";
        QTest::newRow("cut short") << "";
        QTest::newRow("text") << "text";
        QTest::newRow("damaged") << "damaged";
    }
    void refusesOtherFiles()
    {
        QFETCH(QString, change);
        const QTemporaryDir tmp;
        const Device a(tmp.filePath("a"));
        a.add("Heat", true);
        const QString file = tmp.filePath("b.vaata");
        QCOMPARE(Backup::write(a.data + "/library.sqlite", {}, a.cache, file), QString());
        QCOMPARE(Backup::check(file).error, QString());
        if (change.isEmpty()) {
            QVERIFY(QFile::resize(file, QFileInfo(file).size() / 2));
        } else if (change == "text") {
            QFile f(file);
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write("hello");
            f.close();
        } else if (change == "damaged") {
            sql(file, "CREATE TABLE big AS SELECT zeroblob(100000) AS b");
            QFile f(file);
            QVERIFY(f.open(QIODevice::ReadWrite));
            QVERIFY(f.seek(f.size() - 50000));
            f.write(QByteArray(8192, '\xff'));
            f.close();
        } else {
            sql(file, change);
        }
        QVERIFY(!Backup::check(file).error.isEmpty());

        Backup b(a.data, a.cache, a.conf);
        QSignalSpy opened(&b, &Backup::opened);
        b.open(file);
        QTRY_COMPARE(opened.size(), 1);
        QVERIFY(!opened[0][0].toMap().value("error").toString().isEmpty());
        QVERIFY(!QFile::exists(a.data + "/restore.part"));
    }

    void saysWhenItCannotSave()
    {
        const QTemporaryDir tmp;
        const Device a(tmp.filePath("a"));
        a.add("Heat", true);
        QVERIFY(!Backup::write(a.data + "/library.sqlite", {}, a.cache, tmp.filePath("gone/b.vaata")).isEmpty());
        QVERIFY(!QFile::exists(a.cache + "/backup.part"));
    }
};

QTEST_GUILESS_MAIN(TstBackup)
#include "tst_backup.moc"
