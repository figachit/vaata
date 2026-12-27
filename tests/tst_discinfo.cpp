#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

#include "core/DiscInfo.h"

class TstDiscInfo : public QObject {
    Q_OBJECT

    static QString write(const QTemporaryDir &tmp, const QString &rel, const QByteArray &data)
    {
        const QString path = tmp.filePath(rel);
        QDir().mkpath(QFileInfo(path).absolutePath());
        QFile f(path);
        if (!f.open(QIODevice::WriteOnly) || f.write(data) != data.size())
            qFatal("can't write %s", qPrintable(path));
        return path;
    }

private slots:
    void fakeFilesBesideADiscAreFound()
    {
        QTemporaryDir dir;
        const QDir d(dir.path());
        const auto file = [&d](const QString &name, const QByteArray &content) {
            QFile f(d.filePath(name));
            if (f.open(QIODevice::WriteOnly))
                f.write(content);
        };
        const QByteArray srt = "1\n00:00:01,000 --> 00:00:02,000\nHello\n";
        const QByteArray list = "# mpv EDL v0\nhttp://127.0.0.1:1/a.ts,0,4\n";
        const DiscInfo::SideKinds kinds{{"Subs"}, {"srt", "idx", "sub"}, {"mka"}};
        const QString disc = d.filePath(QStringLiteral("Am\u00e9lie.iso"));
        QVERIFY(d.mkpath("Subs"));
        file(QStringLiteral("Am\u00e9lie.iso"), QByteArray(64, 0));
        file(QStringLiteral("Am\u00e9lie.en.srt"), srt);
        file(QStringLiteral("Subs/am\u00e9lie.de.SRT"), srt);
        file(QStringLiteral("Am\u00e9lie.nfo"), list);
        file("Other.srt", list);
        const DiscInfo::SideFiles good = DiscInfo::filesBeside(disc, kinds);
        QVERIFY(!good.refused);
        QCOMPARE(good.subtitles,
                 QStringList(
                     {d.filePath(QStringLiteral("Am\u00e9lie.en.srt")), d.filePath(QStringLiteral("Subs/am\u00e9lie.de.SRT"))}));

        for (const QString &fake :
             {QStringLiteral("Ame\u0301lie.fr.srt"), QStringLiteral("Am\u00e9lie.mka"), QStringLiteral("Subs/Am\u00e9lie.srt")}) {
            file(fake, list);
            const DiscInfo::SideFiles found = DiscInfo::filesBeside(disc, kinds);
            QVERIFY2(found.refused, qPrintable(fake));
            QCOMPARE(found.subtitles, good.subtitles);
            QVERIFY(found.audio.isEmpty());
            QVERIFY(QFile::remove(d.filePath(fake)));
        }
        QVERIFY(DiscInfo::isDisc(disc));
        QVERIFY(DiscInfo::isDisc(dir.path()));
        QVERIFY(!DiscInfo::isDisc(d.filePath("Other.srt")));
        QVERIFY(!DiscInfo::isDisc("edl:///m/a.iso"));
    }

    void onlyDiscsAndOurOwnListsOpenLinks()
    {
        QTemporaryDir dir;
        const auto file = [&dir](const char *name, const QByteArray &content) {
            QFile f(dir.filePath(QString::fromLatin1(name)));
            if (f.open(QIODevice::WriteOnly))
                f.write(content);
            return f.fileName();
        };
        QVERIFY(DiscInfo::mayOpenLinks("edl:///m/a.mkv;/m/b.mkv"));
        QVERIFY(DiscInfo::mayOpenLinks("https://example.org/trailer.m3u8"));
        QVERIFY(DiscInfo::mayOpenLinks(dir.path())); // a disc's folder
        QVERIFY(DiscInfo::mayOpenLinks(file("Disc.ISO", QByteArray(64, 0))));
        QVERIFY(!DiscInfo::mayOpenLinks(file("Fake.iso", "# mpv EDL v0\nhttp://a/b,0,4\n")));
        QVERIFY(!DiscInfo::mayOpenLinks(file("Film.mkv", QByteArray(64, 0))));
    }

    void labels_data()
    {
        QTest::addColumn<QString>("label");
        QTest::addColumn<QString>("title");
        QTest::newRow("disc number") << "CASINO_DISC1" << "CASINO";
        QTest::newRow("shape and disc") << "THE_MATRIX_16X9_D1" << "THE MATRIX";
        QTest::newRow("title with a number") << "OCEANS_11" << "OCEANS 11";
        QTest::newRow("DVD_VIDEO") << "DVD_VIDEO" << "";
        QTest::newRow("DISC2") << "DISC2" << "";
        QTest::newRow("volume id") << "LOGICAL_VOLUME_ID" << "";
        QTest::newRow("only a tail") << "NEW_DVD1" << "";
        QTest::newRow("empty") << "" << "";
    }
    void labels()
    {
        QFETCH(QString, label);
        QTEST(DiscInfo::titleFromLabel(label), "title");
    }

    void imageLabel()
    {
        QTemporaryDir tmp;
        QByteArray image(17 * 2048, '\0');
        image.replace(16 * 2048, 6,
                      QByteArray("\x01"
                                 "CD001"));
        image.replace(16 * 2048 + 40, 32, QByteArray("CASINO_DISC1").leftJustified(32, ' '));
        QCOMPARE(DiscInfo::title(write(tmp, "DISC1.iso", image)), QStringLiteral("CASINO"));
        QCOMPARE(DiscInfo::title(write(tmp, "short.iso", "CD001")), QString());
        QCOMPARE(DiscInfo::title(write(tmp, "zeros.iso", QByteArray(17 * 2048, '\0'))), QString());
        QCOMPARE(DiscInfo::title(write(tmp, "film.mkv", image)), QString());
        QCOMPARE(DiscInfo::title(tmp.filePath("missing.iso")), QString());
    }

    void blurayTitle()
    {
        QTemporaryDir tmp;
        write(tmp, "New Folder/BDMV/META/DL/bdmt_deu.xml", "<disclib><di:name xmlns:di='x'>Deutsch</di:name></disclib>");
        write(tmp, "New Folder/BDMV/META/DL/bdmt_eng.xml",
              "<disclib xmlns:di='x'><di:discinfo><di:title><di:name>Casino</di:name></di:title></di:discinfo></disclib>");
        QCOMPARE(DiscInfo::title(tmp.filePath("New Folder")), QStringLiteral("Casino"));
        write(tmp, "broken/BDMV/META/DL/bdmt_eng.xml", "<disclib><di:na");
        QCOMPARE(DiscInfo::title(tmp.filePath("broken")), QString());
    }

    void looseDvd()
    {
        QVERIFY(DiscInfo::isLooseDvd({"VIDEO_TS.VOB", "VTS_01_0.VOB", "VTS_01_1.VOB", "vts_01_2.vob"}));
        QVERIFY(!DiscInfo::isLooseDvd({"VTS_01_1.VOB", "Holiday.mkv"}));
        QVERIFY(!DiscInfo::isLooseDvd({"VIDEO_TS.VOB", "VTS_01_0.VOB"}));
        QVERIFY(!DiscInfo::isLooseDvd({}));
    }

    void whatToPlay()
    {
        QTemporaryDir tmp;
        const QString film = tmp.filePath("Casino (1995)");
        write(tmp, "Casino (1995)/VTS_01_0.VOB", QByteArray(900, 'm'));
        write(tmp, "Casino (1995)/VTS_01_1.VOB", QByteArray(100, 'x'));
        write(tmp, "Casino (1995)/VTS_02_2.VOB", QByteArray(200, 'b'));
        write(tmp, "Casino (1995)/VTS_02_1.VOB", QByteArray(300, 'a'));
        QCOMPARE(DiscInfo::playPath(film), "lavf://concat:" + film + "/VTS_02_1.VOB|" + film + "/VTS_02_2.VOB");
        write(tmp, "Casino (1995)/VIDEO_TS.IFO", "x");
        QCOMPARE(DiscInfo::playPath(film), film);

        write(tmp, "One/VIDEO_TS/VTS_01_1.VOB", "x");
        QCOMPARE(DiscInfo::playPath(tmp.filePath("One")), tmp.filePath("One/VIDEO_TS/VTS_01_1.VOB"));
        const QString file = write(tmp, "film.mkv", "x");
        QCOMPARE(DiscInfo::playPath(file), file);
        QCOMPARE(DiscInfo::playPath(tmp.filePath("gone")), tmp.filePath("gone"));
    }
};

QTEST_GUILESS_MAIN(TstDiscInfo)
#include "tst_discinfo.moc"
