#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

#include "core/AppSettings.h"
#include "core/Library.h"

// Watch state follows files that move, and stays while a drive is away.
namespace {
void write(const QString &root, const QString &rel, char fill)
{
    const QString path = QDir(root).filePath(rel);
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.write(QByteArray(300 * 1024, fill));
}

void move(const QString &root, const QString &from, const QString &to)
{
    const QString dst = QDir(root).filePath(to);
    QDir().mkpath(QFileInfo(dst).absolutePath());
    QVERIFY(QDir().rename(QDir(root).filePath(from), dst));
}

void scan(Library &lib)
{
    QSignalSpy spy(&lib, &Library::scanningChanged);
    lib.rescan();
    QVERIFY(spy.wait(10000));
    if (lib.scanning())
        QVERIFY(spy.wait(10000));
}

QVariantMap card(Library &lib, const QString &title)
{
    for (const QVariant &v : lib.browse("all", "title", false))
        if (v.toMap().value("title").toString() == title)
            return v.toMap();
    return {};
}
} // namespace

class TstLibrary : public QObject {
    Q_OBJECT
private slots:
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }

    void movedFilesKeepState()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat (1995)/Heat.1995.mkv", 'a');
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'b');
        write(r, "Lost/Season 1/Lost.S01E02.mkv", 'c');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const QVariantMap heat = card(lib, "Heat");
        const QVariantMap lost = card(lib, "Lost");
        QVERIFY(!heat.isEmpty());
        QVERIFY(!lost.isEmpty());
        lib.setWatched("movie", heat.value("id").toInt(), true);
        lib.toggleFavorite("show", lost.value("id").toInt());
        const int ep1 = lib.details("show", lost.value("id").toInt())
                            .value("seasons").toList().value(0).toMap().value("episodes").toList().value(0).toMap().value("id").toInt();
        lib.saveProgress(ep1, 600, 2400);

        // Movie moved to another folder; show folder renamed.
        move(r, "Heat (1995)/Heat.1995.mkv", "Films/Heat (1995)/Heat.1995.mkv");
        QVERIFY(QDir(r).rename("Lost", "Lost (2004)"));
        scan(lib);

        const QVariantMap heat2 = card(lib, "Heat");
        QCOMPARE(heat2.value("id").toInt(), heat.value("id").toInt());
        QVERIFY(heat2.value("watched").toBool());
        const QVariantMap lost2 = card(lib, "Lost");
        QCOMPARE(lost2.value("id").toInt(), lost.value("id").toInt());
        QVERIFY(lost2.value("favorite").toBool());
        QCOMPARE(lib.playInfo(ep1).value("position").toDouble(), 600.0);
        QCOMPARE(lib.browse("all", "title", false).size(), 2);
    }

    void unpluggedDriveHidesAndRestores()
    {
        QTemporaryDir data, media;
        const QString r = media.path() + "/drive";
        AppSettings settings;
        settings.setRoots({});
        write(r, "Alien.1979.mkv", 'd');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int id = card(lib, "Alien").value("id").toInt();
        QVERIFY(id > 0);
        lib.setWatched("movie", id, true);

        QVERIFY(QDir().rename(r, media.path() + "/away"));
        scan(lib);
        QVERIFY(card(lib, "Alien").isEmpty());

        QVERIFY(QDir().rename(media.path() + "/away", r));
        scan(lib);
        const QVariantMap back = card(lib, "Alien");
        QCOMPARE(back.value("id").toInt(), id);
        QVERIFY(back.value("watched").toBool());
    }
};

QTEST_GUILESS_MAIN(TstLibrary)
#include "tst_library.moc"
