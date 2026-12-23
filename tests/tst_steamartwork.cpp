#include <QFile>
#include <QSettings>
#include <QTemporaryDir>
#include <QTest>

#include "SteamArtwork.h"

// Artwork in Steam's folder follows the build, unless the user put their own there.
class TstSteamArtwork : public QObject {
    Q_OBJECT

    static QByteArray read(const QString &path)
    {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    }

    static void put(const QString &path, const QByteArray &bytes)
    {
        QFile f(path);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(bytes);
    }

private slots:
    void writesMissingThenUpdatesItsOwnFile()
    {
        QTemporaryDir tmp;
        QSettings s(tmp.path() + "/s.conf", QSettings::IniFormat);
        const QString dest = tmp.path() + "/1_hero.png";
        QVERIFY(SteamArtwork::syncFile(dest, "v1", s));
        QVERIFY(!SteamArtwork::syncFile(dest, "v1", s)); // already current
        QVERIFY(SteamArtwork::syncFile(dest, "v2", s)); // a new build
        QCOMPARE(read(dest), QByteArray("v2"));
    }

    void keepsAFileTheUserChanged()
    {
        QTemporaryDir tmp;
        QSettings s(tmp.path() + "/s.conf", QSettings::IniFormat);
        const QString dest = tmp.path() + "/1p.png";
        QVERIFY(SteamArtwork::syncFile(dest, "v1", s));
        put(dest, "mine");
        QVERIFY(!SteamArtwork::syncFile(dest, "v2", s));
        QCOMPARE(read(dest), QByteArray("mine"));
    }

    void keepsAnUnrecordedFile()
    {
        QTemporaryDir tmp;
        QSettings s(tmp.path() + "/s.conf", QSettings::IniFormat);
        const QString dest = tmp.path() + "/1.png";
        put(dest, "theirs");
        QVERIFY(!SteamArtwork::syncFile(dest, "v1", s));
        QCOMPARE(read(dest), QByteArray("theirs"));
    }
};

QTEST_GUILESS_MAIN(TstSteamArtwork)
#include "tst_steamartwork.moc"
