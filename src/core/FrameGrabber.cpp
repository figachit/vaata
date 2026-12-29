#include "FrameGrabber.h"

#include <QImage>
#include <QTransform>
#include <algorithm>
#include <array>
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
    int turn = 0; // degrees clockwise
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

// As the player's tone mapping, measured: 203 nits is the white of a normal film.
void toSdr(QImage &img, const AVFrame *frame)
{
    std::array<float, 256> light{};
    for (int i = 0; i < 256; ++i) {
        const double v = i / 255.0;
        if (frame->color_trc == AVCOL_TRC_SMPTE2084) {
            const double p = std::pow(v, 1 / 78.84375);
            light[i]
                = float(10000 / 203.0 * std::pow(std::max(0.0, p - 0.8359375) / (18.8515625 - 18.6875 * p), 1 / 0.1593017578125));
        } else {
            const double e = v <= 0.5 ? v * v / 3 : (std::exp((v - 0.55991073) / 0.17883277) + 0.28466892) / 12;
            light[i] = float(1000 / 203.0 * std::pow(e, 1.2));
        }
    }
    // By the square root, for enough steps in the dark.
    std::array<uchar, 1024> gamma{};
    for (int i = 0; i < 1024; ++i)
        gamma[i] = uchar(std::lround(255 * std::pow(i / 1023.0, 2 / 2.2)));
    const auto out = [&gamma](float v) { return gamma[int(std::sqrt(std::clamp(v, 0.0F, 1.0F)) * 1023)]; };
    const bool wide = frame->color_primaries != AVCOL_PRI_BT709;
    for (int y = 0; y < img.height(); ++y) {
        uchar *p = img.scanLine(y);
        for (int x = 0; x < img.width(); ++x, p += 3) {
            float r = light[p[0]], g = light[p[1]], b = light[p[2]];
            if (wide) {
                const float r0 = r, g0 = g, b0 = b;
                r = 1.6605F * r0 - 0.5876F * g0 - 0.0728F * b0;
                g = -0.1246F * r0 + 1.1329F * g0 - 0.0083F * b0;
                b = -0.0182F * r0 - 0.1006F * g0 + 1.1187F * b0;
            }
            if (const float top = std::max({r, g, b}); top > 0.3F) {
                const float k = (1 - 0.7F * std::exp((0.3F - top) / 0.7F)) / top;
                r *= k;
                g *= k;
                b *= k;
            }
            p[0] = out(r);
            p[1] = out(g);
            p[2] = out(b);
        }
    }
}

void useColorsOf(SwsContext *sws, const AVFrame *frame)
{
    int *inverse = nullptr, *table = nullptr;
    int full = 0, outFull = 0, brightness = 0, contrast = 0, saturation = 0;
    if (sws_getColorspaceDetails(sws, &inverse, &full, &table, &outFull, &brightness, &contrast, &saturation) < 0)
        return;
    const bool hd = frame->width >= 1280 || frame->height > 576;
    const int space = frame->colorspace != AVCOL_SPC_UNSPECIFIED ? int(frame->colorspace) : hd ? SWS_CS_ITU709 : SWS_CS_ITU601;
    if (frame->color_range == AVCOL_RANGE_JPEG)
        full = 1;
    sws_setColorspaceDetails(sws, sws_getCoefficients(space), full, table, outFull, brightness, contrast, saturation);
}

// `raw`: the stored pixels, only smaller.
QImage toImage(Decoder &d, int width, bool raw)
{
    const AVFrame *f = d.frame;
    double shape = double(f->width) / std::max(1, f->height);
    const AVRational pixel = av_guess_sample_aspect_ratio(d.fmt, d.fmt->streams[d.stream], d.frame);
    if (!raw && pixel.num > 0 && pixel.den > 0)
        shape = std::clamp(shape * av_q2d(pixel), 0.1, 10.0);
    const bool sideways = !raw && d.turn % 180 != 0;
    const int other = std::max(2, int(std::lround(sideways ? width * shape : width / shape)) & ~1);
    const int w = sideways ? other : width;
    const int h = sideways ? width : other;
    // One field only, or whatever moves shows a comb.
    const int step = !raw && (f->flags & AV_FRAME_FLAG_INTERLACED) != 0 && f->height >= 4 ? 2 : 1;
    const int lines = f->height / step;
    int from[4];
    for (int i = 0; i < 4; ++i)
        from[i] = f->linesize[i] * step;
    d.sws = sws_getCachedContext(d.sws, f->width, lines, AVPixelFormat(f->format), w, h, AV_PIX_FMT_RGB24, SWS_BILINEAR, nullptr,
                                 nullptr, nullptr);
    if (!d.sws)
        return {};
    if (!raw)
        useColorsOf(d.sws, f);
    QImage img(w, h, QImage::Format_RGB888);
    uint8_t *dst[4] = {img.bits(), nullptr, nullptr, nullptr};
    int stride[4] = {int(img.bytesPerLine()), 0, 0, 0};
    sws_scale(d.sws, f->data, from, 0, lines, dst, stride);
    if (!raw && (f->color_trc == AVCOL_TRC_SMPTE2084 || f->color_trc == AVCOL_TRC_ARIB_STD_B67))
        toSdr(img, f);
    av_frame_unref(d.frame);
    return raw || d.turn == 0 ? img : img.transformed(QTransform().rotate(d.turn)).convertToFormat(QImage::Format_RGB888);
}

// The next packet of the picture. Gives up after a long time without a usable one.
class Packets {
public:
    explicit Packets(Decoder &d)
        : m_d(d)
    {
    }
    bool next()
    {
        while (m_picture > 0 && m_all > 0 && av_read_frame(m_d.fmt, m_d.pkt) >= 0) {
            --m_all;
            if (m_d.pkt->stream_index == m_d.stream) {
                --m_picture;
                return true;
            }
            av_packet_unref(m_d.pkt);
        }
        return false;
    }

private:
    Decoder &m_d;
    int m_picture = 600; // key pictures can be 10 seconds apart
    int m_all = 6000; // many sound tracks lie between
};

QImage frameAt(Decoder &d, double seconds, int width, bool raw = false)
{
    if (!seekTo(d, seconds))
        return {};
    for (Packets packets(d); packets.next();) {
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
        for (Packets packets(d); sent < need && packets.next();) {
            if (sent > 0 || (d.pkt->flags & AV_PKT_FLAG_KEY) != 0) {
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
        if (sent == 0)
            break;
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
// Degrees clockwise until it stands upright.
double turnOf(const AVCodecParameters *par)
{
    const AVPacketSideData *sd
        = av_packet_side_data_get(par->coded_side_data, par->nb_coded_side_data, AV_PKT_DATA_DISPLAYMATRIX);
    if (!sd || sd->size < 9 * sizeof(int32_t))
        return 0;
    const double angle = av_display_rotation_get(reinterpret_cast<const int32_t *>(sd->data));
    return std::isfinite(angle) ? -angle : 0;
}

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
    d.turn = qRound(turnOf(d.fmt->streams[d.stream]->codecpar) / 90) * 90;
    d.pkt = av_packet_alloc();
    d.frame = av_frame_alloc();
    return d.pkt && d.frame;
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
    // The player turns it, so measurements would not match.
    if (par->width <= 0 || std::abs(turnOf(par)) > 0.5)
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
