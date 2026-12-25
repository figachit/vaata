#include <QFile>
#include <QTemporaryDir>
#include <QTest>
#include <QtEndian>

#include "core/FrameGrabber.h"
#include "core/MediaProbe.h"

// What the File info dialog shows, read by FFmpeg from a file made here: one
// second of silent stereo WAV, so no sample media is needed.
class TstMediaProbe : public QObject {
    Q_OBJECT

    QTemporaryDir m_dir;

    QString write(const QString &name, const QByteArray &data)
    {
        const QString path = m_dir.filePath(name);
        QFile f(path);
        if (!f.open(QIODevice::WriteOnly) || f.write(data) != data.size())
            qFatal("can't write %s", qPrintable(path));
        return path;
    }

    // 16-bit PCM, 8 kHz, stereo, `seconds` long.
    static QByteArray wav(int seconds)
    {
        const quint32 rate = 8000, channels = 2, bytes = rate * channels * 2 * seconds;
        auto le32 = [](quint32 v) {
            char b[4];
            qToLittleEndian(v, b);
            return QByteArray(b, 4);
        };
        auto le16 = [](quint16 v) {
            char b[2];
            qToLittleEndian(v, b);
            return QByteArray(b, 2);
        };
        return "RIFF" + le32(36 + bytes) + "WAVEfmt " + le32(16) + le16(1) + le16(channels) + le32(rate)
            + le32(rate * channels * 2) + le16(channels * 2) + le16(16) + "data" + le32(bytes) + QByteArray(int(bytes), '\0');
    }

private slots:
    void readsAnAudioFile()
    {
        const QString path = write("one.wav", wav(1));
        const QVariantMap m = MediaProbe::probe(path);
        QCOMPARE(m.value("path").toString(), path);
        QCOMPARE(m.value("size").toLongLong(), QFileInfo(path).size());
        QVERIFY(m.value("container").toString().contains("WAV"));
        QVERIFY(qAbs(m.value("duration").toDouble() - 1.0) < 0.05);
        QVERIFY(qAbs(m.value("bitrate").toDouble() - 256000) < 2560); // within 1%: FFmpeg counts the header too
        QVERIFY(m.value("video").toList().isEmpty());
        QVERIFY(m.value("subtitles").toList().isEmpty());
        const QVariantList audio = m.value("audio").toList();
        QCOMPARE(audio.size(), 1);
        QCOMPARE(audio.first().toMap().value("channels").toString(), QStringLiteral("Stereo"));
        QVERIFY(!audio.first().toMap().value("codec").toString().isEmpty());
    }

    // Interlaced video holds two moments in alternate lines, here one white and one black. A still shows one of them, not a
    // comb of both; video that isn't interlaced keeps every line.
    void stillOfInterlacedVideo_data()
    {
        QTest::addColumn<QByteArray>("scan");
        QTest::addColumn<bool>("oneField");
        QTest::newRow("interlaced") << QByteArray("It") << true;
        QTest::newRow("progressive") << QByteArray("Ip") << false;
    }
    void stillOfInterlacedVideo()
    {
        QFETCH(QByteArray, scan);
        QFETCH(bool, oneField);
        const int w = 64, h = 64;
        QByteArray frame = "FRAME\n";
        for (int y = 0; y < h; ++y)
            frame += QByteArray(w, char(y % 2 ? 16 : 235));
        frame += QByteArray(w * h / 2, char(128)); // no color
        const QString path = write("film.y4m", "YUV4MPEG2 W64 H64 F1:1 " + scan + " A1:1 C420jpeg\n" + frame.repeated(20));
        const QString still = m_dir.filePath("still.jpg");
        QVERIFY(FrameGrabber::grabAt(path, still, 0, w));
        const QImage img(still);
        QCOMPARE(img.size(), QSize(w, h));
        int darkest = 255;
        for (int y = 8; y < h - 8; ++y)
            darkest = qMin(darkest, qGray(img.pixel(w / 2, y)));
        QVERIFY2(oneField ? darkest > 200 : darkest < 60, qPrintable(QString::number(darkest)));
    }

    void unreadableFilesGiveOnlyPathAndSize()
    {
        const QString text = write("notes.txt", "this is not media, only text\n");
        const QVariantMap t = MediaProbe::probe(text);
        QCOMPARE(t.value("path").toString(), text);
        QVERIFY(t.value("size").toLongLong() > 0);
        QVERIFY(!t.contains("container"));
        QVERIFY(!t.contains("audio"));

        const QVariantMap none = MediaProbe::probe(m_dir.filePath("missing.mkv"));
        QCOMPARE(none.value("size").toLongLong(), qint64(0));
        QVERIFY(!none.contains("container"));
    }

    void durationAlone()
    {
        QVERIFY(qAbs(MediaProbe::duration(write("length.wav", wav(1))) - 1.0) < 0.05);
        QCOMPARE(MediaProbe::duration(write("text.mkv", "this is not media, only text\n")), 0.0);
        QCOMPARE(MediaProbe::duration(m_dir.filePath("missing.mkv")), 0.0);
    }
};

QTEST_GUILESS_MAIN(TstMediaProbe)
#include "tst_mediaprobe.moc"
