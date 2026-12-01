#include <QFile>
#include <QPainter>
#include <QTemporaryDir>
#include <QTest>

#include "core/BlackBorders.h"

// Black borders inside a video, which Fill leaves out. The videos are made here (raw Y4M), so no sample media is needed.
class TstBlackBorders : public QObject {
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

    // 64x36, 10 frames a second; `picture` is bright, the rest black.
    static QByteArray y4m(int frames, const QRect &picture, const char *aspect = "1:1")
    {
        QByteArray out = QByteArray("YUV4MPEG2 W64 H36 F10:1 Ip A") + aspect + " C420jpeg\n";
        QByteArray luma(64 * 36, char(16));
        for (int y = picture.top(); y <= picture.bottom(); ++y)
            for (int x = picture.left(); x <= picture.right(); ++x)
                luma[y * 64 + x] = char(235);
        for (int i = 0; i < frames; ++i)
            out += "FRAME\n" + luma + QByteArray(2 * 32 * 18, char(128));
        return out;
    }

    static QImage frame(const QRect &picture)
    {
        QImage img(640, 360, QImage::Format_RGB888);
        img.fill(Qt::black);
        QPainter(&img).fillRect(picture, Qt::white);
        return img;
    }

private slots:
    void findsPictureInsideBorders() { QCOMPARE(BlackBorders::content(frame(QRect(80, 45, 480, 270))), QRect(80, 45, 480, 270)); }

    void darkFrameIsIgnored() { QVERIFY(BlackBorders::content(frame(QRect(300, 160, 40, 40))).isEmpty()); }

    void unionKeepsTheLargestPicture()
    {
        QCOMPARE(BlackBorders::crop({QRect(0, 46, 640, 268), QRect(0, 0, 640, 360)}, QSize(640, 360)), QString());
    }

    void cropForSideBorders()
    {
        QCOMPARE(BlackBorders::crop({QRect(80, 0, 480, 360)}, QSize(640, 360)), QStringLiteral("480x360+80+0"));
    }

    void thinBordersStay() { QCOMPARE(BlackBorders::crop({QRect(2, 0, 636, 360)}, QSize(640, 360)), QString()); }

    // Rounded outward to even numbers: nothing of the picture is lost.
    void oddEdgesRoundOutward()
    {
        QCOMPARE(BlackBorders::crop({QRect(81, 45, 479, 269)}, QSize(640, 360)), QStringLiteral("480x270+80+44"));
    }

    void noUsableFrameGivesNoCrop()
    {
        QCOMPARE(BlackBorders::crop({}, QSize(640, 360)), QString());
        QCOMPARE(BlackBorders::crop({QRect()}, QSize(640, 360)), QString());
        QCOMPARE(BlackBorders::detect(write("black.y4m", y4m(50, QRect()))), QString());
        QCOMPARE(BlackBorders::detect(write("one.y4m", y4m(1, QRect()))), QString());
    }

    void detectReadsAVideo()
    {
        QCOMPARE(BlackBorders::detect(write("bars.y4m", y4m(50, QRect(0, 6, 64, 24)))), QStringLiteral("64x24+0+6"));
    }

    // mpv crops stored pixels, so a stretched pixel shape changes nothing.
    void detectUsesStoredPixels()
    {
        QCOMPARE(BlackBorders::detect(write("wide.y4m", y4m(50, QRect(0, 6, 64, 24), "64:45"))), QStringLiteral("64x24+0+6"));
    }

    void unreadableGivesNoCrop()
    {
        QCOMPARE(BlackBorders::detect(m_dir.filePath("missing.mkv")), QString());
        QCOMPARE(BlackBorders::detect(write("notes.txt", "this is not media, only text\n")), QString());
        QCOMPARE(BlackBorders::detect(m_dir.path()), QString());
    }
};

QTEST_GUILESS_MAIN(TstBlackBorders)
#include "tst_blackborders.moc"
