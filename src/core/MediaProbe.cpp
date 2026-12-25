#include "MediaProbe.h"

#include <QFileInfo>
#include <QHash>
#include <QLocale>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/dict.h>
}

namespace {

QString tag(const AVStream *s, const char *key)
{
    const AVDictionaryEntry *e = av_dict_get(s->metadata, key, nullptr, 0);
    return e ? QString::fromUtf8(e->value) : QString();
}

// The names people know, not FFmpeg's internal ones.
QString codecName(AVCodecID id)
{
    static const QHash<int, QString> known{
        {AV_CODEC_ID_H264, QStringLiteral("H.264")},
        {AV_CODEC_ID_HEVC, QStringLiteral("HEVC")},
        {AV_CODEC_ID_AV1, QStringLiteral("AV1")},
        {AV_CODEC_ID_VP9, QStringLiteral("VP9")},
        {AV_CODEC_ID_MPEG2VIDEO, QStringLiteral("MPEG-2")},
        {AV_CODEC_ID_MPEG4, QStringLiteral("MPEG-4")},
        {AV_CODEC_ID_AAC, QStringLiteral("AAC")},
        {AV_CODEC_ID_AC3, QStringLiteral("Dolby Digital")},
        {AV_CODEC_ID_EAC3, QStringLiteral("Dolby Digital Plus")},
        {AV_CODEC_ID_TRUEHD, QStringLiteral("Dolby TrueHD")},
        {AV_CODEC_ID_DTS, QStringLiteral("DTS")},
        {AV_CODEC_ID_FLAC, QStringLiteral("FLAC")},
        {AV_CODEC_ID_MP3, QStringLiteral("MP3")},
        {AV_CODEC_ID_OPUS, QStringLiteral("Opus")},
        {AV_CODEC_ID_SUBRIP, QStringLiteral("SRT")},
        {AV_CODEC_ID_ASS, QStringLiteral("ASS")},
        {AV_CODEC_ID_HDMV_PGS_SUBTITLE, QStringLiteral("PGS")},
        {AV_CODEC_ID_DVD_SUBTITLE, QStringLiteral("VobSub")},
    };
    const auto it = known.constFind(id);
    if (it != known.constEnd())
        return *it;
    const AVCodecDescriptor *d = avcodec_descriptor_get(id);
    return d ? QString::fromUtf8(d->name).toUpper() : QStringLiteral("?");
}

// "rus" → "Russian" (as the player's track lists say it); the code when unknown.
QString languageName(const QString &code)
{
    if (code.isEmpty())
        return {};
    const QLocale::Language lang = QLocale::codeToLanguage(code, QLocale::AnyLanguageCode);
    if (lang == QLocale::AnyLanguage || lang == QLocale::C)
        return code.toUpper();
    return QLocale::languageToString(lang);
}

QString channels(int n)
{
    switch (n) {
    case 1: return QStringLiteral("Mono");
    case 2: return QStringLiteral("Stereo");
    case 6: return QStringLiteral("5.1");
    case 8: return QStringLiteral("7.1");
    default: return QStringLiteral("%1 ch").arg(n);
    }
}

} // namespace

QVariantMap MediaProbe::probe(const QString &path)
{
    QVariantMap out{{"path", path}, {"size", QFileInfo(path).size()}};
    AVFormatContext *ctx = nullptr;
    if (avformat_open_input(&ctx, path.toUtf8().constData(), nullptr, nullptr) < 0)
        return out;
    // Enough to know the frame rate; the codecs come from the headers.
    ctx->max_analyze_duration = 2 * AV_TIME_BASE;
    if (avformat_find_stream_info(ctx, nullptr) < 0) {
        avformat_close_input(&ctx);
        return out;
    }
    out["container"] = QString::fromUtf8(ctx->iformat->long_name ? ctx->iformat->long_name : ctx->iformat->name);
    if (ctx->duration > 0)
        out["duration"] = double(ctx->duration) / AV_TIME_BASE;
    if (ctx->bit_rate > 0)
        out["bitrate"] = qint64(ctx->bit_rate);

    QVariantList video, audio, subtitles;
    for (unsigned i = 0; i < ctx->nb_streams; ++i) {
        const AVStream *s = ctx->streams[i];
        const AVCodecParameters *p = s->codecpar;
        if (s->disposition & AV_DISPOSITION_ATTACHED_PIC)
            continue; // cover art, not a video track
        const QString lang = tag(s, "language");
        QVariantMap m{{"codec", codecName(p->codec_id)},
                      {"language", lang},
                      {"languageName", languageName(lang)},
                      {"title", tag(s, "title")},
                      {"default", (s->disposition & AV_DISPOSITION_DEFAULT) != 0}};
        switch (p->codec_type) {
        case AVMEDIA_TYPE_VIDEO:
            m["width"] = p->width;
            m["height"] = p->height;
            if (s->avg_frame_rate.num > 0 && s->avg_frame_rate.den > 0)
                m["fps"] = av_q2d(s->avg_frame_rate);
            m["hdr"] = p->color_trc == AVCOL_TRC_SMPTE2084 || p->color_trc == AVCOL_TRC_ARIB_STD_B67;
            video.append(m);
            break;
        case AVMEDIA_TYPE_AUDIO:
            m["channels"] = channels(p->ch_layout.nb_channels);
            audio.append(m);
            break;
        case AVMEDIA_TYPE_SUBTITLE: subtitles.append(m); break;
        default: break;
        }
    }
    out["video"] = video;
    out["audio"] = audio;
    out["subtitles"] = subtitles;
    avformat_close_input(&ctx);
    return out;
}

QVariantList MediaProbe::tracks(const QString &path)
{
    QVariantList out;
    AVFormatContext *ctx = nullptr;
    if (avformat_open_input(&ctx, path.toUtf8().constData(), nullptr, nullptr) < 0)
        return out;
    ctx->max_analyze_duration = 2 * AV_TIME_BASE;
    avformat_find_stream_info(ctx, nullptr); // without it, still what the headers say
    for (unsigned i = 0; i < ctx->nb_streams; ++i) {
        const AVStream *s = ctx->streams[i];
        const AVCodecParameters *p = s->codecpar;
        const bool audio = p->codec_type == AVMEDIA_TYPE_AUDIO;
        if (!audio && p->codec_type != AVMEDIA_TYPE_SUBTITLE)
            continue;
        QVariantMap t{{"type", audio ? QStringLiteral("audio") : QStringLiteral("sub")},
                      {"lang", tag(s, "language")},
                      {"title", tag(s, "title")},
                      {"codec", QString::fromLatin1(avcodec_get_name(p->codec_id))},
                      {"default", (s->disposition & AV_DISPOSITION_DEFAULT) != 0},
                      {"forced", (s->disposition & AV_DISPOSITION_FORCED) != 0}};
        if (audio)
            t["demux-channel-count"] = p->ch_layout.nb_channels;
        out.append(t);
    }
    avformat_close_input(&ctx);
    return out;
}

double MediaProbe::duration(const QString &path)
{
    AVFormatContext *ctx = nullptr;
    if (avformat_open_input(&ctx, path.toUtf8().constData(), nullptr, nullptr) < 0)
        return 0;
    double seconds = ctx->duration > 0 ? double(ctx->duration) / AV_TIME_BASE : -1;
    if (seconds < 0) {
        // Some containers (AVI) give it per stream.
        ctx->max_analyze_duration = 2 * AV_TIME_BASE;
        if (avformat_find_stream_info(ctx, nullptr) >= 0 && ctx->duration > 0
            && ctx->duration_estimation_method == AVFMT_DURATION_FROM_STREAM)
            seconds = double(ctx->duration) / AV_TIME_BASE;
    }
    avformat_close_input(&ctx);
    return seconds;
}
