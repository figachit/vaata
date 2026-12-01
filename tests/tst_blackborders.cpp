#include <QFile>
#include <QPainter>
#include <QTemporaryDir>
#include <QTest>

#include "core/BlackBorders.h"

extern "C" {
#include <libavformat/avformat.h>
}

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

    // The same video, but frames [from, to) show `other` instead.
    static QByteArray y4mWith(int frames, const QRect &picture, int from, int to, const QRect &other)
    {
        const QByteArray usual = y4m(1, picture), special = y4m(1, other);
        const qsizetype header = usual.indexOf('\n') + 1;
        QByteArray out = usual.left(header);
        for (int i = 0; i < frames; ++i)
            out += (i >= from && i < to ? special : usual).mid(header);
        return out;
    }

    // Copies a video into NUT with every timestamp moved later, as a TV recording starts hours in.
    QString startingLate(const QString &source, const QString &name, int seconds)
    {
        const QString path = m_dir.filePath(name);
        AVFormatContext *in = nullptr, *out = nullptr;
        AVPacket *pkt = av_packet_alloc();
        bool ok = avformat_open_input(&in, source.toUtf8().constData(), nullptr, nullptr) >= 0
            && avformat_find_stream_info(in, nullptr) >= 0
            && avformat_alloc_output_context2(&out, nullptr, "nut", path.toUtf8().constData()) >= 0;
        AVStream *st = ok ? avformat_new_stream(out, nullptr) : nullptr;
        ok = st && avcodec_parameters_copy(st->codecpar, in->streams[0]->codecpar) >= 0
            && avio_open(&out->pb, path.toUtf8().constData(), AVIO_FLAG_WRITE) >= 0;
        if (ok) {
            ok = avformat_write_header(out, nullptr) >= 0;
        }
        while (ok && av_read_frame(in, pkt) >= 0) {
            av_packet_rescale_ts(pkt, in->streams[0]->time_base, st->time_base);
            const int64_t shift = av_rescale_q(seconds, AVRational{1, 1}, st->time_base);
            pkt->pts += shift;
            pkt->dts += shift;
            ok = av_interleaved_write_frame(out, pkt) >= 0;
        }
        ok = ok && av_write_trailer(out) >= 0;
        av_packet_free(&pkt);
        avformat_close_input(&in);
        if (out) {
            avio_closep(&out->pb);
            avformat_free_context(out);
        }
        if (!ok)
            qFatal("can't write %s", qPrintable(path));
        return path;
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

    // Frames are sampled from across the file also when its clock does not start at zero: the narrow opening
    // picture must not decide the crop for the rest.
    void samplesFollowTheStartTime()
    {
        const QString plain = write("late-source.y4m", y4mWith(50, QRect(0, 6, 64, 24), 0, 3, QRect(0, 10, 64, 16)));
        QCOMPARE(BlackBorders::detect(startingLate(plain, "late.nut", 20000)), QStringLiteral("64x24+0+6"));
    }

    // One bright frame among dark ones is too little to cut by: its own dark edges would be lost for the whole file.
    void oneUsableFrameIsNotEnough()
    {
        const QString path = write("mostlydark.y4m", y4mWith(50, QRect(), 20, 25, QRect(0, 6, 64, 24)));
        QCOMPARE(BlackBorders::detect(path), QString());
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
