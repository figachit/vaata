#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

#include "core/Database.h"
#include "core/LegacyMigration.h"

// The first run of the renamed app takes over the old app's library, settings and pictures.
class TstLegacyMigration : public QObject {
    Q_OBJECT

    static void put(const QString &path, const QByteArray &bytes)
    {
        QVERIFY(QDir().mkpath(QFileInfo(path).path()));
        QFile f(path);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(bytes);
    }

private slots:
    void copiesLibrarySettingsAndPictures()
    {
        QTemporaryDir tmp;
        const QString old = tmp.path() + "/old", data = tmp.path() + "/new/data", cache = tmp.path() + "/new/cache";
        const QString settings = tmp.path() + "/new/config/Vaata.conf";
        const QString oldCache = old + "/cache/kinazala/Kinazala";
        put(oldCache + "/images/w342_a.jpg", "picture");
        put(old + "/config/kinazala/Kinazala.conf", "[General]\ntmdbKey=abc\n");
        {
            Database db;
            QVERIFY(QDir().mkpath(old + "/data/kinazala/Kinazala"));
            QVERIFY(db.open(old + "/data/kinazala/Kinazala/library.sqlite"));
            db.write("INSERT INTO items(path, kind, title, poster) VALUES('/m/a.mkv', 'movie', 'A', ?)",
                     {oldCache + "/images/w342_a.jpg"});
            db.write("INSERT INTO items(path, kind, title, poster) VALUES('/m/b.mkv', 'movie', 'B', '/home/me/own.jpg')");
        }

        QVERIFY(LegacyMigration::run(old, data, cache, settings));

        QVERIFY(QFile::exists(cache + "/images/w342_a.jpg"));
        QVERIFY(QFile::exists(settings));
        QVERIFY(!QDir(data + "/.migrating").exists());
        Database db;
        QVERIFY(db.open(data + "/library.sqlite"));
        QCOMPARE(db.scalar("SELECT poster FROM items WHERE title='A'").toString(), cache + "/images/w342_a.jpg");
        QCOMPARE(db.scalar("SELECT poster FROM items WHERE title='B'").toString(),
                 QStringLiteral("/home/me/own.jpg")); // not ours
        QVERIFY(QFile::exists(old + "/data/kinazala/Kinazala/library.sqlite")); // the old folder stays as it was
    }

    void doesNothingTwiceOrWithoutAnOldApp()
    {
        QTemporaryDir tmp;
        const QString old = tmp.path() + "/old", data = tmp.path() + "/new/data";
        QVERIFY(!LegacyMigration::run(old, data, tmp.path() + "/c", tmp.path() + "/s.conf")); // no old app
        put(old + "/data/kinazala/Kinazala/library.sqlite", "x");
        put(data + "/library.sqlite", "mine"); // a library already here
        QVERIFY(!LegacyMigration::run(old, data, tmp.path() + "/c", tmp.path() + "/s.conf"));
        QFile f(data + "/library.sqlite");
        QVERIFY(f.open(QIODevice::ReadOnly));
        QCOMPARE(f.readAll(), QByteArray("mine"));
    }
};

QTEST_GUILESS_MAIN(TstLegacyMigration)
#include "tst_legacymigration.moc"
