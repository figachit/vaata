#include "FrameGrabber.h"

#include <QImage>
#include <cmath>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/display.h>
#include <libavutil/imgutils.h>
#include <libswscale/swscale.h>
}

namespace {

double score(const QImage &img)
{
    double sum = 0, sum2 = 0;
    int n = 0;
    for (int y = 0; y < img.height(); y += 4) {
        const uchar *line = img.constScanLine(y);
        for (int x = 0; x < img.width(); x += 4) {
            const uchar *p = line + x * 3;
            const double l = 0.299 * p[0] + 0.587 * p[1] + 0.114 * p[2];
            sum += l;
            sum2 += l * l;
            ++n;
        }
    }
    if (n == 0)
        return -1;
    const double mean = sum / n;
    const double sd = std::sqrt(std::max(0.0, sum2 / n - mean * mean));
    double s = sd;
    if (mean < 35)
        s -= (35 - mean) * 2;
    if (mean > 220)
        s -= (mean - 220) * 2;
    return s;
}

struct Decoder {
    Q_DISABLE_COPY_MOVE(Decoder)
    Decoder() = default;
    AVFormatContext *fmt = nullptr;
    AVCodecContext *ctx = nullptr;
    AVPacket *pkt = nullptr;
    AVFrame *frame = nullptr;
    SwsContext *sws = nullptr;
    int stream = -1;
    int need = 1; // packets for one picture: two where each has half the lines
    int64_t lastTs = AV_NOPTS_VALUE;
    QImage last;
    ~Decoder()
    {
        sws_freeContext(sws);
        av_frame_free(&frame);
        av_packet_free(&pkt);
        avcodec_free_context(&ctx);
        avformat_close_input(&fmt);
    }
};

bool seekTo(Decoder &d, double seconds)
{
    const AVStream *st = d.fmt->streams[d.stream];
    // The stream's clock may start hours in (TV recordings).
    const int64_t start = st->start_time == AV_NOPTS_VALUE ? 0 : st->start_time;
    const int64_t ts = start + av_rescale_q(int64_t(seconds * AV_TIME_BASE), AV_TIME_BASE_Q, st->time_base);
    if (av_seek_frame(d.fmt, d.stream, ts, AVSEEK_FLAG_BACKWARD) < 0)
        return false;
    avcodec_flush_buffers(d.ctx);
    return true;
}

QImage toImage(Decoder &d, int width, bool raw)
{
    const int w = width;
    const int h = std::max(2, int(std::lround(double(width) * d.frame->height / std::max(1, d.frame->width))) & ~1);
    // One field only, or whatever moves shows a comb.
    const int step = !raw && (d.frame->flags & AV_FRAME_FLAG_INTERLACED) != 0 && d.frame->height >= 4 ? 2 : 1;
    const int lines = d.frame->height / step;
    int from[4];
    for (int i = 0; i < 4; ++i)
        from[i] = d.frame->linesize[i] * step;
    d.sws = sws_getCachedContext(d.sws, d.frame->width, lines, AVPixelFormat(d.frame->format), w, h, AV_PIX_FMT_RGB24,
                                 SWS_BILINEAR, nullptr, nullptr, nullptr);
    if (!d.sws)
        return {};
    QImage img(w, h, QImage::Format_RGB888);
    uint8_t *dst[4] = {img.bits(), nullptr, nullptr, nullptr};
    int stride[4] = {int(img.bytesPerLine()), 0, 0, 0};
    sws_scale(d.sws, d.frame->data, from, 0, lines, dst, stride);
    av_frame_unref(d.frame);
    return img;
}

QImage frameAt(Decoder &d, double seconds, int width, bool raw = false)
{
    if (!seekTo(d, seconds))
        return {};
    for (int packets = 0; packets < 400 && av_read_frame(d.fmt, d.pkt) >= 0; ++packets) {
        if (d.pkt->stream_index != d.stream) {
            av_packet_unref(d.pkt);
            continue;
        }
        const int sent = avcodec_send_packet(d.ctx, d.pkt);
        av_packet_unref(d.pkt);
        if (sent < 0)
            continue;
        if (avcodec_receive_frame(d.ctx, d.frame) < 0)
            continue;
        return toImage(d, width, raw);
    }
    return {};
}

// Decodes that one picture and no more: frameAt waits until the decoder gives one, which takes up to four.
QImage keyAt(Decoder &d, double seconds, int width)
{
    for (int need = d.need; need <= 2; ++need) {
        if (!seekTo(d, seconds))
            return {};
        int64_t ts = AV_NOPTS_VALUE;
        int sent = 0;
        for (int packets = 0; packets < 400 && sent < need && av_read_frame(d.fmt, d.pkt) >= 0; ++packets) {
            if (d.pkt->stream_index == d.stream && (sent > 0 || (d.pkt->flags & AV_PKT_FLAG_KEY) != 0)) {
                if (sent++ == 0) {
                    ts = d.pkt->pts == AV_NOPTS_VALUE ? d.pkt->dts : d.pkt->pts;
                    if (ts != AV_NOPTS_VALUE && ts == d.lastTs && d.last.width() == width) {
                        av_packet_unref(d.pkt);
                        return d.last;
                    }
                }
                avcodec_send_packet(d.ctx, d.pkt);
            }
            av_packet_unref(d.pkt);
        }
        avcodec_send_packet(d.ctx, nullptr);
        if (avcodec_receive_frame(d.ctx, d.frame) >= 0) {
            d.need = need;
            d.lastTs = ts;
            return d.last = toImage(d, width, false);
        }
    }
    return frameAt(d, seconds, width);
}

} // namespace

namespace FrameGrabber {

namespace {
bool open(Decoder &d, const QString &videoPath, bool single = false)
{
    av_log_set_level(AV_LOG_QUIET);
    if (avformat_open_input(&d.fmt, videoPath.toUtf8().constData(), nullptr, nullptr) < 0)
        return false;
    if (avformat_find_stream_info(d.fmt, nullptr) < 0)
        return false;
    const AVCodec *codec = nullptr;
    d.stream = av_find_best_stream(d.fmt, AVMEDIA_TYPE_VIDEO, -1, -1, &codec, 0);
    if (d.stream < 0 || !codec)
        return false;
    d.ctx = avcodec_alloc_context3(codec);
    if (!d.ctx || avcodec_parameters_to_context(d.ctx, d.fmt->streams[d.stream]->codecpar) < 0)
        return false;
    d.ctx->thread_count = 2;
    if (single)
        d.ctx->thread_type = FF_THREAD_SLICE; // the others only help from picture to picture
    if (avcodec_open2(d.ctx, codec, nullptr) < 0)
        return false;
    d.pkt = av_packet_alloc();
    d.frame = av_frame_alloc();
    return d.pkt && d.frame;
}

// The player turns it, so measurements would not match.
bool rotated(const AVCodecParameters *par)
{
    const AVPacketSideData *sd
        = av_packet_side_data_get(par->coded_side_data, par->nb_coded_side_data, AV_PKT_DATA_DISPLAYMATRIX);
    if (!sd || sd->size < 9 * sizeof(int32_t))
        return false;
    const double angle = av_display_rotation_get(reinterpret_cast<const int32_t *>(sd->data));
    return std::isfinite(angle) && std::abs(angle) > 0.5;
}
} // namespace

struct Reader::Private {
    Decoder decoder;
};

Reader::Reader(const QString &videoPath)
    : d(std::make_unique<Private>())
    , m_open(open(d->decoder, videoPath, true))
{
}

Reader::~Reader() = default;

QImage Reader::at(double seconds, int width)
{
    return m_open ? keyAt(d->decoder, seconds, width) : QImage();
}

bool grabAt(const QString &videoPath, const QString &jpegPath, double seconds, int width)
{
    Decoder d;
    if (!open(d, videoPath))
        return false;
    // Chapters often open on black.
    QImage img = frameAt(d, seconds + 3, width);
    if (img.isNull() || score(img) < 5)
        img = frameAt(d, seconds + 12, width);
    return !img.isNull() && img.save(jpegPath, "JPG", 85);
}

bool grab(const QString &videoPath, const QString &jpegPath, quint32 seed, int width)
{
    Decoder d;
    if (!open(d, videoPath))
        return false;

    const double duration = d.fmt->duration > 0 ? double(d.fmt->duration) / AV_TIME_BASE : 0;
    // 20-60% misses intros and credits. Shifted per file so episodes differ.
    const double jitter = (seed % 1000) / 1000.0 * 0.1;
    const double fractions[] = {0.2 + jitter, 0.35 + jitter, 0.5 + jitter};

    QImage best;
    double bestScore = -1e9;
    for (double f : fractions) {
        const QImage img = frameAt(d, duration > 0 ? duration * f : 60.0 * (1 + f * 10), width);
        if (img.isNull())
            continue;
        const double s = score(img);
        if (s > bestScore) {
            bestScore = s;
            best = img;
        }
    }
    return !best.isNull() && best.save(jpegPath, "JPG", 85);
}

QList<QImage> samples(const QString &videoPath, int count)
{
    Decoder d;
    if (count < 1 || !open(d, videoPath) || d.fmt->duration <= 0)
        return {};
    const AVCodecParameters *par = d.fmt->streams[d.stream]->codecpar;
    if (par->width <= 0 || rotated(par))
        return {};
    const double duration = double(d.fmt->duration) / AV_TIME_BASE;
    QList<QImage> out;
    for (int i = 0; i < count; ++i) {
        const double at = 0.1 + 0.8 * i / std::max(1, count - 1);
        const QImage img = frameAt(d, duration * at, par->width, true);
        if (!img.isNull())
            out << img;
    }
    return out;
}

} // namespace FrameGrabber
