#include "IntroFinder.h"

#include <QFile>
#include <QRegularExpression>
#include <QtAlgorithms>
#include <algorithm>
#include <array>
#include <cmath>
#include <memory>
#include <vector>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/tx.h>
}

namespace IntroFinder {
namespace {

// What is looked for, and where. Tune it here, and raise kVersion (IntroFinder.h) so saved answers are looked for again.
constexpr double kIntroShare = 0.25; // the intro is looked for in the first quarter of the running time,
constexpr double kIntroWindowMax = 300; // at most its first 5 minutes (kIntroMax and a cold open)
constexpr double kCreditsShare = 0.25; // the credits in the last quarter,
constexpr double kCreditsWindowMax = 600; // at most its last 10 minutes
constexpr double kIntroMin = 15; // seconds an intro or credits last, else the match is dropped (never cut to fit)
constexpr double kIntroMax = 180;
constexpr double kCreditsMin = 15;
constexpr double kCreditsMax = 600;
constexpr double kAgree = 3; // seconds by which two pairs' ranges may differ and still agree
constexpr double kSnapMax = 1.5; // seconds an edge may move to a silence: never over a quiet scene, only into its start
constexpr double kSilenceDb = -50; // a silence: this quiet,
constexpr double kSilenceMin = 0.3; // for this long
// Of the shorter window: the files are one recording (a copy, another release trimmed differently), not a shared intro.
// A real intro or credits fill this much of a window only in very short episodes.
constexpr double kSame = 0.75;

// How two sounds are matched.
constexpr int kFrame = 4096; // samples per frame, about 0.37 s (as Haitsma and Kalker)
constexpr int kBands = 33; // 32 differences of neighbouring bands, one bit each
constexpr double kLowHz = 300;
constexpr double kHighHz = 3000;
// Two points of the same sound differ in a few bits after encoding; two unrelated points in about 16. At 6 or fewer, a
// chance match is about 1 in 4000.
constexpr int kMaxBitErrors = 6;
constexpr double kMaxGap = 3.5; // seconds a shared stretch may go without a matching point (a loud effect over it)
constexpr double kMinDensity = 0.25; // of a stretch's points that must match
constexpr double kAlone = 0.5; // a match this far from any other at a stretch's edge is chance, not the stretch

int factorFor(int rate)
{
    return std::max(1, int(std::lround(double(rate) / kRate)));
}

// Averages every `factor` samples into one: enough of a low-pass for bands that end at 3 kHz.
class Decimator {
public:
    explicit Decimator(int factor)
        : m_factor(factor)
    {
    }
    void push(float v)
    {
        m_sum += v;
        if (++m_count == m_factor) {
            m_out.append(float(m_sum / m_factor));
            m_sum = 0;
            m_count = 0;
        }
    }
    QList<float> take() { return std::move(m_out); }

private:
    int m_factor;
    double m_sum = 0;
    int m_count = 0;
    QList<float> m_out;
};

struct TxDeleter {
    void operator()(AVTXContext *c) const { av_tx_uninit(&c); }
};

bool agree(const Range &x, const Range &y)
{
    return qAbs(x.start - y.start) <= kAgree && qAbs(x.end - y.end) <= kAgree;
}

// Where the intro window ends and the credits window begins.
std::pair<double, double> windows(double duration)
{
    return {std::min(duration * kIntroShare, kIntroWindowMax), duration - std::min(duration * kCreditsShare, kCreditsWindowMax)};
}

struct Vote {
    Range range;
    int votes = 0;
};

// The range most pairs agree on (one is enough), the longest of equals.
Vote consensus(const QList<Range> &found)
{
    Range best;
    int bestVotes = 0;
    for (const Range &r : found) {
        const auto votes = int(std::count_if(found.begin(), found.end(), [&](const Range &o) { return agree(r, o); }));
        if (votes > bestVotes || (votes == bestVotes && r.end - r.start > best.end - best.start)) {
            best = r;
            bestVotes = votes;
        }
    }
    return {best, bestVotes};
}

struct Input {
    Q_DISABLE_COPY_MOVE(Input) // owns the FFmpeg handles
    Input() = default;
    AVFormatContext *fmt = nullptr;
    AVCodecContext *ctx = nullptr;
    AVPacket *pkt = nullptr;
    AVFrame *frame = nullptr;
    ~Input()
    {
        av_frame_free(&frame);
        av_packet_free(&pkt);
        avcodec_free_context(&ctx);
        avformat_close_input(&fmt);
    }
    bool open(const QString &path)
    {
        return avformat_open_input(&fmt, QFile::encodeName(path).constData(), nullptr, nullptr) >= 0
            && avformat_find_stream_info(fmt, nullptr) >= 0;
    }
};

bool supported(int format)
{
    switch (av_get_packed_sample_fmt(AVSampleFormat(format))) {
    case AV_SAMPLE_FMT_U8:
    case AV_SAMPLE_FMT_S16:
    case AV_SAMPLE_FMT_S32:
    case AV_SAMPLE_FMT_FLT:
    case AV_SAMPLE_FMT_DBL: return true;
    default: return false;
    }
}

// Sample `i` of the frame, all channels mixed to one, from -1 to 1.
float mixed(const AVFrame *f, int i, int channels)
{
    const auto format = AVSampleFormat(f->format);
    const bool planar = av_sample_fmt_is_planar(format) != 0;
    const AVSampleFormat packed = av_get_packed_sample_fmt(format);
    double sum = 0;
    for (int c = 0; c < channels; ++c) {
        const uint8_t *base = f->extended_data[planar ? c : 0];
        const int at = planar ? i : i * channels + c;
        switch (packed) {
        case AV_SAMPLE_FMT_U8: sum += (base[at] - 128) / 128.0; break;
        case AV_SAMPLE_FMT_S16: sum += reinterpret_cast<const int16_t *>(base)[at] / 32768.0; break;
        case AV_SAMPLE_FMT_S32: sum += reinterpret_cast<const int32_t *>(base)[at] / 2147483648.0; break;
        case AV_SAMPLE_FMT_FLT: sum += reinterpret_cast<const float *>(base)[at]; break;
        case AV_SAMPLE_FMT_DBL: sum += reinterpret_cast<const double *>(base)[at]; break;
        default: break;
        }
    }
    return float(sum / channels);
}

} // namespace

Print fingerprint(const QList<float> &input, int inRate, double start)
{
    Print p;
    p.start = start;
    if (inRate <= 0)
        return p;
    const int factor = factorFor(inRate);
    QList<float> decimated;
    if (factor > 1) {
        Decimator d(factor);
        for (float v : input)
            d.push(v);
        decimated = d.take();
    }
    const QList<float> &mono = factor > 1 ? decimated : input;
    const double rate = double(inRate) / factor;
    const int hop = std::max(1, int(std::lround(rate * kHop)));
    p.hop = hop / rate;
    p.span = (kFrame + hop) / rate; // a point compares two frames one hop apart
    const qsizetype frames = mono.size() < kFrame ? 0 : (mono.size() - kFrame) / hop + 1;
    if (frames < 2)
        return p;

    AVTXContext *raw = nullptr;
    av_tx_fn fft = nullptr;
    const float scale = 1.0F;
    if (av_tx_init(&raw, &fft, AV_TX_FLOAT_RDFT, 0, kFrame, &scale, AV_TX_UNALIGNED) < 0)
        return p;
    const std::unique_ptr<AVTXContext, TxDeleter> tx(raw);

    // Band edges in FFT bins, spaced evenly on a log scale, each band at least one bin wide.
    std::array<int, kBands + 1> edge{};
    for (int k = 0; k <= kBands; ++k) {
        const double hz = kLowHz * std::pow(kHighHz / kLowHz, double(k) / kBands);
        edge[k] = std::clamp(int(hz * kFrame / rate), 1, kFrame / 2);
        if (k > 0 && edge[k] <= edge[k - 1])
            edge[k] = std::min(kFrame / 2 + 1, edge[k - 1] + 1);
    }
    std::vector<float> window(kFrame);
    for (int i = 0; i < kFrame; ++i)
        window[i] = float(0.5 - 0.5 * std::cos(2 * M_PI * i / (kFrame - 1)));
    std::vector<float> in(kFrame);
    std::vector<AVComplexFloat> out(kFrame / 2 + 1);
    std::array<double, kBands> prev{};
    std::array<double, kBands> cur{};
    p.bits.reserve(frames - 1);
    p.loud.reserve(frames - 1);
    for (qsizetype n = 0; n < frames; ++n) {
        const float *s = mono.constData() + n * hop;
        for (int i = 0; i < kFrame; ++i)
            in[i] = s[i] * window[i];
        fft(tx.get(), out.data(), in.data(), sizeof(float));
        for (int k = 0; k < kBands; ++k) {
            double e = 0;
            for (int b = edge[k]; b < edge[k + 1]; ++b)
                e += double(out[b].re) * out[b].re + double(out[b].im) * out[b].im;
            cur[k] = e;
        }
        if (n > 0) {
            quint32 bits = 0;
            for (int k = 0; k < kBands - 1; ++k)
                if ((cur[k] - cur[k + 1]) - (prev[k] - prev[k + 1]) > 0)
                    bits |= 1U << k;
            p.bits.append(bits);
            // How loud the hop between the two frames' middles is.
            const float *m = mono.constData() + (n - 1) * hop + kFrame / 2;
            double sq = 0;
            for (int i = 0; i < hop; ++i)
                sq += double(m[i]) * m[i];
            p.loud.append(float(10 * std::log10(sq / hop + 1e-12)));
        }
        prev = cur;
    }
    return p;
}

// shortcut: one fixed offset per run, so a copy at another speed (PAL 4%, even 1%) finds nothing; if mixed releases
// show up, resample the neighbour by the ratio of the two video frame rates before matching.
std::optional<Match> match(const Print &a, const Print &b, double minLen, double maxLen, bool *same)
{
    if (same)
        *same = false;
    const qsizetype na = a.bits.size();
    const qsizetype nb = b.bits.size();
    const auto minPoints = qsizetype(minLen / a.hop);
    if (na < minPoints || nb < minPoints || minPoints < 1)
        return std::nullopt;
    const auto gap = qsizetype(kMaxGap / a.hop);
    const auto alone = qsizetype(kAlone / a.hop);
    const quint32 *pa = a.bits.constData();
    const quint32 *pb = b.bits.constData();
    const float *la = a.loud.constData();

    qsizetype bestLen = 0;
    qsizetype bestFirst = 0;
    qsizetype bestLast = 0;
    qsizetype bestShift = 0;
    std::vector<qsizetype> hits;
    // A stretch ends: without its lone matches at the edges, is it dense enough, and the longest yet?
    const auto close = [&](qsizetype shift) {
        size_t lo = 0;
        size_t hi = hits.size() - 1;
        while (lo < hi && hits[lo + 1] - hits[lo] > alone)
            ++lo;
        while (hi > lo && hits[hi] - hits[hi - 1] > alone)
            --hi;
        const qsizetype len = hits[hi] - hits[lo] + 1;
        if (double(hi - lo + 1) >= kMinDensity * double(len) && len > bestLen) {
            bestLen = len;
            bestFirst = hits[lo];
            bestLast = hits[hi];
            bestShift = shift;
        }
        hits.clear();
    };
    // Every shift of one against the other: point i of `a` against point i - shift of `b`.
    for (qsizetype shift = -(nb - minPoints); shift <= na - minPoints; ++shift) {
        const qsizetype from = std::max<qsizetype>(0, shift);
        const qsizetype to = std::min(na, nb + shift);
        if (to - from <= bestLen)
            continue;
        for (qsizetype i = from; i < to; ++i) {
            // Silence is the same everywhere, so it never counts as the shared sound; it may lie inside it.
            if (la[i] < kSilenceDb || qPopulationCount(pa[i] ^ pb[i - shift]) > kMaxBitErrors)
                continue;
            if (!hits.empty() && i - hits.back() > gap)
                close(shift);
            hits.push_back(i);
        }
        if (!hits.empty())
            close(shift);
    }
    if (bestLen == 0)
        return std::nullopt;
    const auto points = double(bestLast - bestFirst + 1);
    if (points >= kSame * double(std::min(na, nb))) {
        if (same)
            *same = true;
        return std::nullopt;
    }
    const double seconds = double(bestLast - bestFirst) * a.hop + a.span;
    if (seconds < minLen || seconds > maxLen)
        return std::nullopt;
    Match m;
    m.a = {a.start + double(bestFirst) * a.hop, a.start + double(bestLast) * a.hop + a.span};
    m.b = {b.start + double(bestFirst - bestShift) * b.hop, b.start + double(bestLast - bestShift) * b.hop + b.span};
    return m;
}

Range snap(const Print &p, Range r)
{
    if (!r.valid() || p.loud.isEmpty())
        return r;
    const double half = (p.span - p.hop) / 2; // a point's loudness is of the hop at its frames' middle
    const auto minPoints = qsizetype(std::ceil(kSilenceMin / p.hop));
    QList<Range> quiet;
    for (qsizetype i = 0; i < p.loud.size();) {
        if (p.loud[i] >= kSilenceDb) {
            ++i;
            continue;
        }
        qsizetype j = i;
        while (j + 1 < p.loud.size() && p.loud[j + 1] < kSilenceDb)
            ++j;
        if (j - i + 1 >= minPoints)
            quiet.append({p.start + double(i) * p.hop + half, p.start + double(j) * p.hop + half + p.hop});
        i = j + 1;
    }
    // The nearest silence within reach: where it begins (`ends` false) or where it ends, but no further than kSnapMax,
    // which still lies in the silence.
    const auto nearest = [&](double t, bool ends) -> std::optional<double> {
        std::optional<double> best;
        for (const Range &q : quiet) {
            if (q.end < t - kSnapMax || q.start > t + kSnapMax)
                continue;
            const double edge = std::clamp(ends ? q.end : q.start, t - kSnapMax, t + kSnapMax);
            if (!best || qAbs(edge - t) < qAbs(*best - t))
                best = edge;
        }
        return best;
    };
    Range out = r;
    if (const auto s = nearest(r.start, false))
        out.start = *s;
    if (const auto e = nearest(r.end, true))
        out.end = *e;
    return out.valid() ? out : r;
}

Print readPrint(const QString &path, double from, double to, const std::atomic_bool *stop)
{
    Input in;
    if (to <= from || !in.open(path))
        return {};
    const AVCodec *codec = nullptr;
    const int stream = av_find_best_stream(in.fmt, AVMEDIA_TYPE_AUDIO, -1, -1, &codec, 0);
    if (stream < 0 || !codec)
        return {};
    const AVStream *st = in.fmt->streams[stream];
    in.ctx = avcodec_alloc_context3(codec);
    if (!in.ctx || avcodec_parameters_to_context(in.ctx, st->codecpar) < 0 || avcodec_open2(in.ctx, codec, nullptr) < 0)
        return {};
    const int rate = in.ctx->sample_rate;
    const int channels = in.ctx->ch_layout.nb_channels;
    in.pkt = av_packet_alloc();
    in.frame = av_frame_alloc();
    if (rate <= 0 || channels <= 0 || !in.pkt || !in.frame)
        return {};
    // Times count from the start of the file, as the player's do: the container's start, which the sound's may follow (an
    // audio delay), and which may be hours in (TV recordings).
    const int64_t start = in.fmt->start_time != AV_NOPTS_VALUE ? in.fmt->start_time
        : st->start_time != AV_NOPTS_VALUE                     ? av_rescale_q(st->start_time, st->time_base, AV_TIME_BASE_Q)
                                                               : 0;
    const int64_t origin = av_rescale_q(start, AV_TIME_BASE_Q, st->time_base);
    const double tb = av_q2d(st->time_base);
    // By the file's default stream, while every stream is still on: an MKV often indexes only its video, and a seek
    // without that index reads the whole file up to `from` (450 MB instead of 112 for the last quarter of a 30-minute
    // file).
    if (from > 0 && av_seek_frame(in.fmt, -1, start + int64_t(from * AV_TIME_BASE), AVSEEK_FLAG_BACKWARD) >= 0)
        avcodec_flush_buffers(in.ctx);
    // Only the sound is decoded; the rest is still read from the drive, as it lies in between.
    for (unsigned i = 0; i < in.fmt->nb_streams; ++i)
        if (int(i) != stream)
            in.fmt->streams[i]->discard = AVDISCARD_ALL;

    const int factor = factorFor(rate);
    Decimator mono(factor);
    double next = 0; // where the next sample is when a frame carries no time
    double first = -1;
    bool done = false;
    bool failed = false;
    const auto take = [&](const AVFrame *f) {
        if (!supported(f->format) || f->ch_layout.nb_channels != channels) {
            failed = true;
            return;
        }
        double t = f->best_effort_timestamp != AV_NOPTS_VALUE ? double(f->best_effort_timestamp - origin) * tb : next;
        const double step = 1.0 / rate;
        for (int i = 0; i < f->nb_samples; ++i, t += step) {
            if (t < from)
                continue;
            if (t >= to) {
                done = true;
                return;
            }
            if (first < 0)
                first = t;
            mono.push(mixed(f, i, channels));
        }
        next = t;
    };
    const auto drain = [&]() {
        while (!done && !failed && avcodec_receive_frame(in.ctx, in.frame) >= 0) {
            take(in.frame);
            av_frame_unref(in.frame);
        }
    };
    while (!done && !failed && !(stop && *stop) && av_read_frame(in.fmt, in.pkt) >= 0) {
        if (in.pkt->stream_index == stream && avcodec_send_packet(in.ctx, in.pkt) >= 0)
            drain();
        av_packet_unref(in.pkt);
    }
    if (!done && !failed && avcodec_send_packet(in.ctx, nullptr) >= 0)
        drain();
    if (failed || first < 0)
        return {};
    return fingerprint(mono.take(), int(std::lround(double(rate) / factor)), first);
}

double duration(const QString &path)
{
    Input in;
    if (!in.open(path) || in.fmt->duration == AV_NOPTS_VALUE || in.fmt->duration <= 0)
        return 0;
    return double(in.fmt->duration) / AV_TIME_BASE;
}

int namedParts(const QString &path)
{
    Input in;
    if (!in.open(path))
        return 0;
    // The opening itself: a recap before it ("Previously on") is skipped by its chapter, but the opening is still found.
    static const QRegularExpression intro(QStringLiteral("^(intro|opening|op\\b)"), QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression credits(QStringLiteral("credit|ending|outro|^ed\\b|end titles|титры"),
                                            QRegularExpression::CaseInsensitiveOption);
    double length = in.fmt->duration > 0 ? double(in.fmt->duration) / AV_TIME_BASE : 0;
    for (unsigned i = 0; i < in.fmt->nb_chapters; ++i) {
        const AVChapter *c = in.fmt->chapters[i];
        length = std::max(length, double(c->end) * av_q2d(c->time_base));
    }
    int parts = 0;
    for (unsigned i = 0; i < in.fmt->nb_chapters; ++i) {
        const AVChapter *c = in.fmt->chapters[i];
        const AVDictionaryEntry *t = av_dict_get(c->metadata, "title", nullptr, 0);
        const QString title = t ? QString::fromUtf8(t->value) : QString();
        if (intro.match(title).hasMatch())
            parts |= Intro;
        if (double(c->start) * av_q2d(c->time_base) > length * 0.6 && credits.match(title).hasMatch())
            parts |= Credits;
    }
    return parts;
}

QHash<QString, Found> find(const QString &target, const QStringList &neighbours, const std::atomic_bool *stop, int parts)
{
    QHash<QString, Found> out;
    out.insert(target, {});
    const double dt = duration(target);
    if (dt <= 0)
        return out;
    const auto [tWindow, tCredits] = windows(dt);
    // Only the windows asked for are read: the intro's first, so it can be answered before the credits.
    const bool wantIntro = (parts & Intro) != 0;
    const bool wantCredits = (parts & Credits) != 0;
    const Print introA = wantIntro ? readPrint(target, 0, tWindow, stop) : Print{};
    const Print creditsA = wantCredits ? readPrint(target, tCredits, dt, stop) : Print{};
    if (introA.bits.isEmpty() && creditsA.bits.isEmpty())
        return out;

    struct Pair {
        QString path;
        Print intro, credits;
        std::optional<Match> introMatch, creditsMatch;
    };
    QList<Pair> pairs;
    for (const QString &n : neighbours) {
        if (stop && *stop)
            break;
        const double dn = n == target ? 0 : duration(n);
        if (dn <= 0)
            continue;
        const auto [nWindow, nCredits] = windows(dn);
        Pair p;
        p.path = n;
        if (wantIntro)
            p.intro = readPrint(n, 0, nWindow, stop);
        if (wantCredits)
            p.credits = readPrint(n, nCredits, dn, stop);
        bool sameIntro = false;
        bool sameCredits = false;
        p.introMatch = match(introA, p.intro, kIntroMin, kIntroMax, &sameIntro);
        p.creditsMatch = match(creditsA, p.credits, kCreditsMin, kCreditsMax, &sameCredits);
        // One recording at either end: what they share elsewhere is the episode too, not an intro or credits.
        if (sameIntro || sameCredits)
            continue;
        pairs.append(std::move(p));
    }
    QList<Range> intros;
    QList<Range> credits;
    for (const Pair &p : pairs) {
        if (p.introMatch)
            intros.append(p.introMatch->a);
        if (p.creditsMatch)
            credits.append(p.creditsMatch->a);
    }
    const Vote introVote = consensus(intros);
    const Vote creditVote = consensus(credits);
    const Range &intro = introVote.range;
    const Range &credit = creditVote.range;
    out[target] = {snap(introA, intro), snap(creditsA, credit), intro.valid() ? introVote.votes : 0,
                   credit.valid() ? creditVote.votes : 0};
    // A neighbour keeps what it shares with the target, where the target's side agrees with the result and at least two
    // pairs found it: one wrong match then can't spread to the neighbours, who look for themselves instead.
    for (const Pair &p : pairs) {
        Found f;
        if (p.introMatch && introVote.votes >= 2 && agree(p.introMatch->a, intro)) {
            f.intro = snap(p.intro, p.introMatch->b);
            f.introVotes = introVote.votes;
        }
        if (p.creditsMatch && creditVote.votes >= 2 && agree(p.creditsMatch->a, credit)) {
            f.credits = snap(p.credits, p.creditsMatch->b);
            f.creditsVotes = creditVote.votes;
        }
        if (f.intro.valid() || f.credits.valid())
            out.insert(p.path, f);
    }
    return out;
}

} // namespace IntroFinder
