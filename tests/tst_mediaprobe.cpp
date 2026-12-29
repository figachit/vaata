#include <QColor>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>
#include <QtEndian>

#include "core/FrameGrabber.h"
#include "core/MediaProbe.h"

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/display.h>
}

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

    // 20 seconds, the left half bright and the right half black, or all red.
    QString film(const QByteArray &kind)
    {
        const QString path = m_dir.filePath(QString::fromLatin1(kind) + ".mov");
        const bool dvd = kind == "dvd", red = kind == "709" || kind == "601";
        AVFormatContext *out = nullptr;
        AVCodecContext *enc = avcodec_alloc_context3(avcodec_find_encoder(AV_CODEC_ID_MPEG4));
        enc->width = dvd ? 80 : 64;
        enc->height = dvd ? 64 : 32;
        enc->sample_aspect_ratio = dvd ? AVRational{64, 45} : AVRational{1, 1};
        enc->time_base = {1, 1};
        enc->pix_fmt = AV_PIX_FMT_YUV420P;
        enc->flags |= AV_CODEC_FLAG_GLOBAL_HEADER | AV_CODEC_FLAG_QSCALE;
        enc->global_quality = FF_QP2LAMBDA;
        const bool hdr = kind == "pq" || kind == "hlg";
        enc->color_primaries = hdr ? AVCOL_PRI_BT2020 : kind == "601" ? AVCOL_PRI_SMPTE170M : AVCOL_PRI_BT709;
        enc->color_trc = kind == "pq" ? AVCOL_TRC_SMPTE2084 : hdr ? AVCOL_TRC_ARIB_STD_B67 : AVCOL_TRC_BT709;
        enc->colorspace = hdr ? AVCOL_SPC_BT2020_NCL : kind == "601" ? AVCOL_SPC_SMPTE170M : AVCOL_SPC_BT709;
        bool ok = avcodec_open2(enc, nullptr, nullptr) >= 0
            && avformat_alloc_output_context2(&out, nullptr, "mov", path.toUtf8().constData()) >= 0;
        AVStream *st = ok ? avformat_new_stream(out, nullptr) : nullptr;
        ok = st && avcodec_parameters_from_context(st->codecpar, enc) >= 0;
        if (const int turn = kind.toInt(); ok && qAbs(turn) <= 180 && turn != 0) {
            AVPacketSideData *sd = av_packet_side_data_new(&st->codecpar->coded_side_data, &st->codecpar->nb_coded_side_data,
                                                           AV_PKT_DATA_DISPLAYMATRIX, 9 * sizeof(int32_t), 0);
            av_display_rotation_set(reinterpret_cast<int32_t *>(sd->data), turn);
        }
        ok = ok && avio_open(&out->pb, path.toUtf8().constData(), AVIO_FLAG_WRITE) >= 0
            && avformat_write_header(out, nullptr) >= 0;
        AVFrame *frame = av_frame_alloc();
        frame->width = enc->width;
        frame->height = enc->height;
        frame->format = enc->pix_fmt;
        frame->quality = enc->global_quality;
        ok = ok && av_frame_get_buffer(frame, 0) >= 0;
        // 203 nits, the white of a normal film.
        const int bright = kind == "pq" ? 143 : kind == "hlg" ? 180 : 235;
        AVPacket *pkt = av_packet_alloc();
        for (int i = 0; ok && i <= 20; ++i) {
            ok = av_frame_make_writable(frame) >= 0;
            for (int y = 0; ok && y < enc->height; ++y)
                for (int x = 0; x < enc->width; ++x)
                    frame->data[0][y * frame->linesize[0] + x] = red ? (kind == "709" ? 63 : 81)
                        : x < enc->width / 2                         ? bright
                                                                     : 16;
            for (int y = 0; ok && y < enc->height / 2; ++y) {
                memset(frame->data[1] + ptrdiff_t(y) * frame->linesize[1], red ? (kind == "709" ? 102 : 90) : 128,
                       enc->width / 2);
                memset(frame->data[2] + ptrdiff_t(y) * frame->linesize[2], red ? 240 : 128, enc->width / 2);
            }
            frame->pts = i;
            ok = ok && avcodec_send_frame(enc, i < 20 ? frame : nullptr) >= 0;
            while (ok && avcodec_receive_packet(enc, pkt) >= 0) {
                av_packet_rescale_ts(pkt, enc->time_base, st->time_base);
                ok = av_interleaved_write_frame(out, pkt) >= 0;
            }
        }
        ok = ok && av_write_trailer(out) >= 0;
        av_packet_free(&pkt);
        av_frame_free(&frame);
        avcodec_free_context(&enc);
        if (out) {
            avio_closep(&out->pb);
            avformat_free_context(out);
        }
        if (!ok)
            qFatal("can't write %s", qPrintable(path));
        return path;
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
        QVERIFY(qAbs(m.value("bitrate").toDouble() - 256000) < 2560); // FFmpeg counts the header too
        QVERIFY(m.value("video").toList().isEmpty());
        QVERIFY(m.value("subtitles").toList().isEmpty());
        const QVariantList audio = m.value("audio").toList();
        QCOMPARE(audio.size(), 1);
        QCOMPARE(audio.first().toMap().value("channels").toString(), QStringLiteral("Stereo"));
        QVERIFY(!audio.first().toMap().value("codec").toString().isEmpty());
    }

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
        frame += QByteArray(w * h / 2, char(128));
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

    void stillLooksAsInThePlayer_data()
    {
        QTest::addColumn<QByteArray>("kind");
        QTest::addColumn<QSize>("size");
        QTest::addColumn<QColor>("first");
        QTest::addColumn<QColor>("last");
        const QColor white(255, 255, 255), black(0, 0, 0), red(255, 0, 0);
        QTest::newRow("DVD pixels") << QByteArray("dvd") << QSize(64, 36) << white << black;
        QTest::newRow("turned right") << QByteArray("90") << QSize(64, 128) << white << black;
        QTest::newRow("turned left") << QByteArray("-90") << QSize(64, 128) << black << white;
        QTest::newRow("upside down") << QByteArray("180") << QSize(64, 32) << black << white;
        QTest::newRow("HD red") << QByteArray("709") << QSize(64, 32) << red << red;
        QTest::newRow("SD red") << QByteArray("601") << QSize(64, 32) << red << red;
        QTest::newRow("HDR10") << QByteArray("pq") << QSize(64, 32) << QColor(227, 227, 227) << black;
        QTest::newRow("HLG") << QByteArray("hlg") << QSize(64, 32) << QColor(227, 227, 227) << black;
    }
    void stillLooksAsInThePlayer()
    {
        QFETCH(QByteArray, kind);
        QFETCH(QSize, size);
        QFETCH(QColor, first);
        QFETCH(QColor, last);
        const QString still = m_dir.filePath("still.jpg");
        QVERIFY(FrameGrabber::grabAt(film(kind), still, 0, 64));
        const QImage img(still);
        QCOMPARE(img.size(), size);
        const auto near = [&img](const QPoint &p, const QColor &want) {
            const QColor is = img.pixelColor(p);
            if (qAbs(is.red() - want.red()) < 14 && qAbs(is.green() - want.green()) < 14 && qAbs(is.blue() - want.blue()) < 14)
                return true;
            qWarning() << p << is << "not" << want;
            return false;
        };
        QVERIFY(near({3, 3}, first));
        QVERIFY(near({size.width() - 4, size.height() - 4}, last));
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
